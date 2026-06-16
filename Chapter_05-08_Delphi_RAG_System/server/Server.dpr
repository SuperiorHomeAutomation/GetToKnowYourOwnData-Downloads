(* ---------------------------------------------------------------------------
  Get to Know Your Own Data - Chapter 8 web service
  Server.dpr - the front door, in code.

  An Indy TIdHTTPServer that exposes:
      GET  /                       - serves the visitor page (index.html)
      GET  /app.js, /style.css, ...- static file serving from web\
      GET  /api/health             - 200 OK + corpus count
      GET  /api/corpora            - JSON list of loaded corpora
      POST /api/query/<corpus>     - question in JSON body,
                                     SSE-streamed answer in response

  Usage:
      Server.exe <port> <corpora-root> [<web-root>]

  Example:
      Server.exe 8080 ..\..\corpora ..\..\web

  Built as a console app for development. For production deployment the
  same units wrap into a TService with no other changes (see Ch 8.6).

  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- *)

program Server;

{$APPTYPE CONSOLE}
{$R *.res}

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.JSON,
  System.StrUtils,
  System.SyncObjs,
  System.Generics.Collections,
  System.NetConsts,
  IdContext,
  IdCustomHTTPServer,
  IdHTTPServer,
  IdGlobal,
  IdGlobalProtocols,
  IdSchedulerOfThreadPool,
  Types             in '..\ingest\Types.pas',
  Settings          in '..\ingest\Settings.pas',
  SQLiteFFI         in '..\ingest\SQLiteFFI.pas',
  CorpusDB          in '..\ingest\CorpusDB.pas',
  VoyageClient      in '..\ingest\VoyageClient.pas',
  PromptBuilder     in '..\query\PromptBuilder.pas',
  StreamingClaudeClient in 'StreamingClaudeClient.pas',
  CorpusRegistry    in 'CorpusRegistry.pas';

var
  GRegistry: TCorpusRegistry;
  GWebRoot:  string;

{ ----- small helpers ------------------------------------------------------ }

procedure SendCORSHeaders(AResponseInfo: TIdHTTPResponseInfo);
begin
  // Permissive for development. For production deployment narrow this to
  // the actual front-end origin (see Ch 8.8).
  AResponseInfo.CustomHeaders.Values['Access-Control-Allow-Origin']  := '*';
  AResponseInfo.CustomHeaders.Values['Access-Control-Allow-Methods'] :=
    'POST, GET, OPTIONS';
  AResponseInfo.CustomHeaders.Values['Access-Control-Allow-Headers'] :=
    'Content-Type';
end;

procedure SendJSON(AResponseInfo: TIdHTTPResponseInfo;
                   StatusCode: Integer; const Body: string);
begin
  AResponseInfo.ResponseNo  := StatusCode;
  AResponseInfo.ContentType := 'application/json';
  AResponseInfo.CharSet     := 'utf-8';
  AResponseInfo.ContentText := Body;
end;

procedure SendText(AResponseInfo: TIdHTTPResponseInfo;
                   StatusCode: Integer; const Body: string);
begin
  AResponseInfo.ResponseNo  := StatusCode;
  AResponseInfo.ContentType := 'text/plain';
  AResponseInfo.CharSet     := 'utf-8';
  AResponseInfo.ContentText := Body;
end;

function GuessContentType(const Path: string): string;
begin
  case IndexStr(LowerCase(TPath.GetExtension(Path)),
                ['.html', '.htm', '.js',  '.css', '.json',
                 '.png',  '.jpg', '.jpeg','.gif', '.svg', '.ico', '.txt']) of
    0,1: Result := 'text/html';
    2:   Result := 'application/javascript';
    3:   Result := 'text/css';
    4:   Result := 'application/json';
    5:   Result := 'image/png';
    6,7: Result := 'image/jpeg';
    8:   Result := 'image/gif';
    9:   Result := 'image/svg+xml';
    10:  Result := 'image/x-icon';
    11:  Result := 'text/plain';
  else
    Result := 'application/octet-stream';
  end;
end;

// Write directly to the Indy connection bypassing Indy's normal "build then
// send response" flow. Used for SSE.
procedure StartSSEResponse(AContext: TIdContext;
                           AResponseInfo: TIdHTTPResponseInfo);
var
  Headers: TStringBuilder;
