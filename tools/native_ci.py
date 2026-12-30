"""Native CI lane, runnable on a workstation with the pinned SDK."""
from pathlib import Path
import subprocess
import sys


def run(*cmd):
    print("+", *cmd, flush=True)
    subprocess.run(cmd, cwd=Path(__file__).resolve().parents[1], check=True)


run("moon", "version", "--all")
run("moonc", "-v")
run("moon", "fmt", "--check")
for task in ("check", "build", "test"):
    run("moon", task, "--target", "native", "--deny-warn", "--frozen")
run("moon", "test", "--release", "--target", "native", "--deny-warn", "--frozen")
run("moon", "build", "cmd/main", "--release", "--target", "native", "--deny-warn", "--frozen")
run("moon", "run", "examples/roster", "--target", "native", "--frozen")
for test in ("test_cli.py", "test_snapshot.py", "test_binding.py"):
    run(sys.executable, "-X", "utf8", "tools/" + test)
