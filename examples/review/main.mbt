///|
/// A volunteer desk can trust only a narrow type of edit: reassignment of
/// a shift. The desk, rather than the library, owns this policy. Each number
/// refers to a group in this report only. Never infer identity by name.
priv struct Queue {
  unchanged : Int32
  shifts : Array[Int32]
  manual : Array[Int32]
}

///|
/// First recompute the two reports from trusted snapshots. Check the reports
/// delivered to the desk, then decide which edits need manual inspection.
/// An unexpected schema or mismatch must not produce an empty "safe" queue.
fn review(
  before : String,
  after : String,
  changes : String,
  origins : String,
  trusted : String,
) -> Queue? {
  guard @roster.checked_snapshot(before, after, changes, origins, trusted)
    is Ok(r) else {
    return None
  }
  let shift = @roster.column_index(r.header, "shift")
  guard shift >= 0 else { return None }
  let shifts = []
  let manual = []
  for item in r.groups {
    match item.status {
      "unchanged" => continue
      "changed" if item.changed_columns.length() == 1 &&
        item.changed_columns[0] == shift + 1 => shifts.push(item.group)
      _ => manual.push(item.group)
    }
  }
  guard r.unchanged + shifts.length() + manual.length() == r.groups.length() else {
    return None
  }
  Some({ unchanged: r.unchanged, shifts, manual, })
}

///|
/// A local, deterministic integration example. No files, IDs, contact
/// details or external side effects in the output.
fn main {
  let before = "id,name,email,shift\n001,A,a@e.invalid,AM\n002,B,b@e.invalid,AM\n003,C,c@e.invalid,PM\n004,D,d@e.invalid,AM\n004,D,d@e.invalid,AM\n005,E,e@e.invalid,AM"
  let after = "shift,Email,ID,Name\nPM,a@e.invalid,001,A\nAM,other@e.invalid,002,B\nPM,c@e.invalid,003,C\nAM,d@e.invalid,004,D\nAM,f@e.invalid,006,F"
  let clean = @roster.clean_pipeline(before, "first")
  guard clean.error == "" &&
    clean.kept_rows == 5 &&
    clean.rows[4].retained_line == 5 &&
    clean.verify_exports(clean.csv_out, clean.ledger_csv) is None &&
    clean.verify_exports(clean.csv_out, "") is Some(("ledger.csv", 1)) else {
    abort("single roster verification failed")
  }
  // Feed the originals to reconciliation. Feeding the cleaned export would
  // hide the repeated ID. Equal duplicates must remain ambiguous here.
  let bound = @roster.bind_snapshots(before, after)
  let diff = bound.comparison
  guard diff.ambiguous == 1 && diff.groups[3].before_lines == [5, 6] else {
    abort("lost ambiguity or source positions")
  }
  // Simulated handoff. In production read a previously secured copy of
  // the receipt, never generate a replacement from the received files.
  let trusted = bound.manifest
  let changes = "\u{FEFF}" + diff.changes_csv
  let origins = "\u{FEFF}" + diff.origins_csv
  guard review(before, after, changes, origins, trusted) is Some(q) else {
    abort("expected verified input")
  }
  guard q.unchanged == 1 && q.shifts == [1] && q.manual == [2, 4, 5, 6] else {
    abort("wrong review queue")
  }
  guard review(before, after, changes, origins + "x", trusted) is None &&
    review(before, after, "", origins, trusted) is None &&
    review("invalid", after, changes, origins, trusted) is None else {
    abort("invalid report accepted")
  }
  // An unexpected shift can give the exact same change summary.
  let substitute = after.replace(old="PM,a@e.invalid", new="NIGHT,a@e.invalid")
  let other = @roster.reconcile(before, substitute)
  guard other.verify_exports(changes, origins) is None &&
    review(before, substitute, changes, origins, trusted) is None else {
    abort("untrusted schedule reached the operator queue")
  }
  println(
    "unchanged=\{q.unchanged} shift-only=\{q.shifts.length()} manual=\{q.manual.length()}",
  )
}
