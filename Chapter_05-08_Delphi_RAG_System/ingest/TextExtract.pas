{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 6 ingestion pipeline
  TextExtract.pas — the simplest loader: read the file's contents as UTF-8.
  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

unit TextExtract;

interface

uses
  System.SysUtils, System.IOUtils, Types;

function LoadText(const Path: string): TLoadedDocument;

implementation

function LoadText(const Path: string): TLoadedDocument;
begin
  Result.SourcePath   := Path;
  Result.SourceFormat := 'txt';
  Result.Title        := TPath.GetFileNameWithoutExtension(Path);
  Result.LastModified := TFile.GetLastWriteTime(Path);
  Result.Text         := TFile.ReadAllText(Path, TEncoding.UTF8);
end;

end.
