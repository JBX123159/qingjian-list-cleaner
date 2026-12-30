///|
test "browser BOM or plain library text accepted independently, two BOMs rejected" {
  let r = @src.clean_pipeline(@src.demo_csv(), "first")
  let bom = "\u{FEFF}"
  for passed in [r.csv_out, bom + r.csv_out] {
    for ledger in [r.ledger_csv, bom + r.ledger_csv] {
      assert_true(r.verify_exports(passed, ledger) is None)
    }
  }
  assert_true(
    r.verify_exports(bom + bom + r.csv_out, r.ledger_csv)
    is Some(("pass.csv", 1)),
  )
}

///|
test "verify points at output physical line including CRLF in quoted notes" {
  let input = "name,email,id,note\r\n甲,a@e.invalid,001,\"a\r\nb\rc\nd\"\r\n乙,b@e.invalid,002,𠮷"
  let r = @src.clean_pipeline(input, "first")
  let changed = @src.clean_pipeline(input + "x", "first")
  assert_eq(r.rows[1].line, 6)
  assert_true(
    r.verify_exports(changed.csv_out, r.ledger_csv) is Some(("pass.csv", 6)),
  )
  assert_true(
    r.verify_exports(r.csv_out, changed.ledger_csv) is Some(("ledger.csv", 6)),
  )
}

///|
test "valid output only, unchanged formulas stay guarded, missing ledger rows detected" {
  let input = "name,email,notes\n甲,a@e.invalid,ok\n乙,b@e.invalid,=1"
  let r = @src.clean_pipeline(input, "first")
  let shorter = @src.clean_pipeline(
    "name,email,notes\n甲,a@e.invalid,ok\n", "first",
  )
  assert_eq(r.csv_out, shorter.csv_out)
  assert_true(r.ledger_csv.contains("[text] =1"))
  assert_true(
    r.verify_exports(r.csv_out, shorter.ledger_csv) is Some(("ledger.csv", 3)),
  )
  assert_true(
    r.verify_exports(r.csv_out + "x", r.ledger_csv) is Some(("pass.csv", 3)),
  )
  let bad = @src.clean_pipeline("", "first")
  assert_true(bad.verify_exports("", "") is Some(("source", 0)))
}

///|
test "replay checks retained pointers even with identical counts" {
  let a = @src.clean_pipeline(@src.demo_csv(), "first")
  let b = @src.clean_pipeline(@src.demo_csv(), "last")
  assert_eq(a.kept_rows, b.kept_rows)
  assert_true(
    a.verify_exports(a.csv_out, b.ledger_csv) is Some(("ledger.csv", 2)),
  )
  assert_true(
    b.verify_exports(a.csv_out, a.ledger_csv) is Some(("pass.csv", 2)),
  )
}
