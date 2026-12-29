import sys; sys.path.insert(0,"src")
from cleaner import dedup, anomalies
assert len(dedup([{"name":"a"},{"name":"a"},{"name":"b"}],["name"]))==2
assert anomalies([{"name":"","phone":"123"}],["name"])[0]["issues"]
print("ok")
from export import to_xlsx
import zipfile, io
z=zipfile.ZipFile(io.BytesIO(to_xlsx([{"name":"a","phone":"13800000000"}])))
assert "xl/worksheets/sheet1.xml" in z.namelist()
assert b"13800000000" in z.read("xl/worksheets/sheet1.xml")
print("xlsx ok")
