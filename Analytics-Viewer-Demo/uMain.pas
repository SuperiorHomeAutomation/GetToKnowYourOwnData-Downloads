unit uMain;

{
  RAG Cache Analytics — VCL edition using the TMS *FNC* grid.

  Uses TTMSFNCGrid (TMS FNC UI Pack) — which you have installed — instead of the
  classic TAdvStringGrid. FNC components work in VCL, so this stays a normal VCL app.
  Data via FireDAC (built into Delphi, native SQLite). All controls built in code,
  so the .dfm stays minimal.

  Requires: TMS FNC UI Pack (you have it) + FireDAC SQLite (built in).
}

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Classes,
  System.DateUtils, System.IOUtils, System.Math, System.JSON,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls,
  Data.DB, FireDAC.Stan.Intf, FireDAC.Stan.Option, FireDAC.Stan.Error,
  FireDAC.UI.Intf, FireDAC.Phys.Intf, FireDAC.Stan.Def, FireDAC.Stan.Pool,
  FireDAC.Stan.Async, FireDAC.Phys, FireDAC.Phys.SQLite,
  FireDAC.Phys.SQLiteDef, FireDAC.Stan.Param, FireDAC.DatS,
  FireDAC.DApt.Intf, FireDAC.DApt, FireDAC.Comp.Client,
  FireDAC.VCLUI.Wait,
  // --- TMS FNC grid (VCL flavour) ---
  VCL.TMSFNCTypes, VCL.TMSFNCUtils, VCL.TMSFNCGraphics, VCL.TMSFNCGraphicsTypes,
  VCL.TMSFNCCustomControl, VCL.TMSFNCCustomScrollControl, VCL.TMSFNCGridCell,
  VCL.TMSFNCGridOptions, VCL.TMSFNCCustomGrid, VCL.TMSFNCGridData,
  VCL.TMSFNCGrid;

