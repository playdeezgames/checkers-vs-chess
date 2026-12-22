#!/usr/bin/env bash
# Build the wasm game into build/web. Pass --size for the shipping build.
# Every file URL carries ?v=<build id> (the __BUILD__ placeholder), so a CDN never pairs a new page with an
# old wasm. The piece outlines go into the page from assets/pieces.
set -euo pipefail
cd "$(dirname "$0")/.."
opt=speed
[[ "${1:-}" == "--size" ]] && opt=size
rm -rf build/web
mkdir -p build/web
odin build src/web -collection:versus=. -target:js_wasm32 -out:build/web/game.wasm -o:$opt -vet-shadowing -vet-unused
cp "$(odin root)/core/sys/wasm/js/odin.js" web/lootlocker.js assets/sounds/*.wav build/web/
python3 - <<'PY'
import hashlib, json, pathlib, re
paths = {}
for f in pathlib.Path("assets/pieces").glob("chess-*.svg"):
    paths[f.stem[6:]] = re.search(r'<path fill="#fff" d="([^"]+)"', f.read_text())[1]
assert len(paths) == 6
page = pathlib.Path("web/index.html").read_text()
assert "/*PATHS*/{}" in page
page = page.replace("/*PATHS*/{}", json.dumps(paths, sort_keys=True))
build = hashlib.sha1(pathlib.Path("build/web/game.wasm").read_bytes() + page.encode()).hexdigest()[:10]
pathlib.Path("build/web/index.html").write_text(page.replace("__BUILD__", build))
print("built build/web", build)
PY
