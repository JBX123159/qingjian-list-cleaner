"""Smoke and failure tests of the compiled, unmodified native executable."""
import codecs
import csv
import io
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

root = Path(__file__).resolve().parents[1]
exe = root / "_build/native/release/build/cmd/main/main.exe"
if not __debug__ or not exe.is_file():
    sys.exit("Run moon build cmd/main --target native --release and use non-optimized Python")


def run(*args, data=b"", code=0):
    p = subprocess.run([exe, *args], input=data, capture_output=True, timeout=20)
    assert p.returncode == code, (args, p.returncode, p.stdout, p.stderr)
    if code:
        assert not p.stdout and b"qingjian:" in p.stderr, p
    assert b"synthetic.invalid" not in p.stdout + p.stderr
    return (p.stderr if code else p.stdout).decode("utf-8")


def read(path):
    b = path.read_bytes()
    assert b.startswith(codecs.BOM_UTF8)
    return list(csv.reader(io.StringIO(b.decode("utf-8-sig"), newline=""), strict=True))


with TemporaryDirectory() as temp:
    d = Path(temp)
    src, dest = d / "名单 01.csv", d / "审计 01"
    record = '0001,"同,名",a@synthetic.invalid,"A\r\nB"\r\n'
    raw = ("编号,姓名,邮箱,备注\r\n" + record + record.replace("0001", "0002")
           + "0003,,bad,\t＠1\r\n" + record).encode("utf-8-sig")
    src.write_bytes(raw)
    assert "verify" in run("--help") and "input=4 kept=1" in run()
    assert "input=4 pass=2 review=1 duplicate=1" in run("clean", src, dest)
    assert [r[0:2] for r in read(dest / "pass.csv")[1:]] == [["2", "0001"], ["4", "0002"]]
    ledger = dest / "ledger.csv"
    rows = read(ledger)
    assert rows[3][:5] == ["6", "review", "missing:name,bad_email,formula", "", "4"]
    assert rows[3][-1] == "[text] \t＠1" and rows[4][:4] == ["7", "duplicate", "", "2"]
    original = {p: p.read_bytes() for p in dest.iterdir()}
    run("verify", src, dest)
    run("verify", "-", dest, data=raw)
    run("verify", src, dest, "--keep", "last", code=6)
    for target in (src, dest, d, d / "absent" / "subdir"):
        run("clean", src, target, code=5)
    if os.name == "posix":
        assert not (dest.stat().st_mode & 0o077)
        assert not any(p.stat().st_mode & 0o077 for p in dest.iterdir())
        link = d / "link"
        link.symlink_to(src)
        run("clean", link, d / "bad", code=3)
        run("clean", src, link, code=5)
    assert {p: p.read_bytes() for p in dest.iterdir()} == original
    assert src.read_bytes() == raw
    ledger.write_bytes(original[ledger].replace(b"duplicate", b"pass"))
    assert "ledger.csv at physical line 7" in run("verify", src, dest, code=6)
    ledger.unlink()
    run("verify", src, dest, code=5)
    other = d / "last"
    run("clean", "-", other, "--keep", "last", data=raw)
    run("verify", src, other, "--keep", "last")
    assert read(other / "ledger.csv")[1][3] == "7"
    bad = d / "bad"
    for extra in (["--keep", "all"], ["--keep"], ["--keep", "last", "extra"]):
        run("clean", src, bad, *extra, code=2)
    run("clean", d / "missing", bad, code=3)
    run("clean", d, bad, code=3)
    for wrong in (b"\xff", "姓名,电话\n".encode("gbk"), b"A" * 2097153):
        run("clean", "-", bad, data=wrong, code=3)
    for wrong in (b"", b"name,email\nA,\x00", b'name,email\n"X',
                  b"name,email\nx,y,z", b"name,email\n" + b"x,\n" * 10001):
        run("clean", "-", bad, data=wrong, code=4)
    ids = root / "examples/roster/conflicts.csv"
    assert "pass=2 review=4 duplicate=1" in run(
        "clean", ids, d/"strict", "--check-ids", "--keep", "last")
    run("verify", ids, d/"strict", "--keep", "last", "--check-ids")
    run("verify", ids, d/"strict", "--keep", "last", code=6)
    run("clean", src, bad, "--check-ids", "--check-ids", code=2)
    run("clean", src, bad, "--keep", "first", "--keep", "last", code=2)
    assert "id_header" in run("clean", "-", bad, "--check-ids", data=b"name,email", code=4)
    assert not bad.exists() and src.read_bytes() == raw
    print("PASS native CLI: demo, help, UTF-8 path, stdin, first/last, replay, "
          "privacy, guard, ID conflicts, source and output protection, exit 0/2/3/4/5/6")
