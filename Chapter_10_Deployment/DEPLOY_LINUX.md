# Books Q&A — Linux Deployment Runbook

**Target:** public Books Q&A on GetToKnowClaude.com, **`books` corpus only**, served from a Linux box.
**Date:** June 5, 2026

This is the deploy path for the work in HANDOFF_3. Source code changes (below, "Step 0") are **already applied** in this repo. The remaining steps need a Windows box with RAD Studio Enterprise/Architect + a Linux server.

---

## Step 0 — Source changes (DONE — verify before compiling)

These are committed in the repo already. Confirm they're in any branch you compile:

1. **`delphi/ingest/SQLiteFFI.pas`** — `SQLITE_DLL` is now OS-conditional:
   - Windows → `sqlite3.dll`
   - Linux → `libsqlite3.so.0`
   (`vec0` extension load is unchanged — SQLite resolves `vec0` → `vec0.so` at runtime.)
2. **Model defaults bumped** `claude-sonnet-4-5` → `claude-sonnet-4-6` in:
   - `delphi/ingest/Settings.pas` (generation_model fallback)
   - `delphi/query/ClaudeClient.pas` (constructor default)
   - `delphi/server/StreamingClaudeClient.pas` (constructor default)
   The server reads the model **per-corpus from settings.ini** at startup, so the live model is whatever each `settings.ini` says — `books` is already on `claude-sonnet-4-6`. The defaults are just fallbacks.
3. **Chunker `DocIndex` fix is present** — `ChunkDocument(... DocIndex ...)` and `Ingest.dpr` does `Inc(DocIndex)` per file. This MUST be in the Linux/Windows rebuild (without it, same-format files overwrite each other and you lose chunks). Verified present.

---

## Step 1 — Compile for Linux64 (on the Windows dev box)

Requires **RAD Studio Enterprise or Architect** + the **Linux64 SDK** + **PAServer** running on the Linux box.

1. Install PAServer on the Linux box (Embarcadero ships the installer; run `paserver` and set a password).
2. In RAD Studio: **Tools → Options → Connection Profiles** → add a profile pointing at the Linux box + PAServer port/password. Run the profile's SDK sync so the IDE pulls the box's `.so` files.
3. Open `delphi/ProjectGroup1.groupproj`. Set the **Server** project's target platform to **Linux64**, Release config.
4. Build. (Build **Ingest** for Win32/Win64 only — see Step 3. Ingestion stays on Windows to keep PDFium off Linux.)
5. PAServer drops the compiled `Server` ELF binary into its scratch dir on the Linux box; note the path.

> If you don't have Enterprise/Architect: the only blocker is the Linux compiler. Options are to borrow/trial an Enterprise license, or refactor the server's HTTP layer to FPC/Lazarus (much larger effort — not recommended for this release).

---

## Step 2 — Native libraries on the Linux box

The server needs these present and loadable (`ldconfig` or `LD_LIBRARY_PATH`):

- **libcurl + openssl** — `THTTPClient` uses them for HTTPS to Voyage and Claude.
  `sudo apt install libcurl4 libssl3 ca-certificates`
- **libsqlite3.so.0** — must be **built with extension loading enabled**. The distro package usually is; if `load_extension` is blocked, build SQLite from source with `-DSQLITE_ALLOW_LOAD_EXTENSION`.
  `sudo apt install libsqlite3-0`
- **vec0.so** — Linux x86-64 build of `asg017/sqlite-vec`. **Use the version that matches the Windows ingest** (`vec0.dll`) so the on-disk vector format lines up. Place `vec0.so` next to the Server binary (or somewhere on the lib path).

---

## Step 3 — Embeddings: ingest on Windows, copy the DB

Keep ingestion on Windows (PDFium stays off Linux).

1. On Windows: `Ingest.exe` against `corpora/books` → produces `corpora/books/embeddings.db` (currently **115 chunks across 12 sources** — verify count after any re-ingest).
2. Copy **`corpora/books/embeddings.db`** to the Linux box, into that corpus's folder (see Step 4 layout).
3. Re-copy whenever the corpus changes. The vector DB is portable as long as `vec0` versions match (Step 2).

---

## Step 4 — Corpora layout: serve ONLY `books`

The server scans the corpora-root for subfolders containing `config/settings.ini` and loads each as a dropdown entry. To avoid empty `gtkc`/`gtkyod`/`sha` cluttering the dropdown, the Linux corpora-root must contain **only `books`**:

