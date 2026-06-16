object frmMain: TfrmMain
  Left = 0
  Top = 0
  Caption = 'TNFLDataClient Test Harness'
  ClientHeight = 561
  ClientWidth = 904
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poScreenCenter
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  TextHeight = 15
  object Splitter1: TSplitter
    Left = 0
    Top = 423
    Width = 904
    Height = 5
    Cursor = crVSplit
    Align = alBottom
    ExplicitTop = 400
  end
  object pnlTop: TPanel
    Left = 0
    Top = 0
    Width = 904
    Height = 49
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object lblSeason: TLabel
      Left = 16
      Top = 16
      Width = 41
      Height = 15
      Caption = 'Season:'
    end
    object edSeason: TEdit
      Left = 63
      Top = 13
      Width = 65
      Height = 23
      TabOrder = 0
      Text = '2025'
    end
    object btnPlayByPlay: TButton
      Left = 152
      Top = 12
      Width = 110
      Height = 25
      Caption = 'Play-by-play'
      TabOrder = 1
      OnClick = btnPlayByPlayClick
    end
    object btnRosters: TButton
      Left = 268
      Top = 12
      Width = 90
      Height = 25
      Caption = 'Rosters'
      TabOrder = 2
      OnClick = btnRostersClick
    end
    object btnSchedules: TButton
      Left = 364
      Top = 12
      Width = 90
      Height = 25
      Caption = 'Schedules'
      TabOrder = 3
      OnClick = btnSchedulesClick
    end
    object btnWeekly: TButton
      Left = 460
      Top = 12
      Width = 110
      Height = 25
      Caption = 'Weekly stats'
      TabOrder = 4
      OnClick = btnWeeklyClick
    end
  end
  object Grid: TDBGrid
    Left = 0
    Top = 49
    Width = 904
    Height = 374
    Align = alClient
    DataSource = DataSource1
    TabOrder = 1
    TitleFont.Charset = DEFAULT_CHARSET
    TitleFont.Color = clWindowText
    TitleFont.Height = -12
    TitleFont.Name = 'Segoe UI'
    TitleFont.Style = []
  end
  object pnlBottom: TPanel
    Left = 0
    Top = 428
    Width = 904
    Height = 133
    Align = alBottom
    BevelOuter = bvNone
    TabOrder = 2
    object Log: TMemo
      Left = 0
      Top = 0
      Width = 904
      Height = 133
      Align = alClient
      Color = clBlack
      Font.Charset = ANSI_CHARSET
      Font.Color = clLime
      Font.Height = -12
      Font.Name = 'Consolas'
      Font.Style = []
      ParentFont = False
      ReadOnly = True
      ScrollBars = ssVertical
      TabOrder = 0
    end
  end
  object DataSource1: TDataSource
    Left = 720
    Top = 96
  end
end
