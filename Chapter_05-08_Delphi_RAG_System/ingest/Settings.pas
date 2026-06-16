{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 6 ingestion pipeline
  Settings.pas — loads <corpus>/config/settings.ini and the API key from
                 secrets.ini.
  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

unit Settings;

interface

uses
  System.SysUtils, System.IniFiles, System.IOUtils, Types;

function LoadCorpusSettings(const CorpusPath: string): TCorpusSettings;
function LoadVoyageAPIKey  (const SecretsPath: string): string;
function LoadClaudeAPIKey  (const SecretsPath: string): string;

implementation

function ResolveSecretsPath(const Raw: string): string;
var
  HomeDir: string;
begin
  { Allow ~/secrets.ini style. On Windows, '~' means %USERPROFILE%
    (C:\Users\<name>), not AppData\Roaming — TPath.GetHomePath returns the
    latter on Windows, which is not what a Unix-trained reader expects. }
  if Raw.StartsWith('~') then
  begin
    {$IFDEF MSWINDOWS}
    HomeDir := GetEnvironmentVariable('USERPROFILE');
    if HomeDir = '' then
      HomeDir := TPath.GetHomePath;
    {$ELSE}
    HomeDir := TPath.GetHomePath;
    {$ENDIF}
    Result := TPath.Combine(HomeDir, Raw.Substring(1).TrimLeft(['\', '/']));
  end
  else
    Result := Raw;
end;

function LoadCorpusSettings(const CorpusPath: string): TCorpusSettings;
var
  Ini:  TIniFile;
  Path: string;
begin
  Path := TPath.Combine(TPath.Combine(CorpusPath, 'config'), 'settings.ini');
  if not TFile.Exists(Path) then
    raise ECorpusConfig.CreateFmt('Missing corpus config: %s', [Path]);

  Ini := TIniFile.Create(Path);
  try
    Result.SourceDir         := Ini.ReadString ('source',    'source_dir',          'source_fake');
    Result.Provider          := Ini.ReadString ('provider',  'provider',            'claude');
    Result.EmbeddingProvider := Ini.ReadString ('provider',  'embedding_provider',  'voyage');
    Result.EmbeddingModel    := Ini.ReadString ('provider',  'embedding_model',     'voyage-3.5-lite');
    Result.EmbeddingDim      := Ini.ReadInteger('provider',  'embedding_dim',       1024);
    Result.GenerationModel   := Ini.ReadString ('provider',  'generation_model',    'claude-sonnet-4-6');
    Result.MaxTokens         := Ini.ReadInteger('provider',  'max_tokens',          1024);
    Result.TopK              := Ini.ReadInteger('retrieval', 'top_k',               5);
    Result.ChunkSizeChars    := Ini.ReadInteger('chunking',  'chunk_size_chars',    2000);
    Result.OverlapChars      := Ini.ReadInteger('chunking',  'overlap_chars',       200);
    Result.SecretsPath       := ResolveSecretsPath(
                                Ini.ReadString ('secrets',   'secrets_path',        '~\secrets.ini'));
  finally
    Ini.Free;
  end;
end;

function LoadVoyageAPIKey(const SecretsPath: string): string;
var
  Ini: TIniFile;
begin
  if not TFile.Exists(SecretsPath) then
    raise ECorpusConfig.CreateFmt(
      'Missing secrets file: %s. Create it with a [secrets] section ' +
      'containing voyage_api_key = vk_...', [SecretsPath]);

  Ini := TIniFile.Create(SecretsPath);
  try
    Result := Ini.ReadString('secrets', 'voyage_api_key', '').Trim;
    if Result = '' then
      raise ECorpusConfig.Create(
        'voyage_api_key not set in secrets.ini. ' +
        'Add: [secrets]'#10'voyage_api_key = vk_...');
  finally
    Ini.Free;
  end;
end;

function LoadClaudeAPIKey(const SecretsPath: string): string;
var
  Ini: TIniFile;
begin
  if not TFile.Exists(SecretsPath) then
    raise ECorpusConfig.CreateFmt(
      'Missing secrets file: %s. Create it with a [secrets] section ' +
      'containing claude_api_key = sk-ant-...', [SecretsPath]);

  Ini := TIniFile.Create(SecretsPath);
  try
    Result := Ini.ReadString('secrets', 'claude_api_key', '').Trim;
    if Result = '' then
      raise ECorpusConfig.Create(
        'claude_api_key not set in secrets.ini. ' +
        'Add to your secrets.ini under [secrets]:'#10 +
        'claude_api_key = sk-ant-...');
  finally
    Ini.Free;
  end;
end;

end.
