// Qingjian core (MoonBit): normalization, dedup, anomaly marking.
pub fn normalize(s : String) -> String { s.trim().to_owned().to_lower() }

pub fn is_duplicate(a : String, b : String) -> Bool {
  normalize(a) == normalize(b)
}

pub fn valid_phone(s : String) -> Bool {
  let t = s.trim().to_owned()
  if t.length() != 11 { return false }
  if t[0] != '1' { return false }
  for c in t {
    if c < '0' || c > '9' { return false }
  }
  true
}

/// Keep first occurrence of each normalized key.
pub fn dedup_keys(keys : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for k in keys {
    let n = normalize(k)
    let mut seen = false
    for e in out {
      if normalize(e) == n { seen = true }
    }
    if !seen { out.push(k) }
  }
  out
}

/// Issue codes for one row: missing_name / bad_phone.
pub fn row_issues(name : String, phone : String) -> Array[String] {
  let issues : Array[String] = []
  if normalize(name) == "" { issues.push("missing:name") }
  if phone.trim().to_owned() != "" && !valid_phone(phone) { issues.push("bad_phone") }
  issues
}

test "dedup and anomalies" {
  assert_eq(dedup_keys(["a", "A ", "b"]).length(), 2)
  assert_eq(valid_phone("13800000000"), true)
  assert_eq(valid_phone("123"), false)
  assert_eq(row_issues("", "123").length(), 2)
  assert_eq(row_issues("a", "13800000000").length(), 0)
}
