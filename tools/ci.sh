#!/usr/bin/env bash
# No login, publish, registry update, remote calls or credentials are needed.
set -euo pipefail
cd "$(dirname "$0")/.."
export MOON_NO_UPDATE_CHECK=1 PYTHONDONTWRITEBYTECODE=1
moon version --all
moonc -v
[[ $(moon version) == 'moon 0.1.20261218 '* ]]
[[ $(moonc -v) == 'v1.0.0-rc3+59b6157b9 '* ]]
moon fmt --check
# Explicit list: the module's preferred target is now native.
for target in wasm wasm-gc js native; do
  echo "== $target =="
  moon check --target "$target" --deny-warn
  moon build --target "$target" --deny-warn
  moon test --target "$target" --deny-warn
done
echo "== native release =="
moon test --target native --release --deny-warn
moon run cmd/main
moon build cmd/main --target native --release --deny-warn
python3 tools/test_cli.py
python3 tools/test_snapshot.py
python3 tools/test_binding.py
mkdir -p _build
moon run examples/roster > _build/roster.actual.txt
cat _build/roster.actual.txt
diff -u examples/roster/expected.txt _build/roster.actual.txt
echo 'PASS example matched expected output'
python3 tests.py
python3 tools/test_adapter.py
python3 tools/build_web.py --check
moon package --frozen --list
python3 tools/check_archive.py
