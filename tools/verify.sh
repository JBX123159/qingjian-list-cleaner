#!/usr/bin/env bash
# Offline after installing the specified SDK, Node, Playwright and Chrome.
set -euo pipefail
cd "$(dirname "$0")/.."
export MOON_NO_UPDATE_CHECK=1
python3 --version
node -v
node -p 'require("playwright/package.json").version'
moon version --all
moon fmt --check
for target in wasm wasm-gc js native; do
  echo "== $target =="
  moon check --target "$target" --deny-warn
  moon test src --target "$target" --deny-warn
done
moon run cmd/main
python3 tests.py
python3 tools/build_web.py --check
moon build cmd/main --target native --release --deny-warn
cli=_build/native/release/build/cmd/main/main.exe
node tools/browser.cjs index.html dist/from-root
python3 tools/readback.py dist/from-root "$cli"
node tools/browser.cjs dist/Qingjian.html dist/from-single
python3 tools/readback.py dist/from-single "$cli"
python3 - <<'PY'
from pathlib import Path
a,b = Path("dist/from-root"),Path("dist/from-single")
files = list(a.glob("*.csv"))
assert len(files)==52
for f in files:
    assert f.read_bytes()==(b/f.name).read_bytes(), f
print("PASS all 52 root and single-file download pairs identical")
PY
node tools/test_snapshot_browser.cjs
node tools/test_binding_browser.cjs
