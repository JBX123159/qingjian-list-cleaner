"""Independent byte-level acceptance test. Run after the native release build."""
import codecs
import hashlib
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess
import sys

exe = Path(__file__).resolve().parents[1] / "_build/native/release/build/cmd/main/main.exe"
if not __debug__:
    sys.exit("Run with assertions enabled")


def run(*args, code=0, **kwargs):
    p = subprocess.run([exe, *args], capture_output=True, timeout=30, **kwargs)
    assert p.returncode == code, (args[0], p.returncode, p.stderr)
    assert b'@e.invalid' not in p.stdout + p.stderr
    if code:
        assert not p.stdout and b"qingjian:" in p.stderr


def expected(files):
    lines = ['qingjian-binding-v1 sha256',
             'policy snapshot-v1 exact-id ambiguous-repeats before-first csv-utf8-bom']
    for role, path in zip(['before', 'after', 'changes.csv', 'origins.csv'], files):
        data = path.read_bytes()
        lines.append(f'{role} {len(data)} {hashlib.sha256(data).hexdigest()}')
    return ('\n'.join(lines) + '\n').encode('ascii')


with TemporaryDirectory() as temp:
    root = Path(temp)
    a, b = [root / sub / '同名.csv' for sub in ('old', 'new')]
    for f in (a, b):
        f.parent.mkdir()
    prefix = 'id,name,email,note\r\n001,甲,a@e.invalid,'
    old = codecs.BOM_UTF8 + (prefix + 'old').encode()
    new = (prefix + '😀é').encode()
    a.write_bytes(old)
    b.write_bytes(new)
    d = root / 'reports'
    proof = d / 'binding.txt'
    trusted = root / 'trusted.txt'
    reports = [d / 'changes.csv', d / 'origins.csv']
    run('bind-diff', a, b, d)
    assert sorted(p.name for p in d.iterdir()) == ['binding.txt', 'changes.csv', 'origins.csv']
    original = proof.read_bytes()
    assert original == expected([a, b, *reports])
    assert all(p.read_bytes().startswith(codecs.BOM_UTF8) for p in reports)
    assert a.read_bytes() == old and b.read_bytes() == new
    trusted.write_bytes(original)
    proof.unlink()  # verify must use the separately supplied receipt
    check = ('verify-bound', a, b, d, trusted)
    run(*check)
    run(*check[:-1], code=2)
    run('verify-bound', b, a, d, trusted, code=6)
    run('bind-diff', a, b, d, code=5)
    run('bind-diff', a, b, a, code=5)
    assert a.read_bytes() == old and not proof.exists()
    run(*check)
    for replacement in [(prefix + 'other').encode(), (prefix + '😀e\u0301').encode(),
                        codecs.BOM_UTF8 + new, new.replace(b'\r\n', b'\n'), new+b'\n']:
        b.write_bytes(replacement)
        run('verify-diff', a, b, d)
        run(*check, code=6)
    b.write_bytes(new)
    a.write_bytes(old[3:])
    run(*check, code=6)
    a.write_bytes(old)
    for p in reports:
        valid = p.read_bytes()
        for changed in (valid[3:], valid[:-1], valid + b'X'):
            p.write_bytes(changed)
            run(*check, code=6)
        p.unlink()
        run(*check, code=5)
        p.write_bytes(valid)
    for changed in (original[:-1], original.replace(b'v1', b'v2', 1),
                    original.replace(b'exact-id', b'other-id'), codecs.BOM_UTF8+original,
                    original.replace(b'\n', b'\r\n'), original*2):
        trusted.write_bytes(changed)
        run(*check, code=6)
    trusted.write_bytes(b'x'*1025)
    run(*check, code=5)
    trusted.write_bytes(original)
    for bad in [new+b'\xff', prefix.encode('utf-16'), b'x'*2097153]:
        b.write_bytes(bad)
        run('bind-diff', a, b, root / 'bad', code=3)
        assert not (root / 'bad').exists()
    b.write_bytes(b'invalid')
    run('bind-diff', a, b, root / 'bad', code=4)
    assert not (root / 'bad').exists()
    b.write_bytes(new)
    run(*check)
    if sys.platform.startswith('linux'):
        import resource
        import signal

        def small_file_limit():
            # Only the fresh CLI subprocess is limited. A short write must fail.
            signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
            resource.setrlimit(resource.RLIMIT_FSIZE, (32, 32))

        partial = root / 'partial'
        run('bind-diff', a, b, partial, code=5, preexec_fn=small_file_limit)
        assert partial.is_dir() and not (partial / 'binding.txt').exists()
        print('PASS Linux injected write limit: exit 5, no success receipt')
    print('PASS binding: hashlib, same-name paths, same reports, reversed sources, UTF-8, '
          'BOM, normalization, newlines, policy, missing and damaged files, no overwrite')
