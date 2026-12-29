import csv, io
def to_csv(rows):
    if not rows: return ""
    buf=io.StringIO(); w=csv.DictWriter(buf,fieldnames=list(rows[0])); w.writeheader(); w.writerows(rows); return buf.getvalue()
def decode(raw):
    for enc in ("utf-8-sig","gbk"):
        try: return raw.decode(enc)
        except UnicodeDecodeError: pass
    return raw.decode("utf-8","replace")

import zipfile
from xml.sax.saxutils import escape
def to_xlsx(rows):
    """Native .xlsx via stdlib only (inline strings)."""
    cols=list(rows[0]) if rows else []
    def cell(ref,val): return f'<c r="{ref}" t="inlineStr"><is><t>{escape(str(val))}</t></is></c>'
    def colname(i):
        s=""
        i+=1
        while i: i,r=divmod(i-1,26); s=chr(65+r)+s
        return s
    sheet_rows=[]
    all_rows=[{c:c for c in cols}]+list(rows)
    for ri,row in enumerate(all_rows,1):
        cells="".join(cell(f"{colname(ci)}{ri}",row.get(c,"")) for ci,c in enumerate(cols))
        sheet_rows.append(f'<row r="{ri}">{cells}</row>')
    sheet=('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      f'<sheetData>{"".join(sheet_rows)}</sheetData></worksheet>')
    parts={
     "[Content_Types].xml":'<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>',
     "_rels/.rels":'<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>',
     "xl/workbook.xml":'<?xml version="1.0"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="clean" sheetId="1" r:id="rId1"/></sheets></workbook>',
     "xl/_rels/workbook.xml.rels":'<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>',
     "xl/worksheets/sheet1.xml":sheet}
    buf=io.BytesIO()
    with zipfile.ZipFile(buf,"w",zipfile.ZIP_DEFLATED) as z:
        for name,data in parts.items(): z.writestr(name,data)
    return buf.getvalue()
