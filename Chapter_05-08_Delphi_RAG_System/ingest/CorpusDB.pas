{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 6 ingestion pipeline
  CorpusDB.pas — opens embeddings.db (a SQLite database with the sqlite-vec
                 extension loaded), creates the schema if missing, and
                 inserts chunks plus their fingerprints.

  This unit talks to sqlite3.dll directly via the SQLiteFFI bindings. We
  bypass FireDAC for this one component because FireDAC's bundled SQLite
  has extension loading disabled (security default) and its authorizer
  blocks sqlite-vec from registering its vec0 virtual table module. The
  rest of the book uses FireDAC for traditional database work, which is
  what FireDAC is designed for. Extensions are the special case.

  Required DLLs next to the executable on Windows:
    - sqlite3.dll      (https://www.sqlite.org/download.html  — x64 build)
    - vec0.dll         (https://github.com/asg017/sqlite-vec/releases —
                        the file ships as "vec0.dll" — leave it that name)

  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

unit CorpusDB;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, Types, SQLiteFFI;

type
  ESQLiteError = class(Exception);

  TCorpusDB = class
  private
    FDB:       PSQLite3;
    FEmbedDim: Integer;
    procedure Check(rc: Integer; const Where: string);
    procedure Exec(const SQL: string);
    procedure LoadVecExtension;
    procedure EnsureSchema;
  public
    constructor Create(const DBPath: string; EmbeddingDim: Integer);
    destructor Destroy; override;

    procedure InsertChunk(const Chunk: TChunk; const Embedding: TArray<Single>);
    function  ChunkCount: Integer;
    function  RetrieveTopK(const QueryEmbedding: TArray<Single>;
                           K: Integer): TQueryResultArray;
  end;

function EmbeddingToBlob(const V: TArray<Single>): TBytes;

implementation

{ sqlite-vec expects a packed array of little-endian 32-bit floats. On
  Intel/AMD this is what Delphi already gives us. }
function EmbeddingToBlob(const V: TArray<Single>): TBytes;
begin
  SetLength(Result, Length(V) * SizeOf(Single));
  if Length(V) > 0 then
    Move(V[0], Result[0], Length(Result));
end;

{ Surface the SQLite error message attached to FDB when an FFI call returns
  a non-OK code. }
procedure TCorpusDB.Check(rc: Integer; const Where: string);
var Msg: string;
begin
  if rc = SQLITE_OK then Exit;
  Msg := string(AnsiString(sqlite3_errmsg(FDB)));
  raise ESQLiteError.CreateFmt('SQLite error in %s (rc=%d): %s',
                               [Where, rc, Msg]);
end;

procedure TCorpusDB.Exec(const SQL: string);
var
  Utf8:   UTF8String;
  ErrMsg: PAnsiChar;
  rc:     Integer;
  Msg:    string;
begin
  Utf8 := UTF8String(SQL);
  ErrMsg := nil;
  rc := sqlite3_exec(FDB, PAnsiChar(Utf8), nil, nil, @ErrMsg);
  if rc <> SQLITE_OK then
  begin
    Msg := string(AnsiString(ErrMsg));
    sqlite3_free(ErrMsg);
    raise ESQLiteError.CreateFmt(
      'SQLite exec failed (rc=%d): %s'#10'SQL: %s', [rc, Msg, SQL]);
  end;
end;

constructor TCorpusDB.Create(const DBPath: string; EmbeddingDim: Integer);
var
  Utf8: UTF8String;
  rc:   Integer;
begin
  inherited Create;
  FEmbedDim := EmbeddingDim;
  FDB := nil;

  Utf8 := UTF8String(DBPath);
  rc := sqlite3_open_v2(PAnsiChar(Utf8), FDB,
                        SQLITE_OPEN_READWRITE or SQLITE_OPEN_CREATE, nil);
  Check(rc, 'sqlite3_open_v2');

  LoadVecExtension;
  EnsureSchema;
end;

destructor TCorpusDB.Destroy;
begin
  if FDB <> nil then
    sqlite3_close_v2(FDB);
  inherited;
end;

procedure TCorpusDB.LoadVecExtension;
var
  rc:     Integer;
  ErrMsg: PAnsiChar;
  Msg:    string;
begin
  rc := sqlite3_enable_load_extension(FDB, 1);
  Check(rc, 'sqlite3_enable_load_extension(1)');

  ErrMsg := nil;
  rc := sqlite3_load_extension(FDB, 'vec0', 'sqlite3_vec_init', @ErrMsg);
  if rc <> SQLITE_OK then
  begin
    if ErrMsg <> nil then
    begin
      Msg := string(AnsiString(ErrMsg));
      sqlite3_free(ErrMsg);
    end
    else
      Msg := '(no error message from sqlite3_load_extension)';
    raise ESQLiteError.CreateFmt(
      'Failed to load sqlite-vec (rc=%d): %s'#10 +
      'Make sure vec0.dll is in the same folder as the executable.',
      [rc, Msg]);
  end;

  { Re-disable extension loading for security. The vec0 module stays
    registered on this connection. }
  rc := sqlite3_enable_load_extension(FDB, 0);
  Check(rc, 'sqlite3_enable_load_extension(0)');
end;

procedure TCorpusDB.EnsureSchema;
begin
  Exec(
    'CREATE TABLE IF NOT EXISTS chunks ('         + sLineBreak +
    '  chunk_id      TEXT PRIMARY KEY,'           + sLineBreak +
    '  source_path   TEXT NOT NULL,'              + sLineBreak +
    '  source_format TEXT NOT NULL,'              + sLineBreak +
    '  title         TEXT,'                       + sLineBreak +
    '  seq_num       INTEGER NOT NULL,'           + sLineBreak +
    '  char_count    INTEGER NOT NULL,'           + sLineBreak +
    '  text          TEXT NOT NULL,'              + sLineBreak +
    '  created_at    TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP'  + sLineBreak +
    ')');

  Exec(Format(
    'CREATE VIRTUAL TABLE IF NOT EXISTS chunk_vectors '     + sLineBreak +
    'USING vec0(chunk_id TEXT PRIMARY KEY, embedding FLOAT[%d])',
    [FEmbedDim]));
end;

procedure TCorpusDB.InsertChunk(const Chunk: TChunk;
                                const Embedding: TArray<Single>);
const
  TRANSIENT = Pointer(-1);
var
  Stmt: PSQLite3Stmt;
  rc:   Integer;
  SQL:  UTF8String;
  IDU, PathU, FmtU, TitleU, TextU: UTF8String;
  Blob: TBytes;
begin
  if Length(Embedding) <> FEmbedDim then
    raise EVoyage.CreateFmt(
      'Embedding dimension mismatch: got %d, schema expects %d',
      [Length(Embedding), FEmbedDim]);

  { --- 1. INSERT into the metadata table --- }
  SQL := UTF8String(
    'INSERT OR REPLACE INTO chunks ' +
    '(chunk_id, source_path, source_format, title, seq_num, char_count, text) ' +
    'VALUES (?, ?, ?, ?, ?, ?, ?)');
  Stmt := nil;
  rc := sqlite3_prepare_v2(FDB, PAnsiChar(SQL), -1, Stmt, nil);
  Check(rc, 'prepare chunks INSERT');
  try
    IDU    := UTF8String(Chunk.ChunkID);
    PathU  := UTF8String(Chunk.SourcePath);
    FmtU   := UTF8String(Chunk.SourceFormat);
    TitleU := UTF8String(Chunk.Title);
    TextU  := UTF8String(Chunk.Text);

    sqlite3_bind_text(Stmt, 1, PAnsiChar(IDU),    Length(IDU),    TRANSIENT);
    sqlite3_bind_text(Stmt, 2, PAnsiChar(PathU),  Length(PathU),  TRANSIENT);
    sqlite3_bind_text(Stmt, 3, PAnsiChar(FmtU),   Length(FmtU),   TRANSIENT);
    sqlite3_bind_text(Stmt, 4, PAnsiChar(TitleU), Length(TitleU), TRANSIENT);
    sqlite3_bind_int (Stmt, 5, Chunk.SeqNum);
    sqlite3_bind_int (Stmt, 6, Chunk.CharCount);
    sqlite3_bind_text(Stmt, 7, PAnsiChar(TextU),  Length(TextU),  TRANSIENT);

    rc := sqlite3_step(Stmt);
    if rc <> SQLITE_DONE then
      raise ESQLiteError.CreateFmt(
        'INSERT chunks step failed (rc=%d): %s',
        [rc, string(AnsiString(sqlite3_errmsg(FDB)))]);
  finally
    sqlite3_finalize(Stmt);
  end;

  { --- 2. Upsert into the vector virtual table.
        vec0 does NOT honor INSERT OR REPLACE on its primary key, so we
        DELETE-then-INSERT to make the call idempotent across re-runs. --- }

  { 2a. Delete any existing row for this chunk_id (no-op on first ingest). }
  SQL := UTF8String('DELETE FROM chunk_vectors WHERE chunk_id = ?');
  Stmt := nil;
  rc := sqlite3_prepare_v2(FDB, PAnsiChar(SQL), -1, Stmt, nil);
  Check(rc, 'prepare chunk_vectors DELETE');
  try
    IDU := UTF8String(Chunk.ChunkID);
    sqlite3_bind_text(Stmt, 1, PAnsiChar(IDU), Length(IDU), TRANSIENT);
    rc := sqlite3_step(Stmt);
    if rc <> SQLITE_DONE then
      raise ESQLiteError.CreateFmt(
        'DELETE chunk_vectors step failed (rc=%d): %s',
        [rc, string(AnsiString(sqlite3_errmsg(FDB)))]);
  finally
    sqlite3_finalize(Stmt);
  end;

  { 2b. Insert the (possibly fresh) row. }
  SQL := UTF8String(
    'INSERT INTO chunk_vectors (chunk_id, embedding) VALUES (?, ?)');
  Stmt := nil;
  rc := sqlite3_prepare_v2(FDB, PAnsiChar(SQL), -1, Stmt, nil);
  Check(rc, 'prepare chunk_vectors INSERT');
  try
    IDU  := UTF8String(Chunk.ChunkID);
    Blob := EmbeddingToBlob(Embedding);

    sqlite3_bind_text(Stmt, 1, PAnsiChar(IDU), Length(IDU), TRANSIENT);
    sqlite3_bind_blob(Stmt, 2, @Blob[0], Length(Blob), TRANSIENT);

    rc := sqlite3_step(Stmt);
    if rc <> SQLITE_DONE then
      raise ESQLiteError.CreateFmt(
        'INSERT chunk_vectors step failed (rc=%d): %s',
        [rc, string(AnsiString(sqlite3_errmsg(FDB)))]);
  finally
    sqlite3_finalize(Stmt);
  end;
end;

function TCorpusDB.ChunkCount: Integer;
var
  Stmt: PSQLite3Stmt;
  rc:   Integer;
begin
  Result := 0;
  Stmt := nil;
  rc := sqlite3_prepare_v2(FDB, 'SELECT COUNT(*) FROM chunks', -1, Stmt, nil);
  Check(rc, 'prepare ChunkCount');
  try
    if sqlite3_step(Stmt) = SQLITE_ROW then
      Result := sqlite3_column_int(Stmt, 0);
  finally
    sqlite3_finalize(Stmt);
  end;
end;

{ Ask vec0 for the K chunks whose embeddings are nearest to QueryEmbedding,
  joined with the metadata in chunks. Returns the chunks in order of
  ascending distance (closest first). }
function TCorpusDB.RetrieveTopK(const QueryEmbedding: TArray<Single>;
                                K: Integer): TQueryResultArray;
const
  TRANSIENT = Pointer(-1);
var
  Stmt: PSQLite3Stmt;
  rc:   Integer;
  SQL:  UTF8String;
  Blob: TBytes;
  Results: TArray<TQueryResult>;
  Row: TQueryResult;

  function ColText(idx: Integer): string;
  begin
    Result := string(AnsiString(sqlite3_column_text(Stmt, idx)));
  end;

begin
  if Length(QueryEmbedding) <> FEmbedDim then
    raise EVoyage.CreateFmt(
      'Query embedding dimension mismatch: got %d, schema expects %d',
      [Length(QueryEmbedding), FEmbedDim]);

  SQL := UTF8String(
    'SELECT c.chunk_id, c.source_path, c.source_format, c.title, ' +
    '       c.seq_num, c.char_count, c.text, v.distance ' +
    'FROM chunk_vectors v ' +
    'JOIN chunks c ON c.chunk_id = v.chunk_id ' +
    'WHERE v.embedding MATCH ? AND k = ? ' +
    'ORDER BY v.distance');

  Stmt := nil;
  rc := sqlite3_prepare_v2(FDB, PAnsiChar(SQL), -1, Stmt, nil);
  Check(rc, 'prepare RetrieveTopK');
  try
    Blob := EmbeddingToBlob(QueryEmbedding);
    sqlite3_bind_blob(Stmt, 1, @Blob[0], Length(Blob), TRANSIENT);
    sqlite3_bind_int (Stmt, 2, K);

    SetLength(Results, 0);
    while sqlite3_step(Stmt) = SQLITE_ROW do
    begin
      Row.Chunk.ChunkID      := ColText(0);
      Row.Chunk.SourcePath   := ColText(1);
      Row.Chunk.SourceFormat := ColText(2);
      Row.Chunk.Title        := ColText(3);
      Row.Chunk.SeqNum       := sqlite3_column_int(Stmt, 4);
      Row.Chunk.CharCount    := sqlite3_column_int(Stmt, 5);
      Row.Chunk.Text         := ColText(6);
      Row.Distance           := sqlite3_column_double(Stmt, 7);
      SetLength(Results, Length(Results) + 1);
      Results[High(Results)] := Row;
    end;
    Result := Results;
  finally
    sqlite3_finalize(Stmt);
  end;
end;

end.
