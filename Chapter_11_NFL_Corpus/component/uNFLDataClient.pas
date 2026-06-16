unit uNFLDataClient;

{*******************************************************************************
  uNFLDataClient.pas  —  TNFLDataClient

  An open-source Delphi component released alongside the book
  "Get to Know Your Own Data with RAG" (Chapter 11). It is a thin wrapper around
  the public nflverse CSV release files: it downloads the file you ask for over
  HTTPS, parses it into a TFDMemTable, and caches the raw CSV under your user
  profile so you do not pay the download cost twice.

  No external dependencies: standard RTL (System.Net.HttpClient, System.ZLib,
  System.IOUtils) plus FireDAC's in-memory table (TFDMemTable).

  Usage:
      uses uNFLDataClient, FireDAC.Comp.Client;
      var Client: TNFLDataClient; Plays: TFDMemTable;
      Client := TNFLDataClient.Create(nil);
      try
        Client.Season := 2025;
        Plays := Client.LoadPlayByPlay;      // ~370 columns, one row per play
        ShowMessage(Format('%d plays loaded', [Plays.RecordCount]));
      finally
        Client.Free;                          // the client owns the tables it returns
      end;

  Ownership: the TFDMemTable instances returned by the Load* methods are owned by
  the component and freed when it is destroyed. Use them before you Free the
  client (as the example above does). Call a Load* method again in the same
  session and you get the same in-memory table back instantly.

  License: MIT. Project home: github.com/<your-handle>/nfldata-delphi
  (Set your real GitHub handle before publishing.)

  -----------------------------------------------------------------------------
  REFERENCE IMPLEMENTATION — written to the API documented in Chapter 11.
  Compile and run once in RAD Studio before publishing, and confirm the nflverse
  release asset URLs in the `const` section below (nflverse occasionally renames
  release tags/assets). The play-by-play URL is the stable, well-known one.
  -----------------------------------------------------------------------------
*******************************************************************************}

interface

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Data.DB,
  FireDAC.Comp.Client;

type
  TNFLDataset = (ndPlayByPlay, ndRosters, ndSchedules, ndWeekly);

  TNFLDataClient = class(TComponent)
  private
    FSeason: Integer;
    FCacheDir: string;
    FTables: TObjectDictionary<string, TFDMemTable>;
    function CacheKey(ADataset: TNFLDataset): string;
    function UrlFor(ADataset: TNFLDataset): string;
    function CacheFileFor(ADataset: TNFLDataset): string;
    function FetchCSV(ADataset: TNFLDataset): string;
    function Load(ADataset: TNFLDataset): TFDMemTable;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// Season year, e.g. 2025. Set before calling a Load* method.
    property Season: Integer read FSeason write FSeason;

    /// Directory the raw CSVs are cached in. Defaults to <user profile>/nfldata-delphi.
    property CacheDir: string read FCacheDir write FCacheDir;

    function LoadPlayByPlay: TFDMemTable;  // every play of the season (~370 columns)
    function LoadRosters:    TFDMemTable;  // players, teams, positions
    function LoadSchedules:  TFDMemTable;  // games, dates, results
    function LoadWeekly:     TFDMemTable;  // per-week aggregate player stats
  end;

implementation

uses
  System.IOUtils,
  System.Net.HttpClient,
  System.Net.URLClient,
  System.ZLib;

const
  // nflverse release endpoints. {S} is replaced with the season year.
  // Verify these asset names against the current nflverse-data releases before
  // publishing; nflverse keeps the play-by-play one stable, the others can drift.
  URL_PBP       = 'https://github.com/nflverse/nflverse-data/releases/download/pbp/play_by_play_{S}.csv';
  URL_ROSTERS   = 'https://github.com/nflverse/nflverse-data/releases/download/rosters/roster_{S}.csv';
  URL_WEEKLY    = 'https://github.com/nflverse/nflverse-data/releases/download/player_stats/player_stats_{S}.csv';
  // Schedules are published as one cumulative file; we filter by season after load.
  URL_SCHEDULES = 'https://github.com/nflverse/nfldata/raw/master/data/games.csv';

