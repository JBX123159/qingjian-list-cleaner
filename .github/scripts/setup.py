"""Install a pinned, project-local MoonBit toolchain into a new directory.
Uses the archive layout from the official Unix and PowerShell installers.
No login, system installer, package manager or shell profile modifications.
"""
import hashlib
import os
from pathlib import Path
import platform
import subprocess
import sys
import tempfile
import zipfile

VERSION = "1.0.0-rc3+59b6157b9"
URL = "https://cli.moonbitlang.com/"
BIN = {
    ("Linux", "x86_64"): ("linux-x86_64.tar.gz", "578dae6dfa7abb5d2a3e7c5072457daeacfeb0ae025623a987a576d43cc10e74"),
    ("Darwin", "arm64"): ("darwin-aarch64.tar.gz", "a9cd546ac6b2580eb84a897d47e4796089521678b9ff52c2a1f753619238bcda"),
    ("Windows", "amd64"): ("windows-x86_64.zip", "185e2d51d0e8f64fbd08b78927f5f3ef10c88b7207adcb3771ecd3222edae1b2"),
}
CORE = {
    "zip": "c296c4cc51ad9f683c655687c7675af5aee628d781f499fe08b64330d9dc01ff",
    "tar.gz": "29b5deb23d0deee17dfac59f71a68e74df41d5c6fc3a94a8029a50404c88c5e8",
}


def archives(key):
    name, digest = BIN[key]
    fmt = "zip" if name.endswith(".zip") else "tar.gz"
    ver = VERSION.replace("+", "%2B")
    return [(f"binaries/{ver}/moonbit-{name}", digest),
            (f"cores/core-{ver}.{fmt}", CORE[fmt])]


def verify(file, expected):
    h = hashlib.sha256()
    with file.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    if h.hexdigest() != expected:
        sys.exit("SHA256 mismatch: " + file.name)
    print("SHA256 OK", expected, file.name, flush=True)


def install(dest):
    key = platform.system(), platform.machine().lower()
    if key not in BIN or not dest.is_absolute() or dest.is_symlink():
        sys.exit(f"Unsupported system or unsafe destination: {key}")
    dest.mkdir(mode=0o700, exist_ok=False)
    with tempfile.TemporaryDirectory() as tmp:
        for (url, digest), directory in zip(archives(key), (dest, dest / "lib")):
            archive = Path(tmp) / Path(url).name
            subprocess.run(["curl", "-q", "-fsSL", "--proto", "=https",
                            "--proto-redir", "=https", "--retry", "2",
                            "--max-time", "200", "-o", archive, URL+url], check=True)
            verify(archive, digest)
            if archive.suffix == ".zip":
                with zipfile.ZipFile(archive) as z:
                    z.extractall(directory)
            else:
                subprocess.run(["tar", "-xzf", archive, "-C", directory], check=True)
    if os.name != "nt":
        for f in [*(dest/"bin").iterdir(), dest/"bin/internal/tcc"]:
            if f.is_file():
                f.chmod(f.stat().st_mode | 0o100)
    values = dict(MOON_HOME=str(dest), MOON_TOOLCHAIN_ROOT=str(dest), MOON_NO_UPDATE_CHECK="1")
    os.environ.update(values)
    os.environ["PATH"] = str(dest / "bin") + os.pathsep + os.environ["PATH"]
    suffix = ".exe" if os.name == "nt" else ""
    moon = dest / "bin" / ("moon"+suffix)
    moonc = dest / "bin" / ("moonc"+suffix)
    subprocess.run([moon, "version", "--all"], check=True)
    for command, expected in [([moonc, "-v"], "v"+VERSION+" "),
                              ([moon, "version"], "moon 0.1.20261218 ")]:
        if not subprocess.check_output(command).decode().startswith(expected):
            sys.exit("Unexpected MoonBit compiler or driver")
    for flags in (["--all"], ["--target", "wasm-gc", "--quiet"]):
        subprocess.run([moon, "-C", dest / "lib/core", "bundle",
                        "--warn-list", "-a", *flags], check=True)
    return values


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Use setup.py NEW_ABSOLUTE_DIRECTORY or setup.py --ci")
    ci = sys.argv[1] == "--ci"
    dest = Path(os.environ["RUNNER_TEMP"]) / "qingjian-sdk" if ci else Path(sys.argv[1])
    values = install(dest)
    if ci:
        with open(os.environ["GITHUB_PATH"], "a", encoding="utf8") as f:
            print(dest / "bin", file=f)
        with open(os.environ["GITHUB_ENV"], "a", encoding="utf8") as f:
            for name, value in values.items():
                print(name + "=" + value, file=f)
