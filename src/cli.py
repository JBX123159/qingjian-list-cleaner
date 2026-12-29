import sys
from cleaner import parse_csv, dedup, anomalies
from export import decode, to_csv
def main(path, key="name"):
    rows=parse_csv(decode(open(path,"rb").read()))
    clean=dedup(rows,[key]); print(to_csv(clean)); print(anomalies(rows,[key]),file=sys.stderr)
if __name__=="__main__": main(sys.argv[1])
