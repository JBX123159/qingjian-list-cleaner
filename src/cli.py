import sys
from cleaner import parse_csv, dedup, anomalies
from export import decode, to_csv, to_xlsx
def main(argv):
    rows=parse_csv(decode(open(argv[1],"rb").read()))
    clean=dedup(rows,["name"])
    if "--xlsx" in argv:
        out=argv[argv.index("--xlsx")+1]
        open(out,"wb").write(to_xlsx(clean)); print(f"wrote {out}")
    else:
        print(to_csv(clean))
    print(anomalies(rows,["name"]),file=sys.stderr)
if __name__=="__main__": main(sys.argv)
