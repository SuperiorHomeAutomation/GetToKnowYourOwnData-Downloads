{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 6 ingestion pipeline
  Loader.pas — the dispatcher. One routine reads any supported file and
               returns a uniform TLoadedDocument record.
  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

unit Loader;

interface

uses
  System.SysUtils, System.IOUtils, Types,
  PDFExtract, DOCXExtract, HTMLExtract, TextExtract;

function LoadDocument(const Path: string): TLoadedDocument;
function IsSupportedFile(const Path: string): Boolean;

implementation

function IsSupportedFile(const Path: string): Boolean;
var Ext: string;
begin
  Ext := LowerCase(TPath.GetExtension(Path));
  Result := (Ext = '.pdf')  or (Ext = '.docx') or
            (Ext = '.html') or (Ext = '.htm')  or
            (Ext = '.txt')  or (Ext = '.md');
end;

{ PDFExtract.ExtractPDFText returns plain text only; the dispatcher needs a
  TLoadedDocument. This thin adapter fills in the record. }
function ExtractPDFAsDocument(const Path: string): TLoadedDocument;
begin
  Result.SourcePath   := Path;
  Result.SourceFormat := 'pdf';
  Result.Title        := TPath.GetFileNameWithoutExtension(Path);
  Result.LastModified := TFile.GetLastWriteTime(Path);
  Result.Text         := ExtractPDFText(Path);
end;

function LoadDocument(const Path: string): TLoadedDocument;
var Ext: string;
begin
  Ext := LowerCase(TPath.GetExtension(Path));
  if      Ext = '.pdf'                      then Result := ExtractPDFAsDocument(Path)
  else if Ext = '.docx'                     then Result := LoadDOCX(Path)
  else if (Ext = '.html') or (Ext = '.htm') then Result := LoadHTML(Path)
  else if (Ext = '.txt')  or (Ext = '.md')  then Result := LoadText(Path)
  else
    raise EUnsupportedFormat.CreateFmt(
      'No loader for "%s" (extension %s)', [Path, Ext]);
end;

end.
