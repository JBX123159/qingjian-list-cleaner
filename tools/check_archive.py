"""Inspect a fresh local Mooncakes package. No registry access."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess
import zipfile
import sys

root = Path(__file__).resolve().parents[1]
expected = set("""
LICENSE README.md moon.mod sample.csv examples/review/moon.pkg examples/review/main.mbt
src/binding.mbt src/binding_test.mbt src/binding_wbtest.mbt
src/snapshot.mbt src/snapshot_test.mbt examples/roster/before.csv examples/roster/after.csv
src/moon.pkg src/audit.mbt src/boundary_test.mbt src/clean.mbt src/csv.mbt
src/export.mbt src/main.mbt src/replay.mbt src/replay_test.mbt src/roster.mbt src/roster_test.mbt
cmd/main/main.mbt cmd/main/moon.pkg cmd/main/native.mbt
examples/roster/conflicts.csv examples/roster/main.mbt examples/roster/moon.pkg examples/roster/expected.txt
""".split())
archives = list((root / "_build/publish").glob("*.zip"))
if len(archives) != 1:
    sys.exit("Expected exactly one archive. Use a clean checkout.")
with TemporaryDirectory() as directory, zipfile.ZipFile(archives[0]) as archive:
    files = archive.namelist()
    if len(files) != len(expected) or set(files) != expected:
        sys.exit(f"Unexpected archive contents: {set(files) ^ expected} or duplicate paths")
    for name in sorted(expected):
        src = root / name
        if src.is_symlink() or archive.read(name) != src.read_bytes():
            sys.exit(f"Unexpected archive payload: {name}")
        path = Path(directory) / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(src.read_bytes())
    print(f"PASS {len(files)} approved files, no extras, payload bytes identical", flush=True)
    for task in ("check", "build", "test"):
        subprocess.run(["moon", task, "--frozen", "--deny-warn"], cwd=directory, check=True)
    out = subprocess.check_output(["moon", "run", "examples/roster"], cwd=directory)
    if out != (Path(directory) / "examples/roster/expected.txt").read_bytes():
        sys.exit("Example differs inside archive")
    # Exercise the packaged CLI as a user would, from the isolated archive.
    for action in ("clean", "verify"):
        summary = subprocess.check_output(
            ["moon", "run", "cmd/main", "--target", "native", "--frozen", "--",
             action, "sample.csv", "result", "--keep", "last"], cwd=directory)
        expected_summary = f"{action} keep=last input=3 pass=1 review=1 duplicate=1"
        if summary.decode().strip() != expected_summary:
            sys.exit("Wrong native CLI output from archive")
    print("PASS packaged CLI clean + verify on sample.csv")
    # Use the public import in a second local module, without installing from a registry.
    with TemporaryDirectory() as workspace:
        base = Path(workspace)
        consumer = base / "consumer"
        consumer.mkdir()
        library = base / "library"
        for name in expected:
            path = library / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(archive.read(name))
        (base / "moon.work").write_text('members = ["library", "consumer"]\n', encoding="utf8")
        (consumer / "moon.mod").write_text(
            'name = "local/replay"\nversion = "0.1.0"\n'
            'import { "JBX123159/qingjian-list-cleaner@0.1.0" }\n', encoding="utf8")
        for filename in ("moon.pkg", "main.mbt"):
            (consumer / filename).write_bytes(archive.read("examples/review/" + filename))
        for target in ("native", "js", "wasm", "wasm-gc"):
            run = subprocess.check_output(
                ["moon", "run", ".", "--target", target, "--frozen"], cwd=consumer)
            if run.strip() != b"unchanged=1 shift-only=1 manual=4":
                sys.exit(f"Cannot reproduce downstream result for {target}")
            print("PASS downstream", target, run.decode().strip())
print("PASS archive-only build, tests and example")
