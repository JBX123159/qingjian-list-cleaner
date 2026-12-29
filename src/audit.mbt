///|
/// Audit log: every cleaning decision is recorded so a run can be
/// replayed and explained row by row.
pub struct Audit {
  events : Array[String]
}

///|
/// Create an empty audit log.
pub fn audit_new() -> Audit {
  { events: [], }
}

///|
/// Append one event "action: detail".
pub fn audit_log(a : Audit, action : String, detail : String) -> Unit {
  a.events.push(action + ": " + detail)
}

///|
/// Replay: the recorded events in order.
pub fn audit_replay(a : Audit) -> Array[String] {
  a.events.copy()
}

///|
/// Render the audit log as plain text lines.
pub fn audit_text(a : Audit) -> String {
  let mut out = ""
  for e in a.events {
    out = out + e + "\n"
  }
  out
}

///|
test "audit log replay" {
  let a = audit_new()
  audit_log(a, "parse", "3 rows")
  audit_log(a, "drop", "row 2 duplicate of a")
  assert_eq(audit_replay(a).length(), 2)
  assert_eq(audit_replay(a)[0], "parse: 3 rows")
}