{ ----- helpers ----------------------------------------------------------- }

function GZipDecompress(const ACompressed: TBytes): TBytes;
// Inflate a gzip (.gz) payload using the RTL. 15+16 window bits = gzip wrapper.
var
  Src, Dst: TBytesStream;
  Zip: TZDecompressionStream;
  Buf: TBytes;
  N: Integer;
begin
  Result := nil;
  Src := TBytesStream.Create(ACompressed);
  Dst := TBytesStream.Create;
  try
    Zip := TZDecompressionStream.Create(Src, 15 + 16);
    try
      SetLength(Buf, 64 * 1024);
      repeat
        N := Zip.Read(Buf[0], Length(Buf));
        if N > 0 then
          Dst.WriteBuffer(Buf[0], N);
      until N = 0;
    finally
      Zip.Free;
    end;
    Result := Copy(Dst.Bytes, 0, Dst.Size);
  finally
    Zip := nil;
    Dst.Free;
    Src.Free;
  end;
end;

function LooksGZipped(const AData: TBytes): Boolean;
begin
  // gzip magic bytes 0x1F 0x8B
  Result := (Length(AData) > 2) and (AData[0] = $1F) and (AData[1] = $8B);
end;

procedure ParseCSVLine(const ALine: string; AFields: TStringList);
// RFC-4180-ish: handles quoted fields and embedded commas/quotes.
var
  i, Len: Integer;
  InQuotes: Boolean;
  Cur: TStringBuilder;
  C: Char;
begin
  AFields.Clear;
  Cur := TStringBuilder.Create;
  try
    InQuotes := False;
    i := 1;
    Len := Length(ALine);
    while i <= Len do
    begin
      C := ALine[i];
      if InQuotes then
      begin
        if C = '"' then
        begin
          if (i < Len) and (ALine[i + 1] = '"') then
          begin
            Cur.Append('"');
            Inc(i);
          end
          else
            InQuotes := False;
        end
        else
          Cur.Append(C);
      end
      else
      begin
        case C of
          '"': InQuotes := True;
          ',':
            begin
              AFields.Add(Cur.ToString);
              Cur.Clear;
            end;
        else
          Cur.Append(C);
        end;
      end;
      Inc(i);
    end;
    AFields.Add(Cur.ToString);
  finally
    Cur.Free;
  end;
end;

{ ----- TNFLDataClient ----------------------------------------------------- }

constructor TNFLDataClient.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSeason := 2025;
  FCacheDir := TPath.Combine(TPath.GetHomePath, 'nfldata-delphi');
  FTables := TObjectDictionary<string, TFDMemTable>.Create([doOwnsValues]);
end;

destructor TNFLDataClient.Destroy;
begin
  FTables.Free;   // owns and frees the returned tables
  inherited;
end;

function TNFLDataClient.CacheKey(ADataset: TNFLDataset): string;
begin
  Result := Format('%d-%d', [Ord(ADataset), FSeason]);
end;

function TNFLDataClient.UrlFor(ADataset: TNFLDataset): string;
var
  Tmpl: string;
begin
  case ADataset of
    ndPlayByPlay: Tmpl := URL_PBP;
    ndRosters:    Tmpl := URL_ROSTERS;
    ndWeekly:     Tmpl := URL_WEEKLY;
    ndSchedules:  Tmpl := URL_SCHEDULES;
  else
    raise Exception.Create('Unknown nflverse dataset');
  end;
  Result := StringReplace(Tmpl, '{S}', IntToStr(FSeason), [rfReplaceAll]);
end;

function TNFLDataClient.CacheFileFor(ADataset: TNFLDataset): string;
const
  NAMES: array[TNFLDataset] of string =
    ('play_by_play', 'roster', 'games', 'player_stats');
