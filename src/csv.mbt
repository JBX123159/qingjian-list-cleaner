///|
/// The first physical line of a logical record includes the header in its count.
priv struct LocatedRow {
  line : Int32
  fields : Array[String]
}

///|
#derive(Debug)
pub suberror CsvError {
  InvalidCsv(Int32, String)
}

///|
fn read_records(text : String) -> Array[LocatedRow] raise CsvError {
  if text.length() > 2097152 {
    raise InvalidCsv(1, "size")
  }
  let rows : Array[LocatedRow] = []
  let mut fields : Array[String] = []
  let field = StringBuilder()
  let mut start = 1
  let mut line = 1
  let mut quoted = false
  let mut closed = false
  let mut started = false
  let mut cr = false
  let mut first = true
  for c in text {
    if first {
      first = false
      if c == '\u{FEFF}' {
        continue
      }
    }
    if c == '\u{0}' {
      raise InvalidCsv(line, "nul")
    }
    let pair = cr && c == '\n'
    cr = c == '\r'
    if pair && !quoted {
      continue
    }
    let newline = cr || c == '\n'
    if quoted {
      if c == '"' {
        quoted = false
        closed = true
      } else {
        if newline && !pair {
          line += 1
        }
        field.write_char(c)
      }
    } else if c == '"' {
      if closed {
        field.write_char('"')
      } else if started {
        raise InvalidCsv(line, "bare_quote")
      }
      quoted = true
      closed = false
      started = true
    } else if c == ',' || newline {
      fields.push(field.to_string())
      if fields.length() > 64 {
        raise InvalidCsv(line, "column_limit")
      }
      field.reset()
      started = false
      closed = false
      if newline {
        rows.push({ line: start, fields, })
        if rows.length() > 10001 {
          raise InvalidCsv(start, "row_limit")
        }
        line += 1
        start = line
        fields = []
      }
    } else {
      if closed {
        raise InvalidCsv(line, "after_quote")
      }
      field.write_char(c)
      started = true
    }
  }
  if quoted {
    raise InvalidCsv(start, "unclosed_quote")
  }
  if started || fields.length() > 0 {
    fields.push(field.to_string())
    if fields.length() > 64 {
      raise InvalidCsv(start, "column_limit")
    }
    rows.push({ line: start, fields, })
    if rows.length() > 10001 {
      raise InvalidCsv(start, "row_limit")
    }
  }
  rows
}

///|
/// Invalid syntax fails explicitly, never return a partial table.
pub fn parse_csv(text : String) -> Array[Array[String]] raise CsvError {
  read_records(text).map(r => r.fields)
}

///|
/// Index of a header column by name, or -1 when absent.
pub fn column_index(header : Array[String], name : String) -> Int32 {
  let mut idx = -1
  for i, h in header {
    if h.trim().to_owned() == name {
      idx = i
    }
  }
  idx
}

///|
/// Safe cell access: missing columns read as empty string.
pub fn cell(row : Array[String], idx : Int32) -> String {
  if idx < 0 || idx >= row.length() {
    ""
  } else {
    row[idx]
  }
}

///|
test "csv quoted fields" {
  let rows = parse_csv(
    "name,phone,note\n\"a,b\",13800000000,\"say \"\"hi\"\"\"\n",
  )
  assert_eq(rows.length(), 2)
  assert_eq(rows[1][0], "a,b")
  assert_eq(rows[1][2], "say \"hi\"")
  assert_eq(column_index(rows[0], "phone"), 1)
  assert_eq(cell(rows[1], 9), "")
}
