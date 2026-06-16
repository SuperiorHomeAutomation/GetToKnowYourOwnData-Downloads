# Chapter 11 — A Second Corpus: The 2025 NFL Season

Same RAG engine as Chapters 5–8, pointed at a new corpus. This folder holds the
Chapter 11 additions.

**See it live:** https://nflstats.gettoknowyourowndata.com

## What's here

```
component/    The TNFLDataClient Delphi component (uNFLDataClient.pas) — see note below
demo/         A small VCL test app for the component (open NFLDataClientTest.dpr and Run)
config/       The NFL corpus configuration (settings.ini + prompts.txt)
```

## Trying the component (demo app)

`demo/NFLDataClientTest.dpr` is a one-form VCL harness: enter a season, click
**Play-by-play**, **Rosters**, **Schedules**, or **Weekly stats**, and it loads
the dataset through `TNFLDataClient` and shows the rows in a grid with the
record/column count and elapsed time. The first load of each dataset downloads
from nflverse and caches it; later loads come from the cache instantly. Open the
`.dpr` in RAD Studio and Run.

## The TNFLDataClient component

Chapter 11 introduces an open-source Delphi component, **`TNFLDataClient`**,
shipped as a single unit file, **`uNFLDataClient.pas`**. You cannot call nflverse
from Delphi directly (its packages are R and Python), but the data sits in CSV
files at stable URLs. The component reaches out to the nflverse release URL,
downloads the full-season play-by-play CSV (~40 MB), parses it into a
`TFDMemTable`, and caches it locally. From there, the drive-narrative pipeline
turns each game into the documents this corpus is built from.

Copy `uNFLDataClient.pas` into your project folder, or — if it has been accepted
into **GetIt** by the time you read this — install it through the IDE's package
manager.

> The component source goes in `component/`. See the placeholder note in that
> folder for exactly which file(s) to drop in.

## Building the corpus

The engine is unchanged from Chapters 5–8. Point the ingestion pipeline
(`Chapter_05-08_Delphi_RAG_System/ingest/Ingest.dpr`) at this corpus's
`source_real/` folder using the `config/` here, then run a query. Nothing about
the ingest, query, or server code changes — only the corpus does. That's the
chapter's point: the architecture carries to any dataset.

## Data source & licensing

Play-by-play data: **nflverse / nflfastR** (`play_by_play_<year>.csv`),
MIT-licensed, free, on GitHub. It updates after games during the season, so a
weekly pull (Tuesday after Monday Night Football) keeps a live corpus current.
