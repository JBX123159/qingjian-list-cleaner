///|
/// Values are the unmodified parsed fields, including leading zeroes.
#derive(ToJson)
pub struct Decision {
  line : Int32
  status : String
  issues : Array[String]
  retained_line : Int32
  values : Array[String]
}

///|
#derive(ToJson)
pub struct CleanResult {
  error : String
  header : Array[String]
  rows : Array[Decision]
  csv_out : String
  ledger_csv : String
  anomalies : Array[String]
  audit : Array[String]
  input_rows : Int32
  kept_rows : Int32
  review_rows : Int32
  duplicate_rows : Int32
}

///|
fn failure(line : Int32, reason : String) -> CleanResult {
  let error = "line \{line} / \{reason}"
  {
    error,
    header: [],
    rows: [],
    csv_out: "",
    ledger_csv: "",
    anomalies: [],
    audit: [error],
    input_rows: 0,
    kept_rows: 0,
    review_rows: 0,
    duplicate_rows: 0,
  }
}

///|
/// Invalid files produce no partial downloads. Invalid records remain in the ledger.
pub fn clean_pipeline(text : String, strategy : String) -> CleanResult {
  clean_roster(text, strategy, check_ids=false)
}

///|
/// Optional identity check for forms where one ID must identify exactly one
/// distinct record. Compare all parsed fields, including extra columns.
/// No normalization: "0001" and "1" are different. A conflicting group has
/// no winner, even if a valid repeated row is followed by a malformed variant.
pub fn clean_roster(
  text : String,
  strategy : String,
  check_ids~ : Bool,
) -> CleanResult {
  let records = read_records(text) catch {
    InvalidCsv(line, code) => return failure(line, code)
  }
  if records.is_empty() {
    return failure(1, "missing_header")
  }
  if strategy != "first" && strategy != "last" {
    return failure(1, "strategy")
  }
  let header = records[0].fields
  let columns = header.map(role)
  let seen : Map[String, Bool] = Map([])
  for i, key in columns {
    if only_ignored(key) ||
      key.has_prefix("qj_") ||
      spreadsheet_risk(header[i]) ||
      header[i].contains_any(chars="\r\n") {
      return failure(1, "invalid_header")
    }
    if seen.contains(key) {
      return failure(1, "duplicate_header")
    }
    seen[key] = true
  }
  let name = column_index(columns, "name")
  let phone = column_index(columns, "phone")
  let email = column_index(columns, "email")
  if name < 0 {
    return failure(1, "name_header")
  }
  if phone < 0 && email < 0 {
    return failure(1, "contact_header")
  }
  let id_index = column_index(columns, "id")
  if check_ids && id_index < 0 {
    return failure(1, "id_header")
  }
  // Keep just one representative key per ID and flag divergent groups.
  // Winner selection below is provisional until the entire input has been seen.
  let representatives : Map[String, String] = Map([])
  let conflicts : Map[String, Bool] = Map([])
  let winners : Map[String, Int32] = Map([])
  let issues : Array[Array[String]] = [[]]
  let keys = [""]
  for i, r in records {
    if i == 0 {
      continue
    }
    if r.fields.length() > header.length() {
      return failure(r.line, "extra_fields")
    }
    let codes = inspect_record(r.fields, columns, name, phone, email)
    issues.push(codes)
    let k = record_key(r.fields)
    keys.push(k)
    if check_ids {
      let id = cell(r.fields, id_index)
      if only_ignored(id) {
        codes.push("missing:id")
      } else {
        match representatives.get(id) {
          None => representatives[id] = k
          Some(key) if key != k => conflicts[id] = true
          _ => ()
        }
      }
    }
    if codes.is_empty() && (strategy == "last" || !winners.contains(k)) {
      winners[k] = r.line
    }
  }
  let audit = audit_new()
  let input_rows = records.length() - 1
  audit_log(audit, "parse", "\{input_rows} data rows")
  audit_log(audit, "strategy", strategy)
  if check_ids {
    audit_log(audit, "id", "\{conflicts.length()} conflicting groups")
  }
  let rows : Array[Decision] = []
  let clean = [["qj_line"] + header]
  let ledger = [
    ["qj_line", "qj_status", "qj_issues", "qj_retained_line", "qj_fields"] +
    header,
  ]
  let anomalies : Array[String] = []
  let mut duplicate_rows = 0
  for i, r in records {
    if i == 0 {
      continue
    }
    let line = r.line
    let values = r.fields
    let codes = issues[i]
    if check_ids && conflicts.contains(cell(values, id_index)) {
      codes.push("id_conflict")
    }
    let reason = codes.join(",")
    let retained_line = if codes.is_empty() { winners[keys[i]] } else { 0 }
    let status = if !codes.is_empty() {
      anomalies.push("row \{line}: \{reason}")
      "review"
    } else if line != retained_line {
      duplicate_rows += 1
      "duplicate"
    } else {
      clean.push([line.to_string()] + values)
      "pass"
    }
    let target = if retained_line == 0 { "" } else { retained_line.to_string() }
    audit_log(audit, status, "line \{line} / \{reason} / \{target}")
    rows.push({ line, status, issues: codes, retained_line, values, })
    let safe = values.map(v => {
      if spreadsheet_risk(v) {
        "[text] " + v
      } else {
        v
      }
    })
    while safe.length() < header.length() {
      safe.push("")
    }
    ledger.push(
      [line.to_string(), status, reason, target, values.length().to_string()] +
      safe,
    )
  }
  let kept_rows = clean.length() - 1
  let review_rows = anomalies.length()
  if kept_rows + review_rows + duplicate_rows != input_rows ||
    rows.length() != input_rows {
    return failure(0, "partition")
  }
  audit_log(
    audit,
    "export",
    "\{kept_rows} pass / \{review_rows} review / \{duplicate_rows} duplicate",
  )
  {
    error: "",
    header,
    rows,
    csv_out: to_csv(clean),
    ledger_csv: to_csv(ledger),
    anomalies,
    audit: audit_replay(audit),
    input_rows,
    kept_rows,
    review_rows,
    duplicate_rows,
  }
}

///|
pub fn demo_csv() -> String {
  "name,phone\na,13800000000\na,13800000000\nb,123\n,13900000000\n"
}

///|
test "pipeline end to end" {
  let r = clean_pipeline(demo_csv(), "first")
  assert_eq(r.input_rows, 4)
  assert_eq(r.kept_rows, 1)
  assert_eq(r.anomalies.length(), 2)
  assert_eq(r.duplicate_rows, 1)
  assert_eq(r.csv_out, "qj_line,name,phone\n2,a,13800000000\n")
  let r2 = clean_pipeline("name,phone\na,111\na,222\n", "last")
  assert_eq(r2.review_rows, 2)
  assert_eq(r2.duplicate_rows, 0)
}
