/// CSV export with RFC 4180 quoting.

///|
/// Quote a field when it contains comma, quote or newline.
pub fn csv_escape(field : String) -> String {
  let mut need = false
  for c in field {
    if c == ',' || c == '"' || c == '\n' || c == '\r' {
      need = true
    }
  }
  if !need {
    return field
  }
  let mut out = "\""
  for c in field {
    if c == '"' {
      out = out + "\"\""
    } else {
      out = out + c.to_string()
    }
  }
  out + "\""
}

///|
/// Serialize rows (header first) back to CSV text.
pub fn to_csv(rows : Array[Array[String]]) -> String {
  let mut out = ""
  for r in rows {
    for j, f in r {
      if j > 0 {
        out = out + ","
      }
      out = out + csv_escape(f)
    }
    out = out + "\n"
  }
  out
}

///|
test "csv export quoting roundtrip" {
  let rows = [["name", "note"], ["a,b", "say \"hi\""]]
  let text = to_csv(rows)
  let back = parse_csv(text)
  assert_eq(back[1][0], "a,b")
  assert_eq(back[1][1], "say \"hi\"")
}
