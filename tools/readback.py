"""Independent CSV readback. No MoonBit or browser parser imports."""
import csv
import io
import json
from pathlib import Path
import sys
import subprocess
import tempfile
import unicodedata


def risky(text):
    # Independent Unicode-category oracle for these fixtures.
    for ch in text:
        if not ch.isspace() and unicodedata.category(ch) not in {"Cf", "Cc"}:
            return ch in "=+-@＝＋－＠"
    return False


folder = Path(sys.argv[1])
fixtures = json.loads(Path(__file__).with_name("cases.json").read_text(encoding="utf8"))
fixture = Path(__file__).resolve().parents[1]/"examples/roster/conflicts.csv"
fixtures.append(["ids",fixture.read_bytes().decode("utf8"),[2,4,1]])
bulk = "\n".join(f"同名,a@example.invalid,{i%9000:06d}" for i in range(10000))
fixtures.append(["batch", "姓名,邮箱,编号\n" + bulk, [9000, 0, 1000]])
seen = 0
for name, text, expected, *_ in fixtures:
    original = csv.reader(io.StringIO(text.removeprefix("\ufeff"), newline=""), strict=True)
    header = next(original)
    source = {}
    while True:
        line = original.line_num + 1
        fields = next(original, None)
        if fields is None:
            break
        source[line] = fields or [""]
    for policy in ("first", "last"):
        if len(sys.argv) > 2:
            with tempfile.TemporaryDirectory() as tmp:
                dest = Path(tmp) / "out"
                command = [sys.argv[2], "clean", "-", dest, "--keep", policy]
                if name == "ids":
                    command.append("--check-ids")
                subprocess.run(command, input=text.encode(), check=True, timeout=20,
                               stdout=subprocess.DEVNULL)
                for key, filename in [("ledger", "ledger.csv"), ("dl", "pass.csv")]:
                    browser = folder / f"{name}-{policy}-{key}.csv"
                    assert browser.read_bytes() == (dest / filename).read_bytes(), browser
        def load(key):
            raw = (folder / f"{name}-{policy}-{key}.csv").read_bytes()
            assert raw.startswith(b"\xef\xbb\xbf")
            return list(csv.reader(io.StringIO(raw.decode("utf-8-sig"), newline=""), strict=True))
        passed = load("dl")
        ledger = load("ledger")
        assert ledger[0] == ["qj_line", "qj_status", "qj_issues", "qj_retained_line", "qj_fields"] + header
        assert passed[0] == ["qj_line"] + header
        if name == "ids":
            assert [r[2] for r in ledger[1:]] == ["id_conflict"]*3+["","missing:id","",""]
        assert [int(r[0]) for r in ledger[1:]] == list(source)
        assert len(source) == sum(expected)
        assert [sum(r[1] == s for r in ledger[1:]) for s in ("pass", "review", "duplicate")] == expected
        assert passed[1:] == [[r[0], *r[5:]] for r in ledger[1:] if r[1] == "pass"]
        winners = {int(r[0]) for r in passed[1:]}
        for r in ledger[1:]:
            line, state, why, target, width = r[:5]
            line = int(line)
            fields = source[line]
            assert len(fields) == int(width)
            safe = ["[text] " + f if risky(f) else f for f in fields]
            assert r[5:] == safe + [""] * (len(header) - len(fields)), (name, line)
            if state == "review":
                assert why and not target
            else:
                assert not why and int(target) in winners
                assert source[int(target)] == fields
                if state == "duplicate":
                    assert (int(target) < line if policy == "first" else int(target) > line)
                else:
                    assert int(target) == line
            seen += 1
print(f"PASS Python csv.reader verified {len(fixtures)*4} real downloads, {seen} ledger decisions including both policies, physical lines, exact fields, text guards, IDs, partitions and retained sources.")
if len(sys.argv) > 2:
    print(f"PASS {len(fixtures)*4} browser downloads match native CLI byte for byte")