type
  TfrmAnalytics = class(TForm)
    procedure FormCreate(Sender: TObject);
  private
    FTop: TPanel;
    FLblDb: TLabel;
    FEdDb: TEdit;
    FBtnBrowse: TButton;
    FCbo: TComboBox;
    FBtnRefresh: TButton;
    FBtnAuto: TButton;
    FLblEvery: TLabel;
    FEdEvery: TEdit;
    FLblSummary: TLabel;
    FGrid: TTMSFNCGrid;
    FTimer: TTimer;
    FConn: TFDConnection;
    FQry: TFDQuery;
    FDetail: TFDQuery;        // looks up the stored answer for the selected row
    FSplit: TSplitter;
    FBottom: TPanel;
    FLblDetail: TLabel;
    FMemo: TMemo;
    procedure BuildUI;
    function OpenDb: Boolean;
    procedure LoadCorpora;
    procedure RefreshData(Sender: TObject);
    procedure BrowseClick(Sender: TObject);
    procedure ToggleAuto(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure GridGetCellLayout(Sender: TObject; ACol, ARow: Integer;
      ALayout: TTMSFNCGridCellLayout; ACellState: TTMSFNCGridCellState);
    procedure GridCellClick(Sender: TObject; ACol, ARow: Integer);
    procedure ShowAnswerForRow(ARow: Integer);
    function FormatCitations(const AJson: string): string;
  end;

var
  frmAnalytics: TfrmAnalytics;

implementation

{$R *.dfm}

const
  DEFAULT_DB = 'rag_cache.sqlite3';

procedure TfrmAnalytics.FormCreate(Sender: TObject);
begin
  Caption := 'RAG Cache Analytics';
  Width := 1100; Height := 640;
  Position := poScreenCenter;
  BuildUI;
  if OpenDb then
  begin
    LoadCorpora;
    RefreshData(nil);
  end;
end;

procedure TfrmAnalytics.BuildUI;
begin
  FConn := TFDConnection.Create(Self);
  FConn.DriverName := 'SQLite';
  FConn.LoginPrompt := False;
  FQry := TFDQuery.Create(Self);
  FQry.Connection := FConn;
  FDetail := TFDQuery.Create(Self);
  FDetail.Connection := FConn;

  FTop := TPanel.Create(Self);
  FTop.Parent := Self; FTop.Align := alTop; FTop.Height := 92;
  FTop.BevelOuter := bvNone;

  FLblDb := TLabel.Create(Self);
  FLblDb.Parent := FTop; FLblDb.SetBounds(12, 13, 90, 20);
  FLblDb.Caption := 'Database file:';

  FEdDb := TEdit.Create(Self);
  FEdDb.Parent := FTop; FEdDb.SetBounds(105, 10, 540, 24);
  FEdDb.Text := DEFAULT_DB;

  FBtnBrowse := TButton.Create(Self);
  FBtnBrowse.Parent := FTop; FBtnBrowse.SetBounds(652, 9, 32, 26);
  FBtnBrowse.Caption := '...'; FBtnBrowse.OnClick := BrowseClick;

  FCbo := TComboBox.Create(Self);
  FCbo.Parent := FTop; FCbo.SetBounds(12, 50, 220, 24);
  FCbo.Style := csDropDownList; FCbo.OnChange := RefreshData;

  FBtnRefresh := TButton.Create(Self);
  FBtnRefresh.Parent := FTop; FBtnRefresh.SetBounds(244, 48, 90, 28);
  FBtnRefresh.Caption := 'Refresh'; FBtnRefresh.OnClick := RefreshData;

  FBtnAuto := TButton.Create(Self);
  FBtnAuto.Parent := FTop; FBtnAuto.SetBounds(344, 48, 150, 28);
  FBtnAuto.Caption := 'Start auto-refresh'; FBtnAuto.OnClick := ToggleAuto;

  FLblEvery := TLabel.Create(Self);
  FLblEvery.Parent := FTop; FLblEvery.SetBounds(504, 53, 80, 20);
  FLblEvery.Caption := 'every (sec):';

  FEdEvery := TEdit.Create(Self);
  FEdEvery.Parent := FTop; FEdEvery.SetBounds(584, 50, 46, 24);
  FEdEvery.Text := '5';

  FLblSummary := TLabel.Create(Self);
  FLblSummary.Parent := FTop; FLblSummary.SetBounds(646, 53, 440, 20);
  FLblSummary.Font.Style := [fsBold];
  FLblSummary.Caption := 'Paused';

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False; FTimer.Interval := 5000; FTimer.OnTimer := TimerTick;

  FGrid := TTMSFNCGrid.Create(Self);
  FGrid.Parent := Self;
  FGrid.Align := alClient;
  FGrid.ColumnCount := 8;   // 7 visible + 1 hidden (qkey, for the answer lookup)
  FGrid.RowCount := 1;
  FGrid.FixedRows := 1;
  FGrid.FixedColumns := 0;
  FGrid.Options.Sorting.Mode := gsmNormal;   // click a header to sort
  FGrid.Cells[0, 0] := 'Time';
  FGrid.Cells[1, 0] := 'Corpus';
  FGrid.Cells[2, 0] := 'Question';
  FGrid.Cells[3, 0] := 'Cache';
  FGrid.Cells[4, 0] := 'Latency (ms)';
  FGrid.Cells[5, 0] := 'Country';
  FGrid.Cells[6, 0] := 'City';
  FGrid.ColumnWidths[0] := 150;
  FGrid.ColumnWidths[1] := 110;
  FGrid.ColumnWidths[2] := 470;
  FGrid.ColumnWidths[3] := 70;
  FGrid.ColumnWidths[4] := 100;
  FGrid.ColumnWidths[5] := 80;
  FGrid.ColumnWidths[6] := 120;
  // hidden column carries the normalized key so a click can look up the answer
  FGrid.Cells[7, 0] := 'qkey';
  FGrid.ColumnWidths[7] := 0;
  FGrid.OnGetCellLayout := GridGetCellLayout;
  FGrid.OnCellClick := GridCellClick;

  // --- detail pane: the stored answer + citations for the selected row ---
  FBottom := TPanel.Create(Self);
  FBottom.Parent := Self; FBottom.Align := alBottom; FBottom.Height := 210;
  FBottom.BevelOuter := bvNone;

  FLblDetail := TLabel.Create(Self);
  FLblDetail.Parent := FBottom; FLblDetail.Align := alTop;
  FLblDetail.Caption := ' Click a row to see the answer the system gave';
  FLblDetail.Font.Style := [fsBold];

  FMemo := TMemo.Create(Self);
  FMemo.Parent := FBottom; FMemo.Align := alClient;
  FMemo.ReadOnly := True; FMemo.ScrollBars := ssVertical; FMemo.WordWrap := True;
  FMemo.Font.Name := 'Segoe UI'; FMemo.Font.Size := 10;

  FSplit := TSplitter.Create(Self);
  FSplit.Parent := Self; FSplit.Align := alBottom; FSplit.Height := 5;
end;

function TfrmAnalytics.OpenDb: Boolean;
begin
  Result := False;
  if FConn.Connected then FConn.Connected := False;
  if not TFile.Exists(FEdDb.Text) then
  begin
    FLblSummary.Caption := 'Database not found — pick rag_cache.sqlite3.';
    Exit;
  end;
  FConn.Params.Values['Database'] := FEdDb.Text;
  FConn.Params.Values['OpenMode'] := 'ReadOnly';   // never disturb the live cache
  try
    FConn.Connected := True;
    Result := True;
  except
    on E: Exception do FLblSummary.Caption := 'Open failed: ' + E.Message;
  end;
end;

procedure TfrmAnalytics.BrowseClick(Sender: TObject);
var dlg: TOpenDialog;
begin
  dlg := TOpenDialog.Create(Self);
  try
    dlg.Filter := 'SQLite database|*.sqlite3;*.db|All files|*.*';
    if dlg.Execute then
    begin
      FEdDb.Text := dlg.FileName;
      if OpenDb then begin LoadCorpora; RefreshData(nil); end;
    end;
  finally
    dlg.Free;
  end;
end;

procedure TfrmAnalytics.LoadCorpora;
begin
  FCbo.Items.Clear;
  FCbo.Items.Add('(all corpora)');
  if FConn.Connected then
  begin
    FQry.Open('SELECT DISTINCT corpus FROM query_log WHERE corpus IS NOT NULL ORDER BY corpus');
    try
      while not FQry.Eof do
      begin
        FCbo.Items.Add(FQry.FieldByName('corpus').AsString);
        FQry.Next;
      end;
    finally
      FQry.Close;
    end;
  end;
  FCbo.ItemIndex := 0;
end;

procedure TfrmAnalytics.RefreshData(Sender: TObject);
var
  sql, where, autoTxt: string;
  r, total, hits: Integer;
  loc: TDateTime;
begin
  if not FConn.Connected then
  begin
    if not OpenDb then Exit;
    LoadCorpora;
  end;

  where := '';
  if FCbo.ItemIndex > 0 then
    where := ' WHERE corpus = ' + QuotedStr(FCbo.Items[FCbo.ItemIndex]);

  // summary
  FQry.Open('SELECT COUNT(*) n, SUM(CASE WHEN cache=''HIT'' THEN 1 ELSE 0 END) h, ' +
            'AVG(latency_ms) a FROM query_log' + where);
  total := FQry.FieldByName('n').AsInteger;
  hits := FQry.FieldByName('h').AsInteger;
  if FTimer.Enabled then
    autoTxt := Format('   ·  LIVE (every %ss)', [FEdEvery.Text])
  else
    autoTxt := '   ·  Paused';
  FLblSummary.Caption := Format('Questions: %d   Hits: %d (%.1f%%)   Avg: %d ms%s',
    [total, hits, IfThen(total > 0, hits * 100 / total, 0.0),
     Round(FQry.FieldByName('a').AsFloat), autoTxt]);
  FQry.Close;

  // rows
  sql := 'SELECT ts, corpus, question, cache, latency_ms, country, city, qkey ' +
         'FROM query_log' + where + ' ORDER BY ts DESC';
  FGrid.BeginUpdate;
  try
    FQry.Open(sql);
    FGrid.RowCount := 1;
    r := 0;
    while not FQry.Eof do
    begin
      Inc(r);
      FGrid.RowCount := r + 1;
      loc := TTimeZone.Local.ToLocalTime(UnixToDateTime(Trunc(FQry.FieldByName('ts').AsFloat)));
      FGrid.Cells[0, r] := FormatDateTime('yyyy-mm-dd hh:nn:ss', loc);
      FGrid.Cells[1, r] := FQry.FieldByName('corpus').AsString;
      FGrid.Cells[2, r] := FQry.FieldByName('question').AsString;
      FGrid.Cells[3, r] := FQry.FieldByName('cache').AsString;
      FGrid.Cells[4, r] := FQry.Fie