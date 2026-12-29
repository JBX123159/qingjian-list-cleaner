"""Adapter only: GBK/UTF-8 decode + xlsx export.
Cleaning logic lives in MoonBit (src/*.mbt, `moon run cmd/main`)."""
import csv, io, sys
from export import decode, to_xlsx

def main(argv):
    rows = list(csv.DictReader(io.StringIO(decode(open(argv[1], "rb").read()))))
    if "--xlsx" in argv:
        out = argv[argv.index("--xlsx") + 1]
        open(out, "wb").write(to_xlsx(rows)); print(f"wrote {out}")
    else:
        print(decode(open(argv[1], "rb").read()), end="")
if __name__ == "__main__":
    main(sys.argv)
