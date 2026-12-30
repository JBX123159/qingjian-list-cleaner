"""Independent CLI acceptance checks for the new snapshot API; synthetic IDs only."""
import csv
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

root=Path(__file__).resolve().parents[1]
exe=root/'_build/native/release/build/cmd/main/main.exe'
def run(*args):
    return subprocess.run([str(exe), *map(str,args)], cwd=root, text=True, encoding='utf8', capture_output=True)
def rows(path):
    with path.open(encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))
with TemporaryDirectory() as temp:
    out=Path(temp)/'result'
    before=root/'examples/roster/before.csv'; after=root/'examples/roster/after.csv'
    expected={'ID:0001':'unchanged','ID:0002':'changed','ID:0003':'removed','ID:0004':'ambiguous','ID:0005':'ambiguous','ID:0006':'added','':'ambiguous'}
    a=run('diff', before, after, out); assert a.returncode==0,a.stderr
    change=rows(out/'changes.csv'); origin=rows(out/'origins.csv')
    assert {r['qj_id']:r['qj_status'] for r in change} == expected
    assert len(change)==7 and len(origin)==12
    assert sorted(int(r['qj_line']) for r in origin if r['qj_side']=='before')==[2,4,5,6,7,8]
    assert sorted(int(r['qj_line']) for r in origin if r['qj_side']=='after')==[2,3,5,6,7,8]
    assert change[1]['qj_changed_columns']=='C4'
    for f in [out/'changes.csv',out/'origins.csv']:
        b=f.read_bytes(); assert b'@example.invalid' not in b and b'=1+2' not in b
    assert run('verify-diff',before,after,out).returncode==0
    saved=(out/'changes.csv').read_bytes(); assert run('diff',before,after,out).returncode==5
    assert (out/'changes.csv').read_bytes()==saved
    (out/'changes.csv').write_bytes(saved+b'bad\n')
    mismatch=run('verify-diff',before,after,out); assert mismatch.returncode==6, mismatch
    assert 'changes.csv' in mismatch.stdout+mismatch.stderr
print('PASS independent snapshot CLI: seven groups, 12 source rows, safe IDs, verify tamper, no overwrite')
