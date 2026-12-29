import sys; sys.path.insert(0, "src")
from export import to_xlsx, decode
import zipfile, io
z = zipfile.ZipFile(io.BytesIO(to_xlsx([{"name": "a", "phone": "13800000000"}])))
assert "xl/worksheets/sheet1.xml" in z.namelist()
assert b"13800000000" in z.read("xl/worksheets/sheet1.xml")
assert decode("名单".encode("gbk")) == "名单"
print("xlsx ok")
