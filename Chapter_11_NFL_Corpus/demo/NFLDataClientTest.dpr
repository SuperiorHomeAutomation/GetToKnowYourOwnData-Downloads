program NFLDataClientTest;

{*******************************************************************************
  NFLDataClientTest — a small VCL test harness for TNFLDataClient (Chapter 11).

  Pick a season, click a dataset button, and the app loads it through the
  component and shows the rows in a grid, with the record/column count and the
  elapsed time. The first load of each dataset downloads from nflverse and
  caches it; later loads come straight from the cache.

  Open this .dpr in RAD Studio and Run. It references the component one folder
  up, in ..\component\uNFLDataClient.pas.
*******************************************************************************}

uses
  Vcl.Forms,
  fMain in 'fMain.pas' {frmMain},
  uNFLDataClient in '..\component\uNFLDataClient.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.Title := 'TNFLDataClient Test';
  Application.CreateForm(TfrmMain, frmMain);
  Application.Run;
end.
