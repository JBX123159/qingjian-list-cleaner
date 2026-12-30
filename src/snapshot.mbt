///|
/// One ID group, or one unpaired row without an ID. Column numbers refer
/// to the BEFORE header and are 1-based. Input lines are physical lines.
#derive(ToJson)
pub struct Change {
  group : Int32
  id : String
  status : String
  before_lines : Array[Int32]
  after_lines : Array[Int32]
  changed_columns : Array[Int32]
  reasons : Array[String]
}

///|
/// Changes are ordered by first appearance in before, then unseen after rows.
/// Group totals and input row counts measure different things.
#derive(ToJson)
pub struct Comparison {
  error : String
  header : Array[String]
  groups : Array[Change]
  before_rows : Int32
  after_rows : Int32
  unchanged : Int32
  added : Int32
  removed : Int32
  changed : Int32
  ambiguous : Int32
  changes_csv : String
  origins_csv : String
}

///|
fn failed_comparison(error : String) -> Comparison {
  {
    error,
    header: [],
    groups: [],
    before_rows: 0,
    after_rows: 0,
    unchanged: 0,
    added: 0,
    removed: 0,
    changed: 0,
    ambiguous: 0,
    changes_csv: "",
    origins_csv: "",
  }
}

///|
priv struct Bucket {
  id : String
  left : Array[Decision]
  right : Array[Decision]
}

///|
/// Never use a synthetic ID as a map key. Even an input literally named
/// "missing:1" cannot collide with an unkeyed row.
fn collect_side(
  order : Array[Bucket],
  by_id : Map[String, Int32],
  rows : Array[Decision],
  id_col : Int32,
  left~ : Bool,
) -> Unit {
  for row in rows {
    let raw = cell(row.values, id_col)
    let id = if only_ignored(raw) { "" } else { raw }
    let index = match by_id.get(id) {
      Some(i) => i
      None => {
        let i = order.length()
        if id != "" {
          by_id[id] = i
        }
        order.push({ id, left: [], right: [], })
        i
      }
    }
    let bucket = order[index]
    if left {
      bucket.left.push(row)
    } else {
      bucket.right.push(row)
    }
  }
}

///|
/// Both sides must be full, clean singletons before comparing fields.
/// Repeated *identical* rows are still ambiguous in snapshot mode.
fn classify(b : Bucket, group : Int32, alignment : Array[Int32]) -> Change {
  let reasons : Array[String] = []
  if b.id == "" {
    reasons.push("missing_id")
  }
  if b.left.length() > 1 {
    reasons.push("multiple_before")
  }
  if b.right.length() > 1 {
    reasons.push("multiple_after")
  }
  if b.left.any(row => row.status == "review") {
    reasons.push("review_before")
  }
  if b.right.any(row => row.status == "review") {
    reasons.push("review_after")
  }
  let changed_columns : Array[Int32] = []
  let status = if !reasons.is_empty() {
    "ambiguous"
  } else if b.left.is_empty() {
    "added"
  } else if b.right.is_empty() {
    "removed"
  } else {
    let old = b.left[0].values
    let current = b.right[0].values
    for i, j in alignment {
      if old[i] != current[j] {
        changed_columns.push(i + 1)
      }
    }
    if changed_columns.is_empty() {
      "unchanged"
    } else {
      "changed"
    }
  }
  {
    group,
    id: b.id,
    status,
    before_lines: b.left.map(row => row.line),
    after_lines: b.right.map(row => row.line),
    changed_columns,
    reasons,
  }
}

///|
/// A fixed ID: prefix preserves leading zeroes and protects formula-like IDs.
/// Exports never copy names, phone numbers, email addresses or free-text notes
/// from non-ID fields. Identifiers themselves can still be sensitive.
fn summary_row(change : Change) -> Array[String] {
  let id = if change.id == "" { "" } else { "ID:" + change.id }
  [
    "G\{change.group}",
    change.status,
    id,
    change.before_lines.length().to_string(),
    change.after_lines.length().to_string(),
    change.changed_columns.map(i => "C\{i}").join("|"),
    change.reasons.join("|"),
  ]
}

