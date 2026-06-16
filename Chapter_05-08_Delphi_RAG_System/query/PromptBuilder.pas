(* ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 7 query pipeline
  PromptBuilder.pas — load the prompt template from <corpus>/config/prompts.txt
                      and substitute the retrieved chunks and the user's
                      question into it.

  The template is plain text with two placeholder tokens:
      {retrieved_chunks}
      {question}

  Each retrieved chunk is formatted with a small header so the LLM can
  cite it in its answer:

      [chunk-id: gtkyod-pdf-001-c03]
      Source: example.pdf (chunk 3)

      <the chunk's text>

  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- *)

unit PromptBuilder;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, Types;

function LoadPromptTemplate(const CorpusPath: string): string;
function AssemblePrompt(const Template: string;
                        const Chunks: TQueryResultArray;
                        const Question: string): string;

implementation

function LoadPromptTemplate(const CorpusPath: string): string;
var
  Path: string;
begin
  Path := TPath.Combine(TPath.Combine(CorpusPath, 'config'), 'prompts.txt');
  if not TFile.Exists(Path) then
    raise ECorpusConfig.CreateFmt('Missing prompt template: %s', [Path]);
  Result := TFile.ReadAllText(Path, TEncoding.UTF8);
end;

function FormatChunkForPrompt(const Q: TQueryResult): string;
var
  Title: string;
begin
  Title := Q.Chunk.Title;
  if Title = '' then Title := TPath.GetFileName(Q.Chunk.SourcePath);
  Result :=
    Format('[chunk-id: %s]', [Q.Chunk.ChunkID]) + sLineBreak +
    Format('Source: %s (chunk %d)', [Title, Q.Chunk.SeqNum]) + sLineBreak +
    sLineBreak +
    Q.Chunk.Text + sLineBreak;
end;

function AssemblePrompt(const Template: string;
                        const Chunks: TQueryResultArray;
                        const Question: string): string;
var
  Builder: TStringBuilder;
  Q:       TQueryResult;
begin
  Builder := TStringBuilder.Create;
  try
    for Q in Chunks do
    begin
      Builder.Append(FormatChunkForPrompt(Q));
      Builder.Append(sLineBreak);
    end;
    Result := Template
      .Replace('{retrieved_chunks}', Builder.ToString.TrimRight)
      .Replace('{question}',         Question.Trim);
  finally
    Builder.Free;
  end;
end;

end.
