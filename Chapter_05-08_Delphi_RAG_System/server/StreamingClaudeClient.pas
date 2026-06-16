(* ---------------------------------------------------------------------------
  Get to Know Your Own Data - Chapter 8 web service
  StreamingClaudeClient.pas - Anthropic Messages API client that streams
                              text-delta tokens to a callback as Claude
                              produces them. This is the upstream half of
                              the SSE pipeline; Server.dpr forwards each
                              delta on to the browser.

  Uses System.Net.HttpClient (same library as ClaudeClient.pas from
  Chapter 7) so no extra DLLs are needed - Windows' SChannel handles TLS.

  Anthropic streaming docs:
      https://docs.anthropic.com/en/api/messages-streaming

  The wire format is itself SSE. Each event looks like:
      event: content_block_delta
      data: {"type":"content_block_delta","index":0,
             "delta":{"type":"text_delta","text":"Hello"}}

  We only care about content_block_delta events whose delta is a text_delta;
  every other event type is ignored.

  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- *)

unit StreamingClaudeClient;

interface

uses
  System.SysUtils, System.Classes, System.JSON, System.NetConsts,
  System.Net.HttpClient, System.Net.URLClient,
  Types;

type
  EClaudeStream = class(Exception);

  TTextDeltaProc = reference to procedure(const Delta: string);

  // Custom write-only stream the HTTP client writes into. Every Write call
  // appends bytes to FBuf, splits on blank-line boundaries, parses each
  // event, and dispatches any text deltas to FOnDelta.
  TSSEParseStream = class(TStream)
  private
    FBuf:     TBytes;
    FOnDelta: TTextDeltaProc;
    procedure ProcessBuffer;
    procedure HandleEvent(const EventBlock: string);
  public
    constructor Create(const AOnDelta: TTextDeltaProc);
    function Write(const Buffer; Count: Longint): Longint; override;
    function Read(var Buffer; Count: Longint): Longint; override;
    function Seek(const Offset: Int64; Origin: TSeekOrigin): Int64; override;
  end;

  TStreamingClaudeClient = class
  private
    FAPIKey:    string;
    FModel:     string;
    FMaxTokens: Integer;
    FBaseURL:   string;
    FHTTP:      THTTPClient;
    function BuildRequestBody(const Prompt: string): string;
  public
    constructor Create(const APIKey: string;
                       const Model: string = 'claude-sonnet-4-6';
                       MaxTokens: Integer = 1024);
    destructor Destroy; override;

    // Send a prompt; OnDelta is called repeatedly with chunks of text as
    // Claude produces them. Returns when Claude is done. Not thread-safe;
    // the server serialises calls with a per-corpus lock.
    procedure Ask(const Prompt: string; const OnDelta: TTextDeltaProc);
  end;

implementation

const
  DEFAULT_BASE_URL  = 'https://api.anthropic.com/v1';
  ANTHROPIC_VERSION = '2023-06-01';

{ TSSEParseStream }

constructor TSSEParseStream.Create(const AOnDelta: TTextDeltaProc);
begin
  inherited Create;
  FOnDelta := AOnDelta;
  SetLength(FBuf, 0);
end;

function TSSEParseStream.Write(const Buffer; Count: Longint): Longint;
var
  OldLen: Integer;
begin
  if Count <= 0 then Exit(0);
  OldLen := Length(FBuf);
  SetLength(FBuf, OldLen + Count);
  Move(Buffer, FBuf[OldLen], Count);
  ProcessBuffer;
  Result := Count;
end;

function TSSEParseStream.Read(var Buffer; Count: Longint): Longint;
begin
  Result := 0;  // write-only sink
end;

function TSSEParseStream.Seek(const Offset: Int64; Origin: TSeekOrigin): Int64;
begin
  Result := 0;  // not seekable
end;

procedure TSSEParseStream.ProcessBuffer;
var
  S:        string;
  Boundary: Integer;
  Block:    string;
  Tail:     TBytes;
