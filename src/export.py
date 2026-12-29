import csv, io
def to_csv(rows):
    if not rows: return ""
    buf=io.StringIO(); w=csv.DictWriter(buf,fieldnames=list(rows[0])); w.writeheader(); w.writerows(rows); return buf.getvalue()
def decode(raw):
    for enc in ("utf-8-sig","gbk"):
        try: return raw.decode(enc)
        except UnicodeDecodeError: pass
    return raw.decode("utf-8","replace")
