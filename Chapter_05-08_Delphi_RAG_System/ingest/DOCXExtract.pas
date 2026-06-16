{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 6 ingestion pipeline
  DOCXExtract.pas — read a .docx as a ZIP, pull word/document.xml, strip the
                    XML tags. No third-party DOCX library required.
  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

unit DOCXExtract;

interface

uses
  System.SysUtils, System.IOUtils, System.Classes, System.Zip,
  System.RegularExpressions, Types;

function LoadDOCX(const Path: string): TLoadedDocument;

implementation

{ Walk the document.xml, keep what's inside <w:t> elements, insert two
  newlines wherever a <w:p> closes (paragraph break). Everything else is
  dropped. Good enough for body text; loses formatting and tables. }
function StripDocxXML(const XML: string): string;
var
  Builder: TStringBuilder;
  Matches: TMatchCollection;
  M: TMatch;
  Tag, Body: string;
  i: Integer;
begin
  Builder := TStringBuilder.Create;
  try
    { Walk every <...>...</...> pair plus loose text. The regex finds
      <w:t...>...</w:t> blocks and </w:p> markers. }
    Matches := TRegEx.Matches(
      XML,
      '<w:t[^>]*>([\s\S]*?)</w:t>|</w:p>',
      [roIgnoreCase]);

    for i := 0 to Matches.Count - 1 do
    begin
      M := Matches[i];
      Tag := M.Value;
      if Tag.StartsWith('<w:t', True) then
      begin
        Body := M.Groups[1].Value;
        { Decode the handful of XML entities Word actually emits. }
        Body := Body
          .Replace('&lt;',   '<', [rfReplaceAll])
          .Replace('&gt;',   '>', [rfReplaceAll])
          .Replace('&quot;', '"', [rfReplaceAll])
          .Replace('&apos;', '''', [rfReplaceAll])
          .Replace('&amp;',  '&', [rfReplaceAll]);
        Builder.Append(Body);
      end
      else if Tag.Equals('</w:p>') then
        Builder.Append(sLineBreak + sLineBreak);
    end;

    Result := Builder.ToString.Trim;
  finally
    Builder.Free;
  end;
end;

function LoadDOCX(const Path: string): TLoadedDocument;
var
  Zip:    TZipFile;
  Stream: TStream;
  Header: TZipHeader;
  Reader: TStreamReader;
  XML:    string;
begin
  Result.SourcePath   := Path;
  Result.SourceFormat := 'docx';
  Result.Title        := TPath.GetFileNameWithoutExtension(Path);
  Result.LastModified := TFile.GetLastWriteTime(Path);

  Zip := TZipFile.Create;
  try
    Zip.Open(Path, zmRead);
    Zip.Read('word/document.xml', Stream, Header);
    try
      Reader := TStreamReader.Create(Stream, TEncoding.UTF8);
      try
        XML := Reader.ReadToEnd;
      finally
        Reader.Free;
      end;
    finally
      Stream.Free;
    end;
  finally
    Zip.Free;
  end;

  Result.Text := StripDocxXML(XML);
end;

end.
