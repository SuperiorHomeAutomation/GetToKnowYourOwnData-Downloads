program CacheAnalytics;

// RAG Cache Analytics Viewer
// A small VCL app that reads the proxy's query_log (rag_cache.sqlite3) and
// shows it in a TMS TAdvStringGrid, with summary stats and per-corpus filter.
//
// Data access: FireDAC (built into Delphi, native SQLite — no extra deps).
// Grid:        TMS TAdvStringGrid (TMS VCL UI Pack).
//
// Copy rag_cache.sqlite3 from the Linux box to this machine (or point the
// path box at it), then click Refresh.

uses
  Vcl.Forms,
  uMain in 'uMain.pas' {frmAnalytics};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.Title := 'RAG Cache Analytics';
  Application.CreateForm(TfrmAnalytics, frmAnalytics);
  Application.Run;
end.
