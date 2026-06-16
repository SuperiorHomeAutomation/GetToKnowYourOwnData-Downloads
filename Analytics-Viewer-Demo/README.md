# Cache Analytics Viewer — runnable demo

A small Windows desktop app that reads the RAG system's query log and shows it
in a sortable grid: every question asked, whether it was served from cache (HIT)
or hit the engine (MISS), how long it took, and where it came from. Click any row
to see **the exact answer the system gave**, with its source citations.

It's built in Delphi with the **TMS FNC Grid** (TMS FNC UI Pack) over a SQLite
database via FireDAC.

## Try it in 30 seconds (no build)

1. Run `CacheAnalytics.exe`.
2. It opens `sample_cache.sqlite3` from this folder (or click **…** to pick it).
3. Click a row — the bottom pane shows the cached answer and its citations.

Things to notice in the sample data:
- The **Australia vs Türkiye** rows: one green **HIT** surrounded by **MISSes**
  that differ only by a trailing date or "Turkey" vs "Türkiye" — the same
  question, paying for a fresh generation each time. (That's the case for a
  semantic cache, discussed in the book.)
- Organic **Spanish** queries ("datos curiosos", "¿Quién es el actual campeón?")
  from real visitors — and click the champion one to see the system honestly
  answer "I can't tell from the context."
- A spread of countries (US, MX, NL, SG, CA) and a mix of HIT / MISS / ERROR.

> The sample is a curated, anonymized slice of real demo traffic — country/city
> only, never any personal data.

## What the TMS FNC Grid gives you

This whole app is one `TTMSFNCGrid` plus a few standard controls — and most of
what feels nice is the grid doing the work, not us. Things you can already do in
the running demo:

- **Click a column header to sort** by that column — click again to flip
  ascending/descending. Try it on **Latency (ms)** to find the slowest answers,
  or on **Cache** to group all the MISSes together.
- **Resize the panels** — drag the divider between the grid and the answer pane
  to give either one more room. Drag a **column border** to widen the Question
  column.
- **Click any row to see its answer** — the bottom pane loads the exact cached
  response for that question, with its source citations. That alone turns a log
  into something you can actually investigate.
- **Color-coded rows** by cache state (green = HIT, amber = MISS, red = ERROR),
  done in a few lines via the grid's cell-layout event.

And that's barely scratching it. `TTMSFNCGrid` also does, out of the box:
**grouping** (drag a column to group by it), **column filtering**, **Excel and
PDF export**, **HTML-formatted cells**, cell **merging/splitting**, clipboard
support, and column reorder/persistence — and the *same* component runs in VCL,
FMX **and** LCL across Windows, macOS, Linux, iOS, Android and Web from one
codebase. The grid you're looking at is a sliver of what's in the box.

## Build it yourself

The full source is right here — it's a normal VCL app:

- `CacheAnalytics.dpr` / `CacheAnalytics.dproj` — the project
- `uMain.pas` / `uMain.dfm` — the form (all controls built in code)

### 1. Get the tools (both have free versions)

- **RAD Studio / Delphi** — the free **Community Edition** is enough:
  https://www.embarcadero.com/products/delphi/starter/free-download
- **TMS FNC UI Pack** — provides the `TTMSFNCGrid` this app uses. Get the free
  **trial**: enter your email on the product page and TMS emails you a trial key.
  - Product page: https://www.tmssoftware.com/site/tmsfncuipack.asp
  - Trial via Embarcadero GetIt: https://getitnow.embarcadero.com/trial-tms-fnc-ui-pack/

  Run the TMS installer, point it at your Delphi, and let it install + register
  the packages. (FireDAC and its SQLite driver are already built into Delphi —
  no `sqlite3.dll` needed.)

### 2. Open and run

1. Double-click `CacheAnalytics.dproj` (or in the IDE: **File ▸ Open Project…**
   and pick it).
2. Make sure the target is **Windows 64-bit** in the project/platform selector.
3. Press **F9** (Run). On first build the IDE pulls in the TMS FNC units
   automatically.
4. When it opens, it loads `sample_cache.sqlite3` from this folder — or click
   **…** to choose another database.

If you hit `F2613 Unit 'VCL.TMSFNCGridCell' not found`, the FNC pack isn't
installed/registered yet — finish step 1. If you hit `F2051 … compiled with a
different version`, you have two FNC versions on the library path; keep only one.

### 3. Make it yours

Now change things: add a chart of hit-rate over time, put the visitor cities on
a map (TMS FNC Maps), add a column, filter by corpus. That's the whole point of
shipping the source — start from something that runs and make it your own.

## Point it at your own data

The app reads any database with the cache's schema (`query_log` + `answers`).
Make a safe, consistent copy of a live one with:

```
sqlite3 rag_cache.sqlite3 "VACUUM INTO 'snapshot.sqlite3';"
```

then open `snapshot.sqlite3` in the viewer.

## Note on the .exe

`CacheAnalytics.exe` is an unsigned Windows binary, so SmartScreen may warn on
first run ("More info" → "Run anyway"). If you'd rather not trust a prebuilt
binary — good instinct — just build it yourself from the source above.
