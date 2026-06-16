{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 6 ingestion pipeline
  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

unit Types;

interface

uses
  System.SysUtils, System.Generics.Collections;

type
  { A loaded source document, after the loading dock has done its work.
    Every loader (PDF, DOCX, HTML, plain text) returns one of these. }
  TLoadedDocument = record
    SourcePath:   string;     // full path to the original file
    SourceFormat: string;     // 'pdf', 'docx', 'html', 'txt'
    Title:        string;     // from document metadata or filename
    Text:         string;     // cleaned plain text
    LastModified: TDateTime;  // from the file system
  end;

  { One chunk produced by the chunker. The fingerprint (embedding) is
    held separately; the chunk's text plus this metadata are everything
    the rest of the pipeline needs. }
  TChunk = record
    ChunkID:      string;   // stable identifier: 'gtkyod-pdf-001-c03'
    SourcePath:   string;   // from TLoadedDocument
    SourceFormat: string;   // from TLoadedDocument
    Title:        string;   // from TLoadedDocument
    SeqNum:       Integer;  // 0, 1, 2 ... within the source document
    Text:         string;
    CharCount:    Integer;
  end;

  TChunkArray = TArray<TChunk>;

  { Settings for one corpus, loaded from <corpus>/config/settings.ini. }
  TCorpusSettings = record
    SourceDir:        string;   // 'source_fake' or 'source_real'
    Provider:         string;   // 'claude' or 'ollama'
    EmbeddingProvider:string;   // 'voyage' (today; 'ollama' later)
    EmbeddingModel:   string;   // 'voyage-3.5-lite'
    EmbeddingDim:     Integer;  // 1024 for voyage-3.5-lite
    ChunkSizeChars:   Integer;  // ~2000 chars  (= ~500 tokens)
    OverlapChars:     Integer;  // ~200 chars   (= ~50 tokens)
    SecretsPath:      string;   // path to secrets.ini
    GenerationModel:  string;   // 'claude-sonnet-4-6'
    MaxTokens:        Integer;  // Claude response limit, e.g. 1024
    TopK:             Integer;  // how many chunks to retrieve per query
  end;

  { One row from RetrieveTopK — a chunk plus how close its fingerprint was
    to the question's fingerprint. Smaller Distance = closer match. }
  TQueryResult = record
    Chunk:    TChunk;
    Distance: Single;
  end;
  TQueryResultArray = TArray<TQueryResult>;

  EUnsupportedFormat = class(Exception);
  ECorpusConfig      = class(Exception);
  EVoyage            = class(Exception);

implementation

end.
