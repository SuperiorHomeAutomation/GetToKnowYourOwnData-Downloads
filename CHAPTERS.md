# Find the Code by Chapter

The worked example is one Delphi system, built across Chapters 5–8 of
*Get to Know Your Own Data with RAG*. The files live together so the project
still compiles; this page tells you which file belongs to which chapter.

> Folder: **`Chapter_05-08_Delphi_RAG_System/`** unless noted otherwise.

## Chapter 5 — Choosing the Rest of the Tools
The foundations every later chapter builds on.
- `ingest/Settings.pas` — reads `settings.ini` (providers, models, chunk size)
- `ingest/Types.pas` — the shared data types
- `ingest/SQLiteFFI.pas` — the SQLite + `sqlite-vec` binding (the catalog drawer)
- `ingest/VoyageClient.pas` — the embedding client (the cataloger)
- `query/ClaudeClient.pas` — the Claude client (the reader at the desk)

## Chapter 6 — Building the Ingestion Pipeline
Turning documents into a searchable catalog drawer.
- `ingest/Loader.pas` — the dispatcher (the loading dock)
- `ingest/PDFExtract.pas`, `DOCXExtract.pas`, `HTMLExtract.pas`, `TextExtract.pas` — the four format loaders
- `ingest/Chunker.pas` — splits documents into chunks
- `ingest/ChunkStore.pas`, `CorpusDB.pas` — write chunks + embeddings to `embeddings.db`
- `ingest/Ingest.dpr` — **the ingestion program** (run this to build a corpus)

## Chapter 7 — Building the Query Pipeline
Turning a question into a cited answer.
- `query/PromptBuilder.pas` — assembles the prompt from retrieved chunks
- `query/ClaudeClient.pas` — sends the prompt, gets the answer
- `query/Query.dpr` — **the query program**

## Chapter 8 — The Front Door (Wiring It to a Website)
- `server/Server.dpr` — **the Indy HTTP server**
- `server/CorpusRegistry.pas` — routes a request to the right corpus
- `server/StreamingClaudeClient.pas` — streams the answer back (SSE)
- `Chapter_08_Web_Frontend/index.html` — the visitor page

## Chapter 9 — Growing the Corpus Over Time
Re-run `ingest/Ingest.dpr` as your corpus grows; keep a regression-question set.
No new units — same pipeline, run again.

## Chapter 10 — Production Concerns
- `Chapter_10_Deployment/DEPLOY_LINUX.md` — deploying on Linux
- `Chapter_10_Deployment/run.sh` — launch script

## Chapter 11 — A Second Corpus (the 2025 NFL Season)
Same engine, a new corpus. See it live: https://nflstats.gettoknowyourowndata.com
> Folder: **`Chapter_11_NFL_Corpus/`**
- `component/uNFLDataClient.pas` — the **`TNFLDataClient`** component (pulls the
  nflverse play-by-play CSV into a `TFDMemTable`)
- `config/` — the NFL corpus `settings.ini` + `prompts.txt`
- The ingest/query/server code is unchanged from Chapters 5–8.

## Chapter 12 — The Same System, in Python
The Python/FastAPI port. *(Not yet in this repo — coming soon.)*

## Chapter 13 — Where to Take It Next (Going Fully Private)
Set `embedding_provider = ollama` and the generation provider to `ollama` in
`settings.ini`, install Ollama, and the whole pipeline runs locally —
nothing leaves your machine. See `config-examples/settings.ini.example`.
