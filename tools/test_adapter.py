"""Synthetic GBK input and the existing command-line XLSX export adapter."""
from pathlib import Path
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
import zipfile

root = Path(__file__).resolve().parents[1]
cli = root / "src/cli.py"
with tempfile.TemporaryDirectory() as d:
    src = Path(d) / "synthetic.csv"
    dest = Path(d) / "clean.xlsx"
    text = '姓名,编号,备注\n甲,0001,"甲,乙"\n乙,0002,=1+1\n'
    raw = text.encode("gbk")
    src.write_bytes(raw)
    decoded = subprocess.check_output([sys.executable, "-X", "utf8", cli, src])
    if decoded.decode("utf8").splitlines() != text.splitlines():
        raise ValueError("GBK decode changed")
    subprocess.run([sys.executable, cli, src, "--xlsx", dest], check=True, stdout=subprocess.PIPE)
    with zipfile.ZipFile(dest) as z:
        sheet = ET.fromstring(z.read("xl/worksheets/sheet1.xml"))
        values = [t.text for t in sheet.findall(".//{*}t")]
        expected = ["姓名", "编号", "备注", "甲", "0001", "甲,乙", "乙", "0002", "=1+1"]
        if values != expected or sheet.findall(".//{*}f") or src.read_bytes() != raw:
            raise ValueError("XLSX export or original data changed")
print("PASS CLI GBK decode, unchanged input, XLSX text IDs, quoted comma and literal formula")
