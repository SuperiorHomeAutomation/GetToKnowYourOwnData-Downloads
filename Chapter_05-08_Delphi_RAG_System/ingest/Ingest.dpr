{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 6 ingestion pipeline
  Ingest.dpr — the main console program. Reads a corpus path on the command
               line, loads every supported file from the corpus's source
               folder, chunks each one, embeds each chunk via Voyage, and
               stores everything in embeddings.db plus chunks/.
  Usage:
     Ingest.exe <path-to-corpus>
  Example:
     Ingest.exe D:\corpora\gtkyod
  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

program Ingest;

{$APPTYPE CONSOLE}
{$R *.res}

uses
  System.SysUtils,
  System.IOUtils,
  Types        in 'Types.pas',
  Settings     in 'Settings.pas',
  PDFExtract   in 'PDFExtract.pas',
  DOCXExtract  in 'DOCXExtract.pas',
  HTMLExtract  in 'HTMLExtract.pas',
  TextExtract  in 'TextExtract.pas',
  Loader       in 'Loader.pas',
  Chunker      in 'Chunker.pas',
  VoyageClient in 'VoyageClient.pas',
  SQLiteFFI    in 'SQLiteFFI.pas',
  CorpusDB     in 'CorpusDB.pas',
  ChunkStore   in 'ChunkStore.pas';

procedure IngestCorpus(const CorpusPath: string);
var
  CorpusSettings: TCorpusSettings;
  APIKey:         string;
  SourceDir:      string;
  DBPath:         string;
  Files:          TArray<string>;
  F:              string;
  Doc:            TLoadedDocument;
  Chunks:         TChunkArray;
  Chunk:          TChunk;
  Embedding:      TArray<Single>;
  Voyage:         TVoyageClient;
  DB:             TCorpusDB;
  TotalChunks:    Integer;
  DocIndex:       Integer;
begin
  if not TDirectory.Exists(CorpusPath) then
    raise ECorpusConfig.CreateFmt('Corpus folder does not exist: %s', [CorpusPath]);

  CorpusSettings := LoadCorpusSettings(CorpusPath);
  APIKey         := LoadVoyageAPIKey(CorpusSettings.SecretsPath);

  SourceDir := TPath.Combine(CorpusPath, CorpusSettings.SourceDir);
  if not TDirectory.Exists(SourceDir) then
    raise ECorpusConfig.CreateFmt('Source folder does not exist: %s', [SourceDir]);

  DBPath := TPath.Combine(CorpusPath, 'embeddings.db');

  Voyage := TVoyageClient.Create(APIKey, CorpusSettings.EmbeddingModel);
  DB     := TCorpusDB.Create(DBPath, CorpusSettings.EmbeddingDim);
  try
    Files := TDirectory.GetFiles(SourceDir, '*.*', TSearchOption.soAllDirectories);
    TotalChunks := 0;
    DocIndex    := 0;

    for F in Files do
    begin
      if not IsSupportedFile(F) then Continue;
      Inc(DocIndex);

      WriteLn('Loading: ', F.Replace(CorpusPath + PathDelim, '', []));
      try
        Doc    := LoadDocument(F);
        Chunks := ChunkDocument(Doc,
                                DocIndex,
                                CorpusSettings.ChunkSizeChars,
                                CorpusSettings.OverlapChars);
        WriteLn(Format('  %d chunks produced', [Length(Chunks)]));

        for Chunk in Chunks do
        begin
          WriteChunkToFile(CorpusPath, Chunk);
          Embedding := Voyage.EmbedDocument(Chunk.Text);
          DB.InsertChunk(Chunk, Embedding);
          Inc(TotalChunks);
        end;
      except
        on E: Exception do
          WriteLn('  SKIPPED (', E.ClassName, '): ', E.Message);
      end;
    end;

    WriteLn(Format('Ingestion complete. %d chunks across the corpus.',
                   [TotalChunks]));
  finally
    DB.Free;
    Voyage.Free;
  end;
end;

begin
  try
    if ParamCount < 1 then
    begin
      WriteLn('Usage: Ingest.exe <path-to-corpus>');
      WriteLn('Example:  Ingest.exe D:\corpora\gtkyod');
      ExitCode := 64; { EX_USAGE }
      Exit;
    end;

    IngestCorpus(ParamStr(1));
  except
    on E: Exception do
    begin
      WriteLn(ErrOutput, E.ClassName, ': ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