begin
  // Treat the buffer as UTF-8 text. We look for blank-line boundaries
  // ('\n\n' or '\r\n\r\n') which terminate one SSE event.
  S := TEncoding.UTF8.GetString(FBuf);
  while True do
  begin
    Boundary := Pos(#10#10, S);
    if Boundary = 0 then
      Boundary := Pos(#13#10#13#10, S);
    if Boundary = 0 then Break;

    Block := Copy(S, 1, Boundary - 1);
    // Skip the blank-line delimiter, whether 2 chars or 4.
    if Copy(S, Boundary, 4) = #13#10#13#10 then
      Delete(S, 1, Boundary + 3)
    else
      Delete(S, 1, Boundary + 1);

    HandleEvent(Block);
  end;

  // Whatever is left is the unfinished tail; keep it for the next Write.
  Tail := TEncoding.UTF8.GetBytes(S);
  SetLength(FBuf, Length(Tail));
  if Length(Tail) > 0 then
    Move(Tail[0], FBuf[0], Length(Tail));
end;

procedure TSSEParseStream.HandleEvent(const EventBlock: string);
var
  Lines:    TArray<string>;
  Line:     string;
  DataLine: string;
  JSON:     TJSONValue;
  Obj:      TJSONObject;
  EvType:   string;
  Delta:    TJSONObject;
  DeltaTyp: string;
  TextStr:  string;
begin
  // An event block is one or more "field: value" lines. We want the
  // accumulated data: lines. Anthropic always sends single-line data
  // fields, so a single Trim is enough.
  Lines := EventBlock.Split([#10, #13], TStringSplitOptions.ExcludeEmpty);
  DataLine := '';
  for Line in Lines do
    if Line.StartsWith('data:') then
      DataLine := Line.Substring(5).Trim;

  if DataLine = '' then Exit;

  JSON := TJSONObject.ParseJSONValue(DataLine);
  if not (JSON is TJSONObject) then
  begin
    if Assigned(JSON) then JSON.Free;
    Exit;
  end;

  try
    Obj := TJSONObject(JSON);
    EvType := Obj.GetValue<string>('type', '');
    if EvType <> 'content_block_delta' then Exit;

    Delta := Obj.GetValue('delta') as TJSONObject;
    if Delta = nil then Exit;

    DeltaTyp := Delta.GetValue<string>('type', '');
    if DeltaTyp <> 'text_delta' then Exit;

    TextStr := Delta.GetValue<string>('text', '');
    if (TextStr <> '') and Assigned(FOnDelta) then
      FOnDelta(TextStr);
  finally
    JSON.Free;
  end;
end;

{ TStreamingClaudeClient }

constructor TStreamingClaudeClient.Create(const APIKey, Model: string;
                                          MaxTokens: Integer);
begin
  inherited Create;
  FAPIKey    := APIKey;
  FModel     := Model;
  FMaxTokens := MaxTokens;
  FBaseURL   := DEFAULT_BASE_URL;
  FHTTP      := THTTPClient.Create;
  FHTTP.ConnectionTimeout := 30000;
  FHTTP.ResponseTimeout   := 120000;
end;

destructor TStreamingClaudeClient.Destroy;
begin
  FHTTP.Free;
  inherited;
end;

function TStreamingClaudeClient.BuildRequestBody(const Prompt: string): string;
var
  ReqObj, UserMsg: TJSONObject;
  Messages:        TJSONArray;
begin
  UserMsg := TJSONObject.Create;
  UserMsg.AddPair('role',    'user');
  UserMsg.AddPair('content', Prompt);

  Messages := TJSONArray.Create;
  Messages.AddElement(UserMsg);

  ReqObj := TJSONObject.Create;
  try
    ReqObj.AddPair('model',      FModel);
    ReqObj.AddPair('max_tokens', TJSONNumber.Create(FMaxTokens));
    ReqObj.AddPair('stream',     TJSONBool.Create(True));
    ReqObj.AddPair('messages',   Messages);
    Result := ReqObj.ToJSON;
  finally
    ReqObj.Free;  // also frees Messages and UserMsg
  end;
end;

procedure TStreamingClaudeClient.Ask(const Prompt: string;
                                     const OnDelta: TTextDeltaProc);
var
  ReqStrm: TStringStream;
  Sink:    TSSEParseStream;
  Resp:    IHTTPResponse;
begin
  FHTTP.CustomHeaders['x-api-key']         := FAPIKey;
  FHTTP.CustomHeaders['anthropic-version'] := ANTHROPIC_VERSION;
  FHTTP.CustomHeaders['accept']            := 'text/event-stream';
  FHTTP.ContentType := 'application/json';

  ReqStrm := TStringStream.Create(BuildRequestBody(Prompt), TEncoding.UTF8);
  Sink    := TSSEParseStream.Create(OnDelta);
  try
    // THTTPClient writes response bytes to Sink as they arrive; Sink's
    // overridden Write does SSE event parsing inline.
    Resp := FHTTP.Post(FBaseURL + '/messages', ReqStrm, Sink);
    if Resp.StatusCode <> 200 then
      raise EClaudeStream.CreateFmt(
        'Claude API returned %d (streaming).', [Resp.StatusCode]);
  finally
    Sink.Free;
    ReqStrm.Free;
  end;
end;

end.
                                                                                                                                                                                                                                                                                                                                 