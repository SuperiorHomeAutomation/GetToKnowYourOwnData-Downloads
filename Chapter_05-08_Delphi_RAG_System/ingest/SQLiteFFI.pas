{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 6 ingestion pipeline
  SQLiteFFI.pas — direct cdecl bindings to sqlite3.dll.

  Why direct FFI rather than FireDAC?
  FireDAC's bundled SQLite has extension loading disabled for security,
  and its authorizer hook intercepts SELECT load_extension() calls before
  they reach the C layer. Even with EngineLinkage = slDynamic and
  LoadExtensions = 'vec0=sqlite3_vec_init', FireDAC silently swallows
  the load failure, and CREATE VIRTUAL TABLE then fails with "no such
  module: vec0". The cleanest fix is to skip FireDAC for this one
  component and talk to sqlite3.dll the same way we talk to pdfium.dll.

  The sqlite3.dll from sqlite.org has extension loading enabled by default.

  Place sqlite3.dll next to the executable.

  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

unit SQLiteFFI;

interface

const
  { Shared library name differs by OS. Windows links sqlite3.dll; Linux
    links the system SQLite shared object (libsqlite3.so.0). Both must be
    built with extension loading enabled so vec0 can be loaded at runtime. }
{$IFDEF MSWINDOWS}
  SQLITE_DLL = 'sqlite3.dll';
{$ENDIF}
{$IFDEF LINUX}
  SQLITE_DLL = 'libsqlite3.so.0';
{$ENDIF}

  { Result codes — full list at https://www.sqlite.org/rescode.html }
  SQLITE_OK                = 0;
  SQLITE_ERROR             = 1;
  SQLITE_BUSY              = 5;
  SQLITE_ROW               = 100;
  SQLITE_DONE              = 101;

  { Open flags for sqlite3_open_v2 }
  SQLITE_OPEN_READONLY     = $00000001;
  SQLITE_OPEN_READWRITE    = $00000002;
  SQLITE_OPEN_CREATE       = $00000004;
  SQLITE_OPEN_URI          = $00000040;

  { Special destructor sentinels for bind_text / bind_blob }
  SQLITE_STATIC_PTR : Pointer = nil;             // text is constant, no-op
  SQLITE_TRANSIENT_PTR : Pointer = Pointer(-1);  // SQLite makes its own copy

type
  PSQLite3     = Pointer;
  PSQLite3Stmt = Pointer;
  PPAnsiChar   = ^PAnsiChar;

{ --- Connection lifecycle ------------------------------------------------- }

function sqlite3_open_v2(
  const filename: PAnsiChar; var ppDb: PSQLite3;
  flags: Integer; const zVfs: PAnsiChar): Integer; cdecl;
  external SQLITE_DLL;

function sqlite3_close_v2(db: PSQLite3): Integer; cdecl;
  external SQLITE_DLL;

function sqlite3_errmsg(db: PSQLite3): PAnsiChar; cdecl;
  external SQLITE_DLL;

procedure sqlite3_free(p: Pointer); cdecl;
  external SQLITE_DLL;

{ --- Extension loading ---------------------------------------------------- }

function sqlite3_enable_load_extension(
  db: PSQLite3; onoff: Integer): Integer; cdecl;
  external SQLITE_DLL;

function sqlite3_load_extension(
  db: PSQLite3; const zFile: PAnsiChar; const zProc: PAnsiChar;
  pzErrMsg: PPAnsiChar): Integer; cdecl;
  external SQLITE_DLL;

{ --- One-shot SQL --------------------------------------------------------- }

function sqlite3_exec(
  db: PSQLite3; const sql: PAnsiChar;
  callback: Pointer; ctx: Pointer;
  errmsg: PPAnsiChar): Integer; cdecl;
  external SQLITE_DLL;

{ --- Prepared statements -------------------------------------------------- }

function sqlite3_prepare_v2(
  db: PSQLite3; const zSql: PAnsiChar; nByte: Integer;
  var ppStmt: PSQLite3Stmt; pzTail: PPAnsiChar): Integer; cdecl;
  external SQLITE_DLL;

function sqlite3_step(stmt: PSQLite3Stmt): Integer; cdecl;
  external SQLITE_DLL;

function sqlite3_finalize(stmt: PSQLite3Stmt): Integer; cdecl;
  external SQLITE_DLL;

function sqlite3_reset(stmt: PSQLite3Stmt): Integer; cdecl;
  external SQLITE_DLL;

{ --- Parameter binding ---------------------------------------------------- }

function sqlite3_bind_text(
  stmt: PSQLite3Stmt; idx: Integer; const txt: PAnsiChar; n: Integer;
  destructor_: Pointer): Integer; cdecl;
  external SQLITE_DLL;

function sqlite3_bind_int(
  stmt: PSQLite3Stmt; idx: Integer; val: Integer): Integer; cdecl;
  external SQLITE_DLL;

function sqlite3_bind_blob(
  stmt: PSQLite3Stmt; idx: Integer; const data: Pointer; n: Integer;
  destructor_: Pointer): Integer; cdecl;
  external SQLITE_DLL;

function sqlite3_bind_null(
  stmt: PSQLite3Stmt; idx: Integer): Integer; cdecl;
  external SQLITE_DLL;

{ --- Column readers (result-set side) ------------------------------------- }

function sqlite3_column_count(stmt: PSQLite3Stmt): Integer; cdecl;
  external SQLITE_DLL;

function sqlite3_column_int(stmt: PSQLite3Stmt; idx: Integer): Integer; cdecl;
  external SQLITE_DLL;

function sqlite3_column_double(stmt: PSQLite3Stmt; idx: Integer): Double; cdecl;
  external SQLITE_DLL;

function sqlite3_column_text(stmt: PSQLite3Stmt; idx: Integer): PAnsiChar; cdecl;
  external SQLITE_DLL;

function sqlite3_column_bytes(stmt: PSQLite3Stmt; idx: Integer): Integer; cdecl;
  external SQLITE_DLL;

function sqlite3_column_blob(stmt: PSQLite3Stmt; idx: Integer): Pointer; cdecl;
  external SQLITE_DLL;

implementation

end.
