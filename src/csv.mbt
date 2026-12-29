/// CSV parsing (RFC 4180 subset): quoted fields, escaped quotes,
/// commas and newlines inside quotes, CRLF line endings.

///|
/// Parse CSV text into rows of fields. Empty trailing line is dropped.
pub fn parse_csv(text : String) -> Array[Array[String]] {
  let rows : Array[Array[String]] = []
  let mut row : Array[String] = []
  let mut field = ""
  let mut in_quotes = false
  let mut field_started = false
  let chars : Array[Char] = []
  for c in text {
    chars.push(c)
  }
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if in_quotes {
      if c == '"' {
        if i + 1 < chars.length() && chars[i + 1] == '"' {
          field = field + "\""
          i = i + 2
        } else {
          in_quotes = false
          i = i + 1
        }
      } else {
        field = field + c.to_string()
        i = i + 1
      }
    } else if c == '"' && !field_started {
      in_quotes = true
      field_started = true
      i = i + 1
    } else if c == ',' {
      row.push(field)
      field = ""
      field_started = false
      i = i + 1
    } else if c == '\n' || c == '\r' {
      if c == '\r' && i + 1 < chars.length() && chars[i + 1] == '\n' {
        i = i + 1
      }
      row.push(field)
      rows.push(row)
      row = []
      field = ""
      field_started = false
      i = i + 1
    } else {
      field = field + c.to_string()
      field_started = true
      i = i + 1
    }
  }
  if field_started || field != "" || row.length() > 0 {
    row.push(field)
    rows.push(row)
  }
  rows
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
