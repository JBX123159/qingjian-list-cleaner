import csv, io, re
def parse_csv(text):
    return list(csv.DictReader(io.StringIO(text)))
def dedup(rows, key, strategy="first"):
    seen={}
    for r in rows:
        k=tuple(r.get(c,"").strip() for c in key)
        if k not in seen or strategy=="last": seen[k]=r
    return list(seen.values())
def anomalies(rows, required):
    out=[]
    for i,r in enumerate(rows):
        issues=[f"missing:{c}" for c in required if not r.get(c,"").strip()]
        if r.get("phone") and not re.fullmatch(r"1\d{10}", r["phone"].strip()): issues.append("bad_phone")
        if issues: out.append({"row":i,"issues":issues})
    return out
