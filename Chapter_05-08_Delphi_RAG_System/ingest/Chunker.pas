{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 6 ingestion pipeline
  Chunker.pas — split a loaded document into chunks of roughly ChunkSizeChars
                characters, with OverlapChars of overlap between adjacent
                chunks. Paragraphs are preserved.
  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

unit Chunker;

interface

uses
  System.SysUtils, System.Classes, System.Character,
  System.Generics.Collections, System.RegularExpressions, Types;

function ChunkDocument(const Doc: TLoadedDocument;
                       DocIndex, ChunkSizeChars, OverlapChars: Integer): TChunkArray;

implementation

function SplitOnDoubleNewline(const Text: string): TArray<string>;
begin
  Result := TRegEx.Split(Text, '\r?\n\s*\r?\n');
end;

{ The tail of S — at most MaxLen chars, preferably ending on a word boundary. }
function TailOf(const S: string; MaxLen: Integer): string;
var Start: Integer;
begin
  if Length(S) <= MaxLen then
    Exit(S);
  Start := Length(S) - MaxLen + 1;
  { Walk forward to the next whitespace to avoid splitting a word. }
  while (Start < Length(S)) and (not S[Start].IsWhiteSpace) do
    Inc(Start);
  Result := Copy(S, Start, MaxInt).TrimLeft;
end;

function ShortFormatOf(const Format: string): string;
begin
  if      Format = 'pdf'  then Result := 'pdf'
  else if Format = 'docx' then Result := 'doc'
  else if Format = 'html' then Result := 'web'
  else if Format = 'txt'  then Result := 'txt'
  else                         Result := 'doc';
end;

function CorpusSlugFromPath(const SourcePath: string): string;
var Parts: TArray<string>;
begin
  { 'corpora/gtkyod/source_fake/x.pdf'  →  'gtkyod'. Falls back to the
    parent directory name if the path does not contain a 'corpora' segment. }
  Parts := SourcePath.Replace('\', '/', [rfReplaceAll]).Split(['/']);
  for var i := 0 to Length(Parts) - 2 do
    if SameText(Parts[i], 'corpora') then
      Exit(Parts[i + 1]);
  if Length(Parts) >= 2 then
    Result := Parts[Length(Parts) - 2]
  else
    Result := 'corpus';
end;

function MakeChunk(const Doc: TLoadedDocument; SeqNum: Integer;
                   const Text: string; DocIndex: Integer): TChunk;
begin
  Result.ChunkID := Format('%s-%s-%.3d-c%.2d', [
                     CorpusSlugFromPath(Doc.SourcePath),
                     ShortFormatOf(Doc.SourceFormat),
                     DocIndex,
                     SeqNum]);
  Result.SourcePath   := Doc.SourcePath;
  Result.SourceFormat := Doc.SourceFormat;
  Result.Title        := Doc.Title;
  Result.SeqNum       := SeqNum;
  Result.Text         := Text.Trim;
  Result.CharCount    := Length(Result.Text);
end;

function ChunkDocument(const Doc: TLoadedDocument;
                       DocIndex, ChunkSizeChars, OverlapChars: Integer): TChunkArray;
var
  Paragraphs: TArray<string>;
  Current:    string;
  ChunkList:  TList<TChunk>;
  P:          string;
  SeqNum:     Integer;
begin
  Paragraphs := SplitOnDoubleNewline(Doc.Text);
  ChunkList  := TList<TChunk>.Create;
  try
    Current  := '';
    SeqNum   := 0;

    for P in Paragraphs do
    begin
      if Trim(P) = '' then Continue;

      if (Length(Current) + Length(P) > ChunkSizeChars) and (Current <> '') then
      begin
        ChunkList.Add(MakeChunk(Doc, SeqNum, Current, DocIndex));
        Inc(SeqNum);
        Current := TailOf(Current, OverlapChars) + sLineBreak + sLineBreak + P;
      end
      else
      begin
        if Current = '' then
          Current := P
        else
          Current := Current + sLineBreak + sLineBreak + P;
      end;
    end;

    if Current.Trim <> '' then
      ChunkList.Add(MakeChunk(Doc, SeqNum, Current, DocIndex));

    Result := ChunkList.ToArray;
  finally
    ChunkList.Free;
  end;
end;

end.
