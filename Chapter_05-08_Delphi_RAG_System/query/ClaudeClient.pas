{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 7 query pipeline
  ClaudeClient.pas — direct HTTPS client for Anthropic's Messages API.

  Why direct HTTPS rather than TMS AI Studio's TTMSMCPCloudAI?
  TTMSMCPCloudAI is excellent for VCL/FMX applications — drop it on a
  form, set Service to claudeSonnet, hook OnExecuted, call Execute. The
  worked example in Chapter 8 uses exactly that pattern for the website.
  For this chapter's *console* query script we keep things simple and
  synchronous: a small HTTPS POST that returns when Claude returns, the
  same shape as VoyageClient.pas from Chapter 6.

  Anthropic Messages API docs:
      https://docs.anthropic.com/en/api/messages

  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

unit ClaudeClient;

interface

uses
  System.SysUtils, System.Classes, System.JSON, System.NetConsts,
  System.Net.HttpClient, System.Net.URLClient, System.Net.Mime,
  System.Generics.Collections, Types;

type
  EClaude = class(Exception);

  TClaudeClient = class
  private
    FAPIKey:    string;
    FModel:     string;
    FMaxTokens: Integer;
    FBaseURL:   string;
    FHTTP:      THTTPClient;
    function GetRetryAfterSeconds(const Response: IHTTPResponse): Integer;
  public
    constructor Create(const APIKey: string;
                       const Model: string = 'claude-sonnet-4-6';
                       MaxTokens: Integer = 1024);
    destructor Destroy; override;

    { Send a prompt, get a complete answer back (no streaming). }
    function Ask(const Prompt: string): string;
  end;

implementation

const
  DEFAULT_BASE_URL   = 'https://api.anthropic.com/v1';
  ANTHROPIC_VERSION  = '2023-06-01';
  MAX_RETRIES        = 5;
  DEFAULT_WAIT_SECS  = 10;

constructor TClaudeClient.Create(const APIKey, Model: string; MaxTokens: Integer);
begin
  inherited Create;
  FAPIKey    := APIKey;
  FModel     := Model;
  FMaxTokens := MaxTokens;
  FBaseURL   := DEFAULT_BASE_URL;
  FHTTP      := THTTPClient.Create;
  FHTTP.ConnectionTimeout := 30000;
  FHTTP.ResponseTimeout   := 120000;  // Claude can take a while on long answers
end;

destructor TClaudeClient.Destroy;
begin
  FHTTP.Free;
  inherited;
end;

function TClaudeClient.GetRetryAfterSeconds(const Response: IHTTPResponse): Integer;
var V: string;
begin
  Result := 0;
  V := Response.HeaderValue['Retry-After'];
  if V <> '' then
    TryStrToInt(V.Trim, Result);
end;

function TClaudeClient.Ask(const Prompt: string): string;
var
  Body, ReqStr: string;
  ReqStrm:      TStringStream;
  Response:     IHTTPResponse;
  ReqObj:       TJSONObject;
  Messages:     TJSONArray;
  UserMsg:      TJSONObject;
  JSON:         TJSONValue;
  Content:      TJSONArray;
  Block:        TJSONObject;
  Attempt:      Integer;
  WaitSecs:     Integer;
begin
  // Build the JSON request: model, max_tokens, messages array of role+content
  UserMsg := TJSONObject.Create;
  UserMsg.AddPair('role',    'user');
  UserMsg.AddPair('content', Prompt);

  Messages := TJSONArray.Create;
  Messages.AddElement(UserMsg);

  ReqObj := TJSONObject.Create;
  try
    ReqObj.AddPair('model',      FModel);
    ReqObj.AddPair('max_tokens', TJSONNumber.Create(FMaxTokens));
    ReqObj.AddPair('messages',   Messages);
    ReqStr := ReqObj.ToJSON;
  finally
    ReqObj.Free; { also frees Messages and UserMsg }
  end;

  for Attempt := 1 to MAX_RETRIES do
  begin
    ReqStrm := TStringStream.Create(ReqStr, TEncoding.UTF8);
    try
      FHTTP.CustomHeaders['x-api-key']         := FAPIKey;
      FHTTP.CustomHeaders['anthropic-version'] := ANTHROPIC_VERSION;
      FHTTP.ContentType := 'application/json';
      Response := FHTTP.Post(FBaseURL + '/messages', ReqStrm);
      Body := Response.ContentAsString(TEncoding.UTF8);
    finally
      ReqStrm.Free;
    end;

    if Response.StatusCode = 429 then
    begin
      if Attempt = MAX_RETRIES then
        raise EClaude.CreateFmt(
          'Claude API rate-limited after %d retries.', [MAX_RETRIES]);
      WaitSecs := GetRetryAfterSeconds(Response);
      if WaitSecs <= 0 then WaitSecs := DEFAULT_WAIT_SECS;
      WriteLn(Format('  Claude rate-limited; waiting %d s then retrying',
                     [WaitSecs]));
      Sleep(WaitSecs * 1000);
      Continue;
    end;

    if Response.StatusCode <> 200 then
      raise EClaude.CreateFmt(
        'Claude API returned %d: %s', [Response.StatusCode, Body]);

    Break;
  end;

  { Parse the response.  We want content[0].text — the first text block
    in the assistant's reply. }
  JSON := TJSONObject.ParseJSONValue(Body);
  if JSON = nil then
    raise EClaude.Create('Claude API returned non-JSON: ' + Body);
  try
    Content := JSON.GetValue<TJSONArray>('content');
    if (Content = nil) or (Content.Count = 0) then
      raise EClaude.Create('Claude API response missing content[]');

    Block := Content.Items[0] as TJSONObject;
    Result := Block.GetValue('text').Value;
  finally
    JSON.Free;
  end;
end;

end.
