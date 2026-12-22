#!/usr/bin/env bash
# Native tests, then a wasm type check of the web layer.
set -euo pipefail
cd "$(dirname "$0")/.."
odin test game -define:ODIN_TEST_THREADS=1 -o:speed
if [[ -f src/web/main.odin ]]; then odin check src/web -collection:versus=. -target:js_wasm32 -vet-shadowing -vet-unused; fi
