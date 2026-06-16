{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 6 ingestion pipeline
  ChunkStore.pas — write each chunk to chunks/<id>.txt as a small JSON
                   header followed by '---' and the chunk text. This is the
                   "corpus laid out in plain view" the book promises.
  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

unit ChunkStore;

interface

uses
  System.SysUtils, System.IOUtils, System.JSON, Types;

procedure WriteChunkToFile(const CorpusPath: string; const Chunk: TChunk);

implementation

procedure WriteChunkToFile(const CorpusPath: string; const Chunk: TChunk);
var
  Dir, Path: string;
  Header:    TJSONObject;
  Body:      string;
begin
  Dir := TPath.Combine(CorpusPath, 'chunks');
  if not TDirectory.Exists(Dir) then
    TDirectory.CreateDirectory(Dir);

  Path := TPath.Combine(Dir, Chunk.ChunkID + '.txt');

  Header := TJSONObject.Create;
  try
    Header.AddPair('chunk_id',      Chunk.ChunkID);
    Header.AddPair('source_path',   Chunk.SourcePath);
    Header.AddPair('source_format', Chunk.SourceFormat);
    Header.AddPair('title',         Chunk.Title);
    Header.AddPair('seq_num',       TJSONNumber.Create(Chunk.SeqNum));
    Header.AddPair('char_count',    TJSONNumber.Create(Chunk.CharCount));
    Body := Header.Format(2) + sLineBreak + '---' + sLineBreak + Chunk.Text;
  finally
    Header.Free;
  end;

  TFile.WriteAllText(Path, Body, TEncoding.UTF8);
end;

end.
