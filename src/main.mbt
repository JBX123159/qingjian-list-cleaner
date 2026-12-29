///|
/// Qingjian List Cleaner — MoonBit main implementation.
/// Pipeline: parse CSV -> dedup (first/last) -> anomaly marks ->
/// audit log -> CSV export. Python is only an xlsx/GBK adapter.
pub struct CleanResult {
  csv_out : String
  anomalies : Array[String]
  audit : Array[String]
  input_rows : Int32
  kept_rows : Int32
}

///|
/// Full cleaning pipeline over CSV text.
/// Key column is "name" when present, else the first column.
/// strategy: "first" (default) or "last".
pub fn clean_pipeline(text : String, strategy : String) -> CleanResult {
  let audit = audit_new()
  let all = parse_csv(text)
  if all.length() == 0 {
    audit_log(audit, "parse", "empty input")
    return {
      csv_out: "",
      anomalies: [],
      audit: audit_replay(audit),
      input_rows: 0,
      kept_rows: 0,
    }
  }
  let header = all[0]
  let data : Array[Array[String]] = []
  for i, r in all {
    if i > 0 {
      data.push(r)
    }
  }
  audit_log(audit, "parse", data.length().to_string() + " data rows")
  let name_idx = column_index(header, "name")
  let phone_idx = column_index(header, "phone")
  let key_idx = if name_idx >= 0 { name_idx } else { 0 }
  let strat = if strategy == "last" { "last" } else { "first" }
  audit_log(audit, "strategy", strat)
  let (kept, dropped) = dedup_rows(data, key_idx, strat)
  for d in dropped {
    audit_log(
      audit,
      "drop",
      "row " +
      (d + 1).to_string() +
      " duplicate key " +
      normalize(cell(data[d], key_idx)),
    )
  }
  let anomalies = anomaly_report(data, name_idx, phone_idx)
  for a in anomalies {
    audit_log(audit, "anomaly", a)
  }
  let out_rows : Array[Array[String]] = [header]
  for r in kept {
    out_rows.push(r)
  }
  audit_log(
    audit,
    "export",
    kept.length().to_string() +
    " rows kept, " +
    dropped.length().to_string() +
    " dropped",
  )
  {
    csv_out: to_csv(out_rows),
    anomalies,
    audit: audit_replay(audit),
    input_rows: data.length(),
    kept_rows: kept.length(),
  }
}

///|
/// Built-in demo input (same shape as sample.csv) so `moon run`
/// demonstrates the full pipeline without file IO.
pub fn demo_csv() -> String {
  "name,phone\na,13800000000\na,13800000000\nb,123\n,13900000000\n"
}

///|
test "pipeline end to end" {
  let r = clean_pipeline(demo_csv(), "first")
  assert_eq(r.input_rows, 4)
  assert_eq(r.kept_rows, 3)
  assert_eq(r.anomalies.length(), 2)
  assert_eq(r.csv_out, "name,phone\na,13800000000\nb,123\n,13900000000\n")
  let r2 = clean_pipeline("name,phone\na,111\na,222\n", "last")
  assert_eq(r2.csv_out, "name,phone\na,222\n")
}
