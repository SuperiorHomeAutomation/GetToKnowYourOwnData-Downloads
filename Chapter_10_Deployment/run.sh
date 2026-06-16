#!/usr/bin/env bash
# Launch the Books Q&A server. Run from anywhere; it cd's to its own folder.
cd "$(dirname "$0")"
# Let SQLite find vec0.so and let the binary find libs in this folder.
export LD_LIBRARY_PATH="$(pwd):${LD_LIBRARY_PATH}"
exec ./Server 8080 ./corpora ./web
