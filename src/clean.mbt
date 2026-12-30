///|
/// Core cleaning logic: normalization, two-strategy dedup, anomaly marks.
pub fn normalize(s : String) -> String {
  s.trim().to_owned().to_lower()
}

///|
pub fn is_duplicate(a : String, b : String) -> Bool {
  normalize(a) == normalize(b)
}

///|
/// Mainland mobile: shape check only, 1[3-9] and nine digits.
pub fn valid_phone(s : String) -> Bool {
  let t = s.trim().to_owned()
  if t.length() != 11 {
    return false
  }
  if t[0] != '1' || t[1] < '3' || t[1] > '9' {
    return false
  }
  for c in t {
    if c < '0' || c > '9' {
      return false
    }
  }
  true
}

///|
/// Keep first occurrence of each normalized key.
pub fn dedup_keys(keys : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for k in keys {
    let n = normalize(k)
    let mut seen = false
    for e in out {
      if normalize(e) == n {
        seen = true
      }
    }
    if !seen {
      out.push(k)
    }
  }
  out
}

///|
/// Legacy key utility. Unsafe for identity matching. The roster pipeline never calls this.
/// Dedup data rows by key column. strategy "first" keeps the first row
/// per normalized key, "last" keeps the last row (order of first sighting).
/// Returns (kept rows, dropped row indexes into `rows`).
pub fn dedup_rows(
  rows : Array[Array[String]],
  key_idx : Int32,
  strategy : String,
) -> (Array[Array[String]], Array[Int32]) {
  let kept : Array[Array[String]] = []
  let kept_keys : Array[String] = []
  let kept_src : Array[Int32] = []
  let dropped : Array[Int32] = []
  for i, r in rows {
    let k = normalize(cell(r, key_idx))
    let mut pos = -1
    for j, e in kept_keys {
      if e == k {
        pos = j
      }
    }
    if pos < 0 {
      kept.push(r)
      kept_keys.push(k)
      kept_src.push(i)
    } else if strategy == "last" {
      dropped.push(kept_src[pos])
      kept[pos] = r
      kept_src[pos] = i
    } else {
      dropped.push(i)
    }
  }
  (kept, dropped)
}

///|
/// Issue codes for one row given name/phone column indexes.
pub fn row_issues_at(
  row : Array[String],
  name_idx : Int32,
  phone_idx : Int32,
) -> Array[String] {
  let issues : Array[String] = []
  if normalize(cell(row, name_idx)) == "" {
    issues.push("missing:name")
  }
  let phone = cell(row, phone_idx).trim().to_owned()
  if phone == "" {
    issues.push("missing:phone")
  } else if !valid_phone(phone) {
    issues.push("bad_phone")
  }
  issues
}

///|
/// Backwards-compatible helper used by earlier tests.
pub fn row_issues(name : String, phone : String) -> Array[String] {
  row_issues_at([name, phone], 0, 1)
}

///|
/// Anomaly report lines "row <n>: <issue>,<issue>" for data rows.
/// Row numbers are 1-based over data rows (header excluded).
pub fn anomaly_report(
  rows : Array[Array[String]],
  name_idx : Int32,
  phone_idx : Int32,
) -> Array[String] {
  let out : Array[String] = []
  for i, r in rows {
    let issues = row_issues_at(r, name_idx, phone_idx)
    if issues.length() > 0 {
      let mut line = "row " + (i + 1).to_string() + ": "
      for j, s in issues {
        if j > 0 {
          line = line + ","
        }
        line = line + s
      }
      out.push(line)
    }
  }
  out
}

///|
test "dedup strategies and anomalies" {
  assert_eq(dedup_keys(["a", "A ", "b"]).length(), 2)
  assert_eq(valid_phone("13800000000"), true)
  assert_eq(valid_phone("123"), false)
  let rows = [["a", "111"], ["b", "13800000000"], ["A", "222"]]
  let (first, dropped_first) = dedup_rows(rows, 0, "first")
  assert_eq(first.length(), 2)
  assert_eq(first[0][1], "111")
  assert_eq(dropped_first.length(), 1)
  let (last, _) = dedup_rows(rows, 0, "last")
  assert_eq(last[0][1], "222")
  assert_eq(row_issues("", "123").length(), 2)
  assert_eq(row_issues("a", "13800000000").length(), 0)
  assert_eq(anomaly_report(rows, 0, 1).length(), 2)
}
