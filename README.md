# Get to Know Your Own Data with RAG — Code & Examples

**The complete, working source code and example corpora from the book
[_Get to Know Your Own Data with RAG_](https://www.gettoknowyourowndata.com) by Parmod K. Gandhi.**

This repository is the system the book builds: a private AI search engine over your own documents. It ingests your files, retrieves the passages that matter, and answers your questions in plain English — **with citations to the exact source it used**, and an honest "I don't know" when the answer isn't there. That's Retrieval-Augmented Generation (RAG), and this is a complete, runnable version of it.

If you've read the book, this is the code from every chapter, ready to run. If you haven't, the book is what explains *why* each piece is shaped the way it is.

---

## 📘 Get the book

> **Get to Know Your Own Data with RAG**
> *Build an AI Search System with Your Own Data*
> by Parmod K. Gandhi — from the author of *Get to Know Claude*.

The book walks you, step by step, from the first idea to a working system you deploy yourself — the ingestion pipeline, the vector store, the query pipeline, and the website front door. No prior AI experience required; Claude writes the code with you. And when your documents are private, the whole thing can run locally, so nothing ever leaves your machine.

**➡️ Available on Amazon Kindle:** [amazon.com/dp/B0H5MNGFLS](https://www.amazon.com/dp/B0H5MNGFLS)
**More:** [GetToKnowYourOwnData.com](https://www.gettoknowyourowndata.com)

---

## New to Delphi?

If you've never written Delphi, you're in for a treat. RAD Studio is focused and direct — you spend your time on your problem, not fighting the tools. The compiler is fast, the visual designer is immediate, and the debugger is a genuine joy: drop a breakpoint, hover a variable to see its value, step through your code, and watch everything just work. Object Pascal reads almost like plain English, which is part of why this book could be written for non-programmers at all.

And you can start for **free**:

- **Delphi Community Edition** — the full IDE, free for individuals and small teams: https://www.embarcadero.com/products/delphi/starter/free-download
- **Essential Pascal** by Marco Cantù — a free, friendly introduction to the language: https://www.marcocantu.com/epascal/
- **Object Pascal Handbook** by Marco Cantù — the modern, complete language reference, free from Embarcadero: https://www.embarcadero.com/products/delphi/object-pascal-handbook

### A word on components

One of Delphi's quiet strengths is its component ecosystem, and **TMS Software** — Bruno Fierens and his team — is among the very best of it. This book uses **TMS AI Studio**, the cleanest way to connect Delphi to the modern AI providers, but that's just one piece of a deep catalog of polished UI, data, and cloud components worth knowing about: https://www.tmssoftware.com

---

## 🔎 See it running first

Four corpora, four subdomains, one engine — all free, no signup, answers come with citations:

| Demo | Ask it about | Link |
| --- | --- | --- |
| The Books Q&A | Either book | https://ask.gettoknowyourowndata.com |
| 2025 NFL Season | Every drive of every game | https://nflstats.gettoknowyourowndata.com |
| 2022 + 2026 World Cup | Group stage to final, match by match | https://worldcup.gettoknowyourowndata.com |
| ARK Invest / Cathie Wood | A research corpus | https://askcathy.gettoknowyourowndata.com |

Try to break them — ask something hard, and see where retrieval holds up.

---

## 📦 What's in this repository

The code is organized to follow the book's chapters. The worked example is built in **Delphi** with **TMS AI Studio**, and a full chapter rebuilds the same system in **Python** — because the architecture is the lesson, and it carries to any language.

```
Chapter_05-08_Delphi_RAG_System/   The Delphi RAG system (ingest, query, server)
Chapter_08_Web_Frontend/            The visitor web page
Chapter_10_Deployment/              Linux deployment notes + run script
Chapter_11_NFL_Corpus/              The 2025 NFL corpus: TNFLDataClient component + config
Sample-Corpus/                      A ready-to-fill corpus folder (config + prompts; add your own documents)
config-examples/                    settings.ini / secrets.ini / prompts.txt templates
```

**Looking for a specific chapter's code? See [CHAPTERS.md](CHAPTERS.md).**

---

## 🚀 Quick start

**1. Clone:**
```bash
git clone https://github.com/SuperiorHomeAutomation/GetToKnowYourOwnData-Downloads.git
```

**2. Open the Delphi project:**
Open the projects in `Chapter_05-08_Delphi_RAG_System/` in RAD Studio with TMS AI Studio installed. *(A Python/FastAPI port — Chapter 12 — is coming to this repo soon.)*

**3. Add your keys** (or skip them and go fully local — see below): copy `config-examples/secrets.ini.example` to `secrets.ini` and fill in:
- A **Voyage** key for embeddings, and an **Anthropic (Claude)** key for answers.

**4. Add a few documents** to a corpus's `source_real/` folder, **run the ingestion pipeline**, then ask it a question. The book explains every step.

---

## 🔐 Your data stays yours

The default setup uses cloud services (Voyage for embeddings, Claude for answers). For sensitive documents — legal files, medical records, financial papers — you don't want that, because the text of each chunk is sent over the network.

This system is built so you can close that door. Set `embedding_provider = ollama` and the generation provider to `ollama` in `settings.ini`, install [Ollama](https://ollama.com), and the entire pipeline runs **locally on your own machine**. No document and no question ever leaves the room. The book's final chapters walk through this in full.

---

## 🛠 Requirements

- **Delphi path:** RAD Studio + TMS AI Studio. Uses Indy, FireDAC, SQLite with the `sqlite-vec` extension.
- **Python path** *(coming soon)*: Python 3.10+, FastAPI, the `voyageai` and `anthropic` SDKs, `sqlite3`, `pypdfium2`, `python-docx`, `beautifulsoup4`.
- **Either way:** a Voyage API key and an Anthropic API key — *or* [Ollama](https://ollama.com) for a fully local, no-key setup.

---

## 🤝 Feedback

Found a bug, or have a suggestion? Open an issue — feedback is genuinely welcome. If you build something with this, I'd love to hear about it.

---

## 📄 License

Released under the MIT License — free to use, adapt, and learn from. See [`LICENSE`](LICENSE).

---

## About

Books and systems by **Parmod K. Gandhi** — Adjunct System Scientist at Carnegie Mellon University, with fifty years of hardware and software experience. Published by **Superior Home Automation Corp. (SHA Publishing)**, Port Colborne, Ontario.

Companion to *[Get to Know Claude](https://www.gettoknowclaude.com)* — where the first book teaches you to think with AI, this one teaches you to build with it.

*Claude is a trademark of Anthropic, PBC. This project is not affiliated with or endorsed by Anthropic.*
