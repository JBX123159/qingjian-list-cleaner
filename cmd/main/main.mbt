///|
/// Demo entry: runs the full MoonBit cleaning pipeline on built-in
/// sample data (same shape as sample.csv) and prints cleaned CSV,
/// anomaly report and audit log. Run: moon run cmd/main
fn demo() -> Unit {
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

///|
/// Other backends retain the original no-argument demo, never a silent fallback.
#cfg(not(target="native"))
fn main {
  let args = @env.args()
  let prefix = prefix_len()
  if args.length() > prefix {
    eprintln("Use --target native for file or stdin processing.")
    @env.exit(2)
  }
  demo()
}

///|
#cfg(target="js")
fn prefix_len() -> Int32 {
  2
}

///|
#cfg(not(any(target="native", target="js")))
fn prefix_len() -> Int32 {
  1
}