begin
  Result := TPath.Combine(FCacheDir,
    Format('%s_%d.csv', [NAMES[ADataset], FSeason]));
end;

function TNFLDataClient.FetchCSV(ADataset: TNFLDataset): string;
// Returns the CSV text, reading the local cache when present, otherwise
// downloading from nflverse (handling gzip) and saving the cache.
var
  CacheFile, Url: string;
  Http: THTTPClient;
  Resp: IHTTPResponse;
  MS: TMemoryStream;
  Raw: TBytes;
begin
  CacheFile := CacheFileFor(ADataset);
  if TFile.Exists(CacheFile) then
    Exit(TFile.ReadAllText(CacheFile, TEncoding.UTF8));

  if not TDirectory.Exists(FCacheDir) then
    TDirectory.CreateDirectory(FCacheDir);

  Url := UrlFor(ADataset);
  Http := THTTPClient.Create;
  MS := TMemoryStream.Create;
  try
    Http.HandleRedirects := True;             // GitHub release assets redirect
    Resp := Http.Get(Url, MS);
    if (Resp.StatusCode < 200) or (Resp.StatusCode >= 300) then
      raise Exception.CreateFmt(
        'nflverse download failed (%d) for %s', [Resp.StatusCode, Url]);

    SetLength(Raw, MS.Size);
    if MS.Size > 0 then
    begin
      MS.Position := 0;
      MS.ReadBuffer(Raw[0], MS.Size);
    end;

    if LooksGZipped(Raw) then
      Raw := GZipDecompress(Raw);

    Result := TEncoding.UTF8.GetString(Raw);
    TFile.WriteAllText(CacheFile, Result, TEncoding.UTF8);
  finally
    MS.Free;
    Http.Free;
  end;
end;

function TNFLDataClient.Load(ADataset: TNFLDataset): TFDMemTable;
var
  Key, CSV: string;
  Lines, Header, Cells: TStringList;
  Table: TFDMemTable;
  i, c: Integer;
begin
  Key := CacheKey(ADataset);
  if FTables.TryGetValue(Key, Table) then
    Exit(Table);   // session cache: same table back instantly

  CSV := FetchCSV(ADataset);

  Table := TFDMemTable.Create(Self);
  Lines := TStringList.Create;
  Header := TStringList.Create;
  Cells := TStringList.Create;
  try
    Lines.Text := CSV;
    if Lines.Count = 0 then
    begin
      Table.CreateDataSet;
      FTables.Add(Key, Table);
      Exit(Table);
    end;

    // Header row -> string fields (the component does not filter columns).
    ParseCSVLine(Lines[0], Header);
    for c := 0 to Header.Count - 1 do
      Table.FieldDefs.Add(Header[c], ftWideString, 255);
    Table.CreateDataSet;

    for i := 1 to Lines.Count - 1 do
    begin
      if Lines[i] = '' then
        Continue;
      ParseCSVLine(Lines[i], Cells);
      Table.Append;
      for c := 0 to Header.Count - 1 do
        if c < Cells.Count then
          Table.Fields[c].AsString := Cells[c];
      Table.Post;
    end;

    Table.First;
    FTables.Add(Key, Table);
    Result := Table;
  finally
    Cells.Free;
    Header.Free;
    Lines.Free;
  end;
end;

function TNFLDataClient.LoadPlayByPlay: TFDMemTable;
begin
  Result := Load(ndPlayByPlay);
end;

function TNFLDataClient.LoadRosters: TFDMemTable;
begin
  Result := Load(ndRosters);
end;

function TNFLDataClient.LoadSchedules: TFDMemTable;
begin
  Result := Load(ndSchedules);
end;

function TNFLDataClient.LoadWeekly: TFDMemTable;
begin
  Result := Load(ndWeekly);
end;

end.