///|
fn trace_rows(
  output : Array[Array[String]],
  rows : Array[Decision],
  side : String,
  change : Change,
) -> Unit {
  for row in rows {
    output.push([
      "G\{change.group}",
      side,
      row.line.to_string(),
      change.status,
      row.issues.join("|"),
    ])
  }
}

///|
/// Compare two strict roster snapshots. Matching uses literal ID text, never
/// names or contacts. Header aliases and column order are aligned by role.
/// The same decisions as clean_roster are reused, including all duplicate
/// and rejected rows. A structural error returns neither export.
pub fn reconcile(before : String, after : String) -> Comparison {
  let a = clean_roster(before, "first", check_ids=true)
  if a.error != "" {
    return failed_comparison("before / " + a.error)
  }
  let b = clean_roster(after, "first", check_ids=true)
  if b.error != "" {
    return failed_comparison("after / " + b.error)
  }
  let old_header = a.header.map(role)
  let new_header = b.header.map(role)
  let index : Map[String, Int32] = Map([])
  for i, label in new_header {
    index[label] = i
  }
  if old_header.length() != new_header.length() ||
    !old_header.all(k => index.contains(k)) {
    return failed_comparison("schema_mismatch")
  }
  let alignment = old_header.map(k => index[k])
  let order : Array[Bucket] = []
  let by_id : Map[String, Int32] = Map([])
  collect_side(order, by_id, a.rows, column_index(old_header, "id"), left=true)
  collect_side(order, by_id, b.rows, column_index(new_header, "id"), left=false)
  let groups : Array[Change] = []
  let summaries = [
    [
      "qj_group", "qj_status", "qj_id", "qj_before", "qj_after", "qj_changed_columns",
      "qj_reasons",
    ],
  ]
  let origins = [["qj_group", "qj_side", "qj_line", "qj_status", "qj_issues"]]
  let mut unchanged = 0
  let mut added = 0
  let mut removed = 0
  let mut changed = 0
  let mut ambiguous = 0
  let mut before_rows = 0
  let mut after_rows = 0
  for i, bucket in order {
    let ch = classify(bucket, i + 1, alignment)
    match ch.status {
      "unchanged" => unchanged += 1
      "changed" => changed += 1
      "added" => added += 1
      "removed" => removed += 1
      "ambiguous" => ambiguous += 1
      _ => return failed_comparison("partition")
    }
    groups.push(ch)
    summaries.push(summary_row(ch))
    trace_rows(origins, bucket.left, "before", ch)
    trace_rows(origins, bucket.right, "after", ch)
    before_rows += bucket.left.length()
    after_rows += bucket.right.length()
  }
  if before_rows != a.input_rows ||
    after_rows != b.input_rows ||
    origins.length() != 1 + before_rows + after_rows ||
    unchanged + added + removed + changed + ambiguous != groups.length() {
    return failed_comparison("partition")
  }
  {
    error: "",
    header: a.header,
    groups,
    before_rows,
    after_rows,
    unchanged,
    added,
    removed,
    changed,
    ambiguous,
    changes_csv: to_csv(summaries),
    origins_csv: to_csv(origins),
  }
}

///|
/// Check canonical report text, not authenticity or underlying field equality.
/// Different inputs may yield identical reports. Never include cell data in errors.
pub fn Comparison::verify_exports(
  self : Comparison,
  changes : String,
  origins : String,
) -> (String, Int32)? {
  if self.error != "" {
    return Some(("source", 0))
  }
  if different_line(self.changes_csv, changes) is Some(n) {
    return Some(("changes.csv", n))
  }
  if different_line(self.origins_csv, origins) is Some(n) {
    return Some(("origins.csv", n))
  }
  None
}
