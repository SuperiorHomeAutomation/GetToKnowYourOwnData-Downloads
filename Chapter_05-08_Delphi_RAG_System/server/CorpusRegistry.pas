(* ---------------------------------------------------------------------------
  Get to Know Your Own Data - Chapter 8 web service
  CorpusRegistry.pas - holds the open catalog drawer (DB + Voyage + Claude
                      clients + prompt template) for every corpus the
                      server knows about.

  At startup the server scans the corpora\ folder and loads each subfolder
  that has a config\settings.ini. Each corpus gets its own TCorpusContext
  with its own opened TCorpusDB, its own embedding client, its own Claude
  client, and its own prompt template - all the things AnswerOne in
  Chapter 7 had to wire up by hand for one corpus.

  Thread safety: each TCorpusContext is shared across HTTP threads. The
  underlying THTTPClient instances inside TVoyageClient /
  TStreamingClaudeClient are not thread-safe, so we serialize calls to
  them with a per-context lock. For a server answering one or two
  questions a second this is plenty.

  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- *)

unit CorpusRegistry;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.SyncObjs,
  System.Generics.Collections,
  Types, Settings, CorpusDB, VoyageClient, PromptBuilder,
  StreamingClaudeClient;

type
  TCorpusContext = class
  private
    FName:     string;
    FSettings: TCorpusSettings;
    FDB:       TCorpusDB;
    FVoyage:   TVoyageClient;
    FClaude:   TStreamingClaudeClient;
    FTemplate: string;
    FLock:     TCriticalSection;
  public
    constructor Create(const Name, CorpusPath: string);
    destructor  Destroy; override;

    property Name:     string read FName;
    property Settings: TCorpusSettings read FSettings;
    property DB:       TCorpusDB read FDB;
    property Voyage:   TVoyageClient read FVoyage;
    property Claude:   TStreamingClaudeClient read FClaude;
    property Template: string read FTemplate;
    property Lock:     TCriticalSection read FLock;
  end;

  TCorpusRegistry = class
  private
    FCorpora: TObjectDictionary<string, TCorpusContext>;
    FLock:    TCriticalSection;
  public
    constructor Create;
    destructor  Destroy; override;

    // Scan a parent folder (e.g. ...\corpora) and open every subfolder
    // that has a config\settings.ini.
    procedure LoadAllCorpora(const CorporaRoot: string);

    function  TryGet(const Name: string; out Ctx: TCorpusContext): Boolean;
    function  Names: TArray<string>;
  end;

implementation

{ TCorpusContext }

constructor TCorpusContext.Create(const Name, CorpusPath: string);
var
  VoyageKey, ClaudeKey, DBPath: string;
begin
  inherited Create;
  FName     := Name;
  FLock     := TCriticalSection.Create;

  FSettings := LoadCorpusSettings(CorpusPath);
  VoyageKey := LoadVoyageAPIKey(FSettings.SecretsPath);
  ClaudeKey := LoadClaudeAPIKey(FSettings.SecretsPath);
  FTemplate := LoadPromptTemplate(CorpusPath);

  DBPath := TPath.Combine(CorpusPath, 'embeddings.db');
  if not TFile.Exists(DBPath) then
    raise ECorpusConfig.CreateFmt(
      'Catalog drawer not found: %s.  Run Ingest.exe first.', [DBPath]);

  FDB     := TCorpusDB.Create(DBPath, FSettings.EmbeddingDim);
  FVoyage := TVoyageClient.Create(VoyageKey, FSettings.EmbeddingModel);
  FClaude := TStreamingClaudeClient.Create(ClaudeKey,
                                           FSettings.GenerationModel,
                                           FSettings.MaxTokens);
end;

destructor TCorpusContext.Destroy;
begin
  FClaude.Free;
  FVoyage.Free;
  FDB.Free;
  FLock.Free;
  inherited;
end;

{ TCorpusRegistry }

constructor TCorpusRegistry.Create;
begin
  inherited;
  FCorpora := TObjectDictionary<string, TCorpusContext>.Create([doOwnsValues]);
  FLock    := TCriticalSection.Create;
end;

destructor TCorpusRegistry.Destroy;
begin
  FCorpora.Free;
  FLock.Free;
  inherited;
end;

procedure TCorpusRegistry.LoadAllCorpora(const CorporaRoot: string);
var
  Sub:        string;
  Name:       string;
  SettingsPath: string;
  Ctx:        TCorpusContext;
begin
  if not TDirectory.Exists(CorporaRoot) then
    raise ECorpusConfig.CreateFmt(
      'Corpora root not found: %s', [CorporaRoot]);

  FLock.Enter;
  try
    for Sub in TDirectory.GetDirectories(CorporaRoot) do
    begin
      Name := TPath.GetFileName(Sub);
      SettingsPath := TPath.Combine(TPath.Combine(Sub, 'config'),
                                    'settings.ini');
      if not TFile.Exists(SettingsPath) then
      begin
        WriteLn(Format('  skipping %s (no config\settings.ini)', [Name]));
        Continue;
      end;
      try
        Ctx := TCorpusContext.Create(Name, Sub);
        FCorpora.AddOrSetValue(LowerCase(Name), Ctx);
        WriteLn(Format('  loaded corpus "%s" (%d chunks)',
                       [Name, Ctx.DB.ChunkCount]));
      except
        on E: Exception do
          WriteLn(Format('  FAILED to load corpus "%s": %s [%s]',
                         [Name, E.Message, E.ClassName]));
      end;
    end;
  finally
    FLock.Leave;
  end;
end;

function TCorpusRegistry.TryGet(const Name: string;
                                out Ctx: TCorpusContext): Boolean;
begin
  FLock.Enter;
  try
    Result := FCorpora.TryGetValue(LowerCase(Name), Ctx);
  finally
    FLock.Leave;
  end;
end;

function TCorpusRegistry.Names: TArray<string>;
var
  Key: string;
  N:   Integer;
begin
  FLock.Enter;
  try
    SetLength(Result, FCorpora.Count);
    N := 0;
    for Key in FCorpora.Keys do
    begin
      Result[N] := Key;
      Inc(N);
    end;
  finally
    FLock.Leave;
  end;
end;

end.
