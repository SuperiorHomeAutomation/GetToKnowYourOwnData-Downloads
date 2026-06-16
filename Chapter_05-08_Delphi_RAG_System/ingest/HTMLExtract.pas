{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 6 ingestion pipeline
  HTMLExtract.pas — strip an HTML file to plain text. No third-party HTML
                    parser required. Good enough for saved-from-browser web
                    pages and simple article HTML.
  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

unit HTMLExtract;

interface

uses
  System.SysUtils, System.IOUtils, System.RegularExpressions, Types;

function LoadHTML(const Path: string): TLoadedDocument;

implementation

function DecodeEntities(const S: string): string;
begin
  Result := S
    .Replace('&nbsp;',  ' ',   [rfReplaceAll])
    .Replace('&amp;',   '&',   [rfReplaceAll])
    .Replace('&lt;',    '<',   [rfReplaceAll])
    .Replace('&gt;',    '>',   [rfReplaceAll])
    .Replace('&quot;',  '"',   [rfReplaceAll])
    .Replace('&#39;',   '''',  [rfReplaceAll])
    .Replace('&apos;',  '''',  [rfReplaceAll])
    .Replace('&mdash;', '—',   [rfReplaceAll])
    .Replace('&ndash;', '–',   [rfReplaceAll])
    .Replace('&hellip;','…',   [rfReplaceAll]);
end;

function ExtractTitle(const HTML: string): string;
var
  M: TMatch;
begin
  M := TRegEx.Match(HTML, '<title[^>]*>([\s\S]*?)</title>', [roIgnoreCase]);
  if M.Success then
    Result := DecodeEntities(M.Groups[1].Value.Trim)
  else
    Result := '';
end;

function StripHTML(const HTML: string): string;
var
  Body: string;
begin
  Body := HTML;
  { Drop <script> and <style> blocks entirely — body text only. }
  Body := TRegEx.Replace(Body, '<script[\s\S]*?</script>', '', [roIgnoreCase]);
  Body := TRegEx.Replace(Body, '<style[\s\S]*?</style>',   '', [roIgnoreCase]);

  { Turn block-level boundaries into paragraph breaks. }
  Body := TRegEx.Replace(Body, '<(br|/p|/div|/li|/h[1-6]|/tr)[^>]*>',
                         sLineBreak + sLineBreak,
                         [roIgnoreCase]);

  { Strip every remaining tag. }
  Body := TRegEx.Replace(Body, '<[^>]+>', '', []);

  { Decode entities and collapse runs of blank lines. }
  Body := DecodeEntities(Body);
  Body := TRegEx.Replace(Body, '\s*\r?\n\s*\r?\n\s*',
                         sLineBreak + sLineBreak, []);
  Result := Body.Trim;
end;

function LoadHTML(const Path: string): TLoadedDocument;
var
  HTML: string;
  T:    string;
begin
  Result.SourcePath   := Path;
  Result.SourceFormat := 'html';
  Result.Title        := TPath.GetFileNameWithoutExtension(Path);
  Result.LastModified := TFile.GetLastWriteTime(Path);

  HTML := TFile.ReadAllText(Path, TEncoding.UTF8);
  T := ExtractTitle(HTML);
  if T <> '' then
    Result.Title := T;
  Result.Text := StripHTML(HTML);
end;

end.
