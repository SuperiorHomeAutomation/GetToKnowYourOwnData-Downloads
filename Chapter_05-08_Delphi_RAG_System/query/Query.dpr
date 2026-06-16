{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 7 query pipeline
  Query.dpr — the reader at the desk, in code.

  Given a corpus and a question, the program:
     1. embeds the question with the same cataloger that embedded the chunks
     2. asks vec0 for the K chunks closest to that question fingerprint
     3. wraps those chunks in the prompt template
     4. sends the prompt to Claude
     5. prints the answer

  Usage:
      Query.exe <corpus-path>                 - interactive REPL
      Query.exe <corpus-path> "<question>"    - one-shot mode

  Example:
      Query.exe corpora\gtkyod "Who are the seven dwarfs?"

  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

program Query;

{$APPTYPE CONSOLE}
{$R *.res}

uses
  System.SysUtils,
  System.IOUtils,
  Types         in '..\ingest\Types.pas',
  Settings      in '..\ingest\Settings.pas',
  SQLiteFFI     in '..\ingest\SQLiteFFI.pas',
  CorpusDB      in '..\ingest\CorpusDB.pas',
  VoyageClient  in '..\ingest\VoyageClient.pas',
  PromptBuilder in 'PromptBuilder.pas',
  ClaudeClient  in 'ClaudeClient.pas';

procedure AnswerOne(const Question: string;
                    const Template: string;
                    Voyage: TVoyageClient;
                    DB:     TCorpusDB;
                    Claude: TClaudeClient;
                    TopK:   Integer);
var
  QueryEmbedding: TArray<Single>;
  Chunks:         TQueryResultArray;
  Prompt:         string;
  Answer:         string;
  Q:              TQueryResult;
begin
  WriteLn('Retrieving...');
  QueryEmbedding := Voyage.EmbedQuery(Question);
  Chunks := DB.RetrieveTopK(QueryEmbedding, TopK);
  WriteLn(Format('  %d chunks retrieved', [Length(Chunks)]));
  for Q in Chunks do
    WriteLn(Format('    %s  (distance %.4f)', [Q.Chunk.ChunkID, Q.Distance]));

  Prompt := AssemblePrompt(Template, Chunks, Question);

  WriteLn('Calling Claude...');
  Answer := Claude.Ask(Prompt);

  WriteLn;
  WriteLn(Answer);
  WriteLn;
end;

procedure RunQueryLoop(const CorpusPath: string;
                       const OneShotQuestion: string);
var
  CorpusSettings: TCorpusSettings;
  VoyageKey, ClaudeKey: string;
  DBPath, Template, Question: string;
  Voyage: TVoyageClient;
  Claude: TClaudeClient;
  DB:     TCorpusDB;
begin
  if not TDirectory.Exists(CorpusPath) then
    raise ECorpusConfig.CreateFmt('Corpus folder does not exist: %s', [CorpusPath]);

  CorpusSettings := LoadCorpusSettings(CorpusPath);
  VoyageKey      := LoadVoyageAPIKey(CorpusSettings.SecretsPath);
  ClaudeKey      := LoadClaudeAPIKey(CorpusSettings.SecretsPath);
  Template       := LoadPromptTemplate(CorpusPath);
  DBPath         := TPath.Combine(CorpusPath, 'embeddings.db');

  if not TFile.Exists(DBPath) then
    raise ECorpusConfig.CreateFmt(
      'Catalog drawer not found: %s.  Run Ingest.exe first.', [DBPath]);

  Voyage := TVoyageClient.Create(VoyageKey, CorpusSettings.EmbeddingModel);
  Claude := TClaudeClient.Create(ClaudeKey, CorpusSettings.GenerationModel,
                                 CorpusSettings.MaxTokens);
  DB     := TCorpusDB.Create(DBPath, CorpusSettings.EmbeddingDim);
  try
    if OneShotQuestion <> '' then
    begin
      WriteLn('Your question: ', OneShotQuestion);
      AnswerOne(OneShotQuestion, Template, Voyage, DB, Claude,
                CorpusSettings.TopK);
      Exit;
    end;

    { Interactive REPL. }
    WriteLn('Get to Know Your Own Data — query pipeline.');
    WriteLn('Type a question and press Enter.  Empty line to quit.');
    WriteLn;

    repeat
      Write('> ');
      ReadLn(Question);
      Question := Question.Trim;
      if Question = '' then Break;
      try
        AnswerOne(Question, Template, Voyage, DB, Claude,
                  CorpusSettings.TopK);
      except
        on E: Exception do
          WriteLn('  ERROR (', E.ClassName, '): ', E.Message);
      end;
    until False;
  finally
    DB.Free;
    Claude.Free;
    Voyage.Free;
  end;
end;

begin
  try
    if ParamCount < 1 then
    begin
      WriteLn('Usage: Query.exe <corpus-path> ["<question>"]');
      WriteLn;
      WriteLn('  Interactive:  Query.exe corpora\gtkyod');
      WriteLn('  One-shot:     Query.exe corpora\gtkyod "What did Snow White eat?"');
      ExitCode := 64;
      Exit;
    end;

    if ParamCount >= 2 then
      RunQueryLoop(ParamStr(1), ParamStr(2))
    else
      RunQueryLoop(ParamStr(1), '');
  except
    on E: Exception do
    begin
      WriteLn(ErrOutput, E.ClassName, ': ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