```
/opt/booksqa/corpora/
└── books/
    ├── config/settings.ini
    ├── source_real/          (the 12 source files — optional on server, used for re-ingest only)
    └── embeddings.db         (copied from Windows, Step 3)
/opt/booksqa/web/
└── index.html
```

**⚠️ Edit `books/config/settings.ini` for Linux** — the current value is Windows-style:

```ini
[secrets]
secrets_path = ~\secrets.ini      ; <-- WRONG on Linux, backslash won't expand
```
Change to a forward slash or absolute path:
```ini
secrets_path = /opt/booksqa/secrets.ini
```

**Secrets file** `/opt/booksqa/secrets.ini` needs both keys:
```ini
[keys]
voyage_api_key = ...
claude_api_key = ...      ; use a CURRENT key — a stale one gives 401
```
The server reads keys + corpora **once at startup** → restart after any change.

---

## Step 5 — Run as a systemd daemon

`TService` is Windows-only; on Linux run the plain server binary under systemd.

`/etc/systemd/system/booksqa.service`:
```ini
[Unit]
Description=Books Q&A (GetToKnowClaude.com)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=booksqa
WorkingDirectory=/opt/booksqa/server
ExecStart=/opt/booksqa/server/Server 8080 /opt/booksqa/corpora /opt/booksqa/web
Restart=on-failure
Environment=LD_LIBRARY_PATH=/opt/booksqa/server

[Install]
WantedBy=multi-user.target
```
```
sudo systemctl daemon-reload
sudo systemctl enable --now booksqa
sudo systemctl status booksqa
journalctl -u booksqa -f      # watch startup: "Loading corpora ..." should list only books
```
Server listens on `127.0.0.1:8080` (loopback) — nginx terminates TLS in front.

---

## Step 6 — nginx: TLS + reverse proxy + CORS

This is the Ch 8.9/8.11 setup, nginx flavor. nginx terminates HTTPS and proxies to the loopback server.

`/etc/nginx/sites-available/booksqa`:
```nginx
server {
    listen 443 ssl;
    server_name gettoknowclaude.com www.gettoknowclaude.com;

    ssl_certificate     /etc/letsencrypt/live/gettoknowclaude.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/gettoknowclaude.com/privkey.pem;

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $remote_addr;

        # Streaming: don't buffer the SSE/token stream
        proxy_buffering off;
        proxy_read_timeout 300s;

        # CORS — if the Q&A widget is embedded from the WordPress origin
        add_header Access-Control-Allow-Origin  https://gettoknowclaude.com always;
        add_header Access-Control-Allow-Headers "Content-Type" always;
    }
}
server {
    listen 80;
    server_name gettoknowclaude.com www.gettoknowclaude.com;
    return 301 https://$host$request_uri;
}
```
```
sudo certbot --nginx -d gettoknowclaude.com -d www.gettoknowclaude.com
sudo nginx -t && sudo systemctl reload nginx
```
`proxy_buffering off` matters — the answer is streamed; buffering would make it arrive all at once at the end.

---

## Step 7 — Hosting (Hetzner, single box)

Move off AWS (egress charges). **Hetzner** is ~60% cheaper with bundled bandwidth.

- One bigger box (e.g. **CPX32**) can host WordPress + the Books Q&A server + SHA behind nginx **name-based vhosts** — one static IP serves all domains.
- Grab a **Floating IP** so a future migration is painless (re-point the IP, no DNS wait).
- Single box = single point of failure → **enable Hetzner backups**.

---

## Smoke test (after deploy)

1. `curl https://gettoknowclaude.com/api/corpora` → JSON listing **only `books`**.
2. Open the page in **incognito** (browser caches the Q&A page — hard-refresh Ctrl+Shift+R otherwise).
3. Ask "Who is Claude" → expect a streamed, cited answer pulling from multiple sources (the local proof). If you get a 401, the `claude_api_key` is stale → fix `secrets.ini` + `systemctl restart booksqa`.

---

## Carry-forward cautions
- Server reads keys + corpora **at startup** — restart after editing `secrets.ini` or corpora.
- Browser caches the Q&A page — hard-refresh or incognito after changes.
- The chunker `DocIndex` fix must be in **every** rebuild (Windows ingest and Linux server).
- Keep `vec0.so` (Linux) and `vec0.dll` (Windows ingest) on the **same sqlite-vec version**.
