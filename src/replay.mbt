///|
/// Compare canonical exports against an independently recomputed result.
/// Accept an optional single UTF-8 BOM, but preserve CSV quoting and line endings.
/// None means both match. A mismatch names the export and its physical line.
/// ("source", 0) means the original failed validation. This verifies consistency
/// only, not authorship, authenticity or which of two equivalent inputs was used.
pub fn CleanResult::verify_exports(
  self : CleanResult,
  passed : String,
  ledger : String,
) -> (String, Int32)? {
  if self.error != "" {
    return Some(("source", 0))
  }
  if different_line(self.csv_out, passed) is Some(n) {
    return Some(("pass.csv", n))
  }
  if different_line(self.ledger_csv, ledger) is Some(n) {
    return Some(("ledger.csv", n))
  }
  None
}

///|
/// Count CRLF once even inside quoted cells. Never echo the differing field.
fn different_line(expected : String, received : String) -> Int32? {
  let offset = if received.has_prefix("\u{FEFF}") { 1 } else { 0 }
  let mut line = 1
  let mut cr = false
  for i in 0..<expected.length() {
    if i + offset >= received.length() || expected[i] != received[i + offset] {
      return Some(line)
    }
    let unit = expected[i]
    if unit == 13 || (unit == 10 && !cr) {
      line += 1
    }
    cr = unit == 13
  }
  if expected.length() + offset == received.length() {
    None
  } else {
    Some(line)
  }
}
