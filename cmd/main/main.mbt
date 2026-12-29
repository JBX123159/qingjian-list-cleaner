///|
/// Demo entry: runs the full MoonBit cleaning pipeline on built-in
/// sample data (same shape as sample.csv) and prints cleaned CSV,
/// anomaly report and audit log. Run: moon run cmd/main
fn main {
  let r = @lib.clean_pipeline(@lib.demo_csv(), "first")
  println("== cleaned CSV ==")
  println(r.csv_out)
  println("== anomalies ==")
  for a in r.anomalies {
    println(a)
  }
  println("== audit ==")
  for e in r.audit {
    println(e)
  }
  println(
    "input=" + r.input_rows.to_string() + " kept=" + r.kept_rows.to_string(),
  )
}
