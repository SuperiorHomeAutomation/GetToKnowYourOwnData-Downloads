{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 6 ingestion pipeline
  VoyageClient.pas — direct HTTPS client for Voyage AI's embeddings API.

  Why direct HTTPS rather than through TMS AI Studio's TTMSMCPCloudAI?
  At the time of writing (June 2026), TMS AI Studio does not include
  Voyage in its set of providers. So we call the Voyage REST API
  ourselves, using System.Net.HttpClient. The book's narrative explains
  why Voyage was chosen as the embeddings cataloger anyway.

  Voyage docs: https://docs.voyageai.com/reference/embeddings-api

  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

unit VoyageClient;

interface

uses
  System.SysUtils, System.Classes, System.JSON, System.NetConsts,
  System.Net.HttpClient, System.Net.URLClient, System.Net.Mime,
  System.Generics.Collections, Types;

type
  TVoyageClient = class
  private
    FAPIKey:    string;
    FModel:     string;
    FBaseURL:   string;
    FHTTP:      THTTPClient;
    function EmbedOne(const Text, InputType: string): TArray<Single>;
  public
    constructor Create(const APIKey: string; const Model: string = 'voyage-3.5-lite');
    destructor Destroy; override;

    { InputType is 'document' (default) for chunks being indexed and
      'query' for the user's question at retrieval time. Voyage tunes the
      vectors slightly for each direction. }
    function EmbedDocument(const Text: string): TArray<Single>;
    function EmbedQuery   (const Text: string): TArray<Single>;
  end;

implementation

const
  DEFAULT_BASE_URL = 'https://api.voyageai.com/v1';

constructor TVoyageClient.Create(const APIKey, Model: string);
begin
  inherited Create;
  FAPIKey  := APIKey;
  FModel   := Model;
  FBaseURL := DEFAULT_BASE_URL;
  FHTTP    := THTTPClient.Create;
  FHTTP.ConnectionTimeout := 30000;
  FHTTP.ResponseTimeout   := 60000;
end;

destructor TVoyageClient.Destroy;
begin
  FHTTP.Free;
  inherited;
end;

{ Build the JSON request body for a single embed call. }
function BuildEmbedRequest(const Text, Model, InputType: string): string;
var
  Req:    TJSONObject;
  Inputs: TJSONArray;
begin
  Inputs := TJSONArray.Create;
  Inputs.Add(Text);
  Req := TJSONObject.Create;
  try
    Req.AddPair('input',      Inputs);
    Req.AddPair('model',      Model);
    Req.AddPair('input_type', InputType);
    Result := Req.ToJSON;
  finally
    Req.Free; { also frees Inputs }
  end;
end;

{ Pull a Retry-After header (seconds) out of a response, or 0 if absent. }
function GetRetryAfterSeconds(const Response: IHTTPResponse): Integer;
var
  V: string;
begin
  Result := 0;
  V := Response.HeaderValue['Retry-After'];
  if V <> '' then
    TryStrToInt(V.Trim, Result);
end;

function TVoyageClient.EmbedOne(const Text, InputType: string): TArray<Single>;
const
  MAX_RETRIES       = 5;
  DEFAULT_WAIT_SECS = 21;  // Voyage free-tier limit is 3 RPM = ~20s between calls
var
  ReqStr:   string;
  ReqStrm:  TStringStream;
  Response: IHTTPResponse;
  Body:     string;
  JSON:     TJSONValue;
  Data, FirstObj, EmbObj: TJSONValue;
  EmbArr:   TJSONArray;
  i:        Integer;
  Vector:   TArray<Single>;
  Attempt:  Integer;
  WaitSecs: Integer;
begin
  ReqStr := BuildEmbedRequest(Text, FModel, InputType);

  for Attempt := 1 to MAX_RETRIES do
  begin
    ReqStrm := TStringStream.Create(ReqStr, TEncoding.UTF8);
    try
      FHTTP.CustomHeaders['Authorization'] := 'Bearer ' + FAPIKey;
      FHTTP.ContentType := 'application/json';
      Response := FHTTP.Post(FBaseURL + '/embeddings', ReqStrm);
      Body := Response.ContentAsString(TEncoding.UTF8);
    finally
      ReqStrm.Free;
    end;

    { Rate-limited: Voyage's free tier returns 429 with a Retry-After header.
      Add a payment method at https://dashboard.voyageai.com to lift the
      3-RPM cap (the 200M-token free allowance still applies). }
    if Response.StatusCode = 429 then
    begin
      if Attempt = MAX_RETRIES then
        raise EVoyage.CreateFmt(
          'Voyage API rate-limited after %d retries. Add a payment method ' +
          'on the Voyage dashboard to lift the free-tier 3 RPM cap.',
          [MAX_RETRIES]);
      WaitSecs := GetRetryAfterSeconds(Response);
      if WaitSecs <= 0 then WaitSecs := DEFAULT_WAIT_SECS;
      WriteLn(Format('  rate-limited; waiting %d s then retrying', [WaitSecs]));
      Sleep(WaitSecs * 1000);
      Continue;
    end;

    if Response.StatusCode <> 200 then
      raise EVoyage.CreateFmt(
        'Voyage API returned %d: %s', [Response.StatusCode, Body]);

    Break;  // success — fall through to JSON parsing
  end;

  JSON := TJSONObject.ParseJSONValue(Body);
  if JSON = nil then
    raise EVoyage.Create('Voyage API returned non-JSON: ' + Body);
  try
    Data := JSON.GetValue<TJSONArray>('data');
    if (Data = nil) or (TJSONArray(Data).Count = 0) then
      raise EVoyage.Create('Voyage API response missing data[]');

    FirstObj := TJSONArray(Data).Items[0];
    EmbObj   := (FirstObj as TJSONObject).GetValue('embedding');
    if not (EmbObj is TJSONArray) then
      raise EVoyage.Create('Voyage API response missing embedding[]');
    EmbArr := TJSONArray(EmbObj);

    SetLength(Vector, EmbArr.Count);
    for i := 0 to EmbArr.Count - 1 do
      Vector[i] := EmbArr.Items[i].GetValue<Single>;
    Result := Vector;
  finally
    JSON.Free;
  end;
end;

function TVoyageClient.EmbedDocument(const Text: string): TArray<Single>;
begin
  Result := EmbedOne(Text, 'document');
end;

function TVoyageClient.EmbedQuery(const Text: string): TArray<Single>;
begin
  Result := EmbedOne(Text, 'query');
end;

end.