begin
  AResponseInfo.ResponseNo  := 200;
  AResponseInfo.ContentType := 'text/event-stream';
  AResponseInfo.CharSet     := 'utf-8';
  AResponseInfo.CustomHeaders.Values['Cache-Control'] := 'no-cache';
  AResponseInfo.CustomHeaders.Values['X-Accel-Buffering'] := 'no';
  SendCORSHeaders(AResponseInfo);
  // Build headers ourselves and flush so we can stream the body afterward.
  Headers := TStringBuilder.Create;
  try
    Headers.Append('HTTP/1.1 200 OK'#13#10);
    Headers.Append('Content-Type: text/event-stream; charset=utf-8'#13#10);
    Headers.Append('Cache-Control: no-cache'#13#10);
    Headers.Append('Connection: keep-alive'#13#10);
    Headers.Append('Access-Control-Allow-Origin: *'#13#10);
    Headers.Append('X-Accel-Buffering: no'#13#10);
    Headers.Append('Transfer-Encoding: chunked'#13#10);
    Headers.Append(#13#10);
    AContext.Connection.IOHandler.Write(Headers.ToString, IndyTextEncoding_UTF8);
  finally
    Headers.Free;
  end;
  AResponseInfo.HeaderHasBeenWritten := True;
end;

// Write one HTTP chunked-encoding frame containing one SSE event.
procedure WriteSSEChunk(AContext: TIdContext;
                        const EventName, Data: string);
var
  Frame, Wire: string;
begin
  if EventName <> '' then
    Frame := 'event: ' + EventName + #10 + 'data: ' + Data + #10#10
  else
    Frame := 'data: ' + Data + #10#10;

  // chunked transfer encoding: hex length CRLF, payload, CRLF
  Wire := IntToHex(Length(TEncoding.UTF8.GetBytes(Frame)), 1) + #13#10 +
          Frame + #13#10;
  AContext.Connection.IOHandler.Write(Wire, IndyTextEncoding_UTF8);
end;

procedure EndSSEResponse(AContext: TIdContext);
begin
  // chunked terminator
  AContext.Connection.IOHandler.Write('0'#13#10#13#10, IndyTextEncoding_UTF8);
end;

// SSE data: must be on one logical line; we escape newlines as literal "\n".
function EscapeSSEData(const S: string): string;
begin
  Result := StringReplace(S, #13#10, '\n', [rfReplaceAll]);
  Result := StringReplace(Result, #10, '\n', [rfReplaceAll]);
  Result := StringReplace(Result, #13, '\n', [rfReplaceAll]);
end;

{ ----- route handlers ----------------------------------------------------- }

procedure HandleStaticFile(ARequestInfo: TIdHTTPRequestInfo;
                           AResponseInfo: TIdHTTPResponseInfo);
var
  Rel, FullPath: string;
begin
  Rel := ARequestInfo.Document;
  if (Rel = '') or (Rel = '/') then Rel := '/index.html';
  // strip leading '/' and normalise away any '..'
  Rel := Rel.TrimLeft(['/']);
  if Rel.Contains('..') then
  begin
    SendText(AResponseInfo, 400, 'bad path');
    Exit;
  end;
  FullPath := TPath.Combine(GWebRoot, Rel);
  if not TFile.Exists(FullPath) then
  begin
    SendText(AResponseInfo, 404, 'not found: ' + ARequestInfo.Document);
    Exit;
  end;
  AResponseInfo.ResponseNo := 200;
  AResponseInfo.ContentType := GuessContentType(FullPath);
  AResponseInfo.CharSet := 'utf-8';
  AResponseInfo.ContentStream := TFileStream.Create(FullPath,
                                   fmOpenRead or fmShareDenyWrite);
  AResponseInfo.FreeContentStream := True;
end;

procedure HandleHealth(AResponseInfo: TIdHTTPResponseInfo);
var
  JSON: TJSONObject;
begin
  JSON := TJSONObject.Create;
  try
    JSON.AddPair('status',  'ok');
    JSON.AddPair('corpora', TJSONNumber.Create(Length(GRegistry.Names)));
    SendJSON(AResponseInfo, 200, JSON.ToJSON);
  finally
    JSON.Free;
  end;
end;

procedure HandleCorpora(AResponseInfo: TIdHTTPResponseInfo);
var
  Arr:  TJSONArray;
  Name: string;
begin
  Arr := TJSONArray.Create;
  try
    for Name in GRegistry.Names do
      Arr.Add(Name);
    AResponseInfo.ResponseNo  := 200;
    AResponseInfo.ContentType := 'application/json';
    AResponseInfo.CharSet     := 'utf-8';
    AResponseInfo.ContentText := Arr.ToJSON;
  finally
    Arr.Free;
  end;
end;

procedure HandleQuery(const CorpusName: string;
                      AContext: TIdContext;
                      ARequestInfo:  TIdHTTPRequestInfo;
                      AResponseInfo: TIdHTTPResponseInfo);
var
  Ctx:        TCorpusContext;
  Body, Q:    string;
  JSON:       TJSONValue;
  QObj:       TJSONObject;
  QEmbed:     TArray<Single>;
  Chunks:     TQueryResultArray;
  Prompt:     string;
  CitArr:     TJSONArray;
  CitObj:     TJSONObject;
  R:          TQueryResult;
  StreamStarted: Boolean;
begin
  if not GRegistry.TryGet(CorpusName, Ctx) then
  begin
    SendJSON(AResponseInfo, 404,
             Format('{"error":"unknown corpus: %s"}', [CorpusName]));
    Exit;
  end;

  // Read JSON body
  if ARequestInfo.PostStream = nil then
  begin
    SendJSON(AResponseInfo, 400, '{"error":"missing JSON body"}');
    Exit;
  end;
  ARequestInfo.PostStream.Position := 0;
  with TStringStream.Create('', TEncoding.UTF8) do
  try
    CopyFrom(ARequestInfo.PostStream, 0);
    Body := DataString;
  finally
    Free;
  end;

  JSON := TJSONObject.ParseJSONValue(Body);
  if not (JSON is TJSONObject) then
  begin
    if Assigned(JSON) then JSON.Free;
    SendJSON(AResponseInfo, 400, '{"error":"body is not a JSON object"}');
    Exit;
  end;
  try
    QObj := TJSONObject(JSON);
    Q := QObj.GetValue<string>('question', '').Trim;
    if Q = '' then
    begin
      SendJSON(AResponseInfo, 400, '{"error":"missing question"}');
      Exit;
    end;
  finally
    JSON.Free;
  end;

  WriteLn(Format('[%s] %s  "%s"',
                 [FormatDateTime('hh:nn:ss', Now), CorpusName, Q]));

  StreamStarted := False;
  Ctx.Lock.Enter;
  try
    try
      // 1. Embed the question.
      QEmbed := Ctx.Voyage.EmbedQuery(Q);
      // 2. Retrieve top-K chunks.
      Chunks := Ctx.DB.RetrieveTopK(QEmbed, Ctx.Settings.TopK);
      // 3. Build the prompt.
      Prompt := AssemblePrompt(Ctx.Template, Chunks, Q);

      // 4. Begin the SSE response.
      StartSSEResponse(AContext, AResponseInfo);
      StreamStarted := True;

      // 5. Stream answer tokens as Claude produces them.
      Ctx.Claude.Ask(Prompt,
        procedure(const Delta: string)
        begin
          WriteSSEChunk(AContext, '', EscapeSSEData(Delta));
        end);

      // 6. Send citations as a final event.
      CitArr := TJSONArray.Create;
      try
        for R in Chunks do
        begin
          CitObj := TJSONObject.Create;
          CitObj.AddPair('chunk_id',    R.Chunk.ChunkID);
          CitObj.AddPair('source_path', R.Chunk.SourcePath);
          CitObj.AddPair('title',       R.Chunk.Title);
          CitObj.AddPair('seq_num',     TJSONNumber.Create(R.Chunk.SeqNum));
          CitObj.AddPair('distance',    TJSONNumber.Create(R.Distance));
          CitArr.AddElement(CitObj);
        end;
        WriteSSEChunk(AContext, 'citations', CitArr.ToJSON);
      finally
        CitArr.Free;
      end;

      WriteSSEChunk(AContext, 'done', '{}');
      EndSSEResponse(AContext);
    except
      on E: Exception do
      begin
        WriteLn(Format('  ERROR (%s): %s', [E.ClassName, E.Message]));
        if StreamStarted then
        begin
          WriteSSEChunk(AContext, 'error',
            Format('{"class":"%s","message":%s}',
                   [E.ClassName, TJSONString.Create(E.Message).ToJSON]));
          EndSSEResponse(AContext);
        end
        else
        begin
          SendJSON(AResponseInfo, 500,
            Format('{"error":"%s: %s"}', [E.ClassName, E.Message]));
        end;
      end;
    end;
  finally
    Ctx.Lock.Leave;
  end;
end;

{ ----- top-level routing -------------------------------------------------- }

procedure RouteRequest(AContext: TIdContext;
                       ARequestInfo:  TIdHTTPRequestInfo;
                       AResponseInfo: TIdHTTPResponseInfo);
var
  Path:   string;
  Method: string;
  Prefix: string;
  CorpusName: string;
begin
  Path   := ARequestInfo.Document;
  Method := UpperCase(ARequestInfo.Command);

  if Method = 'OPTIONS' then
  begin
    AResponseInfo.ResponseNo := 204;
    SendCORSHeaders(AResponseInfo);
    AResponseInfo.ContentText := '';
    Exit;
  end;

  if (Method = 'GET') and (Path = '/api/health') then
  begin
    HandleHealth(AResponseInfo);
    SendCORSHeaders(AResponseInfo);
    Exit;
  end;

  if (Method = 'GET') and (Path = '/api/corpora') then
  begin
    HandleCorpora(AResponseInfo);
    SendCORSHeaders(AResponseInfo);
    Exit;
  end;

  Prefix := '/api/query/';
  if (Method = 'POST') and Path.StartsWith(Prefix) then
  begin
    CorpusName := Path.Substring(Length(Prefix));
    HandleQuery(CorpusName, AContext, ARequestInfo, AResponseInfo);
    Exit;
  end;

  // Anything else: static files from the web root.
  if Method = 'GET' then
  begin
    HandleStaticFile(ARequestInfo, AResponseInfo);
    Exit;
  end;

  SendText(AResponseInfo, 405, 'method not allowed');
end;

{ ----- main --------------------------------------------------------------- }

var
  HTTPServer: TIdHTTPServer;
  Sched:      TIdSchedulerOfThreadPool;
  Port:       Integer;
  CorporaRoot, WebArg: string;

// Indy's OnCommandGet expects a method-of-object (procedure ... of object),
// not a free-standing procedure, so we wrap the dispatcher in a tiny class.
type
  TServerEvents = class
    procedure HTTPCommandGet(AContext: TIdContext;
                             ARequestInfo: TIdHTTPRequestInfo;
                             AResponseInfo: TIdHTTPResponseInfo);
  end;

procedure TServerEvents.HTTPCommandGet(AContext: TIdContext;
                                      ARequestInfo: TIdHTTPRequestInfo;
                                      AResponseInfo: TIdHTTPResponseInfo);
begin
  try
    RouteRequest(AContext, ARequestInfo, AResponseInfo);
  except
    on E: Exception do
    begin
      WriteLn(Format('  unhandled (%s): %s', [E.ClassName, E.Message]));
      try
        SendJSON(AResponseInfo, 500,
          Format('{"error":"%s: %s"}', [E.ClassName, E.Message]));
      except
      end;
    end;
  end;
end;

var
  GEvents: TServerEvents;

begin
  try
    if ParamCount < 2 then
    begin
      WriteLn('Usage: Server.exe <port> <corpora-root> [<web-root>]');
      WriteLn;
      WriteLn('  Server.exe 8080 ..\..\corpora ..\..\web');
      ExitCode := 64;
      Exit;
    end;

    Port        := StrToInt(ParamStr(1));
    CorporaRoot := ParamStr(2);
    if ParamCount >= 3 then
      WebArg := ParamStr(3)
    else
      WebArg := TPath.Combine(
                  TPath.GetDirectoryName(ParamStr(0)), '..\..\..\web');
    GWebRoot := TPath.GetFullPath(WebArg);

    WriteLn(Format('Loading corpora from %s ...', [CorporaRoot]));
    GRegistry := TCorpusRegistry.Create;
    GRegistry.LoadAllCorpora(CorporaRoot);
    WriteLn(Format('Web root: %s', [GWebRoot]));

    HTTPServer := TIdHTTPServer.Create(nil);
    Sched      := TIdSchedulerOfThreadPool.Create(HTTPServer);
    Sched.PoolSize := 16;
    GEvents    := TServerEvents.Create;
    try
      HTTPServer.Scheduler      := Sched;
      HTTPServer.DefaultPort    := Port;
      HTTPServer.OnCommandGet   := GEvents.HTTPCommandGet;
      HTTPServer.OnCommandOther := GEvents.HTTPCommandGet;  // OPTIONS, etc.
      HTTPServer.Active := True;

      WriteLn(Format('Listening on http://localhost:%d/', [Port]));
      WriteLn('Press Enter to stop.');
      ReadLn;

      HTTPServer.Active := False;
    finally
      HTTPServer.Free;  // also frees Sched
      GEvents.Free;
      GRegistry.Free;
    end;
  except
    on E: Exception do
    begin
      WriteLn(ErrOutput, E.ClassName, ': ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
