unit fMain;

{*******************************************************************************
  Main form for the TNFLDataClient test harness.

  Note: the Load* calls run on the UI thread for simplicity, so the window will
  be busy during the first (downloading) call of each dataset. That is fine for
  a test tool; a production app would do the download on a background thread.
*******************************************************************************}

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Classes,
  System.Diagnostics, Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs,
  Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.Grids, Vcl.DBGrids, Data.DB,
  FireDAC.Comp.Client, uNFLDataClient;

type
  TfrmMain = class(TForm)
    pnlTop: TPanel;
    lblSeason: TLabel;
    edSeason: TEdit;
    btnPlayByPlay: TButton;
    btnRosters: TButton;
    btnSchedules: TButton;
    btnWeekly: TButton;
    Grid: TDBGrid;
    DataSource1: TDataSource;
    pnlBottom: TPanel;
    Log: TMemo;
    Splitter1: TSplitter;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure btnPlayByPlayClick(Sender: TObject);
    procedure btnRostersClick(Sender: TObject);
    procedure btnSchedulesClick(Sender: TObject);
    procedure btnWeeklyClick(Sender: TObject);
  private
    FClient: TNFLDataClient;
    procedure RunLoad(const ACaption: string; ALoad: TFunc<TFDMemTable>);
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.dfm}

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  FClient := TNFLDataClient.Create(Self);
  Log.Lines.Add('Ready. Cache directory: ' + FClient.CacheDir);
  Log.Lines.Add('Set a season and click a dataset to load it.');
end;

procedure TfrmMain.FormDestroy(Sender: TObject);
begin
  // FClient is owned by the form (Create(Self)); freed automatically.
end;

procedure TfrmMain.RunLoad(const ACaption: string; ALoad: TFunc<TFDMemTable>);
var
  Table: TFDMemTable;
  SW: TStopwatch;
  Yr: Integer;
begin
  if not TryStrToInt(Trim(edSeason.Text), Yr) then
  begin
    ShowMessage('Enter a numeric season, e.g. 2025.');
    Exit;
  end;

  FClient.Season := Yr;
  Log.Lines.Add(Format('Loading %s for %d ...', [ACaption, Yr]));
  Screen.Cursor := crHourGlass;
  try
    SW := TStopwatch.StartNew;
    try
      Table := ALoad();
    except
      on E: Exception do
      begin
        Log.Lines.Add('  ERROR: ' + E.Message);
        Exit;
      end;
    end;
    SW.Stop;

    DataSource1.DataSet := Table;
    Log.Lines.Add(Format('  %s: %d rows, %d columns in %d ms.',
      [ACaption, Table.RecordCount, Table.FieldCount, SW.ElapsedMilliseconds]));
  finally
    Screen.Cursor := crDefault;
  end;
end;

procedure TfrmMain.btnPlayByPlayClick(Sender: TObject);
begin
  RunLoad('Play-by-play', function: TFDMemTable begin Result := FClient.LoadPlayByPlay; end);
end;

procedure TfrmMain.btnRostersClick(Sender: TObject);
begin
  RunLoad('Rosters', function: TFDMemTable begin Result := FClient.LoadRosters; end);
end;

procedure TfrmMain.btnSchedulesClick(Sender: TObject);
begin
  RunLoad('Schedules', function: TFDMemTable begin Result := FClient.LoadSchedules; end);
end;

procedure TfrmMain.btnWeeklyClick(Sender: TObject);
begin
  RunLoad('Weekly stats', function: TFDMemTable begin Result := FClient.LoadWeekly; end);
end;

end.
