///|
test "preserve names, numbers, unknown columns, exact text and physical positions" {
  let data = "member_id,name,email,note\r\n0001,A,a@example.invalid,\"1,\r\n2\"\r\n0002,A,a@example.invalid,\"1,\r\n2\"\r\n0001,A,a@example.invalid,\"1,\r\n2\"\r\n0001,A,a@example.invalid,x"
  let first = @src.clean_pipeline(data, "first")
  let last = @src.clean_pipeline(data, "last")
  assert_eq(first.error, "")
  assert_eq(first.kept_rows, 3)
  assert_eq(first.duplicate_rows, 1)
  assert_eq(first.rows[2].line, 6)
  assert_eq(first.rows[2].retained_line, 2)
  assert_eq(last.rows[0].retained_line, 6)
  assert_eq(last.rows[1].values[0], "0002")
  assert_eq(last.rows[0].values[3], "1,\r\n2")
  assert_eq(last.rows[3].line, 8)
  assert_eq(@src.parse_csv(first.ledger_csv).length(), 5)
  assert_eq(@src.parse_csv(last.csv_out)[1][0], "4")
}

///|
test "invalid records take precedence, never deduplicate errors" {
  let r = @src.clean_pipeline(
    "姓名,电话,编号\n,TEST-1,001\n,TEST-1,001\n甲,,002\n乙,10000000000,003",
    "first",
  )
  assert_eq(r.review_rows, 4)
  assert_eq(r.kept_rows, 0)
  assert_eq(r.rows[0].issues.join(","), "missing:name,bad_phone")
  assert_eq(r.rows[2].issues[0], "missing:contact")
  assert_eq(r.duplicate_rows, 0)
}

///|
test "header aliases and mixed contacts" {
  let r = @src.clean_pipeline(
    "\u{FEFF}电子邮箱, Name ,手机号码\nx@example.invalid,甲,\n,乙,13800000000\nxx,乙,13800000000\nx@y.z,丙,123",
    "first",
  )
  assert_eq(r.kept_rows, 2)
  assert_eq(r.review_rows, 2)
  assert_eq(r.rows[2].issues[0], "bad_email")
  assert_eq(r.rows[3].issues[0], "bad_phone")
}

///|
test "exact parsed strings, no case folding, whitespace folding or delimiter collisions" {
  let r = @src.clean_pipeline(
    "name,email,a,b\nA,a@e.invalid,a|b,c\nA,a@e.invalid,a,b|c\na,a@e.invalid,a,b|c\nA ,a@e.invalid,a,b|c\n\"A\",a@e.invalid,a,b|c",
    "first",
  )
  assert_eq(r.kept_rows, 4)
  assert_eq(r.rows[4].retained_line, 3)
}

///|
test "blank and short records, empty last field, carriage returns" {
  let r = @src.clean_pipeline(
    "姓名,邮箱,编号\r\r甲,a@e.invalid\r乙,b@e.invalid,\r", "first",
  )
  assert_eq(r.input_rows, 3)
  assert_eq(r.review_rows, 2)
  assert_eq(r.rows[1].line, 3)
  assert_eq(r.rows[1].issues[0], "width")
  assert_eq(r.rows[2].values.length(), 3)
  assert_eq(r.rows[2].status, "pass")
}

///|
test "lexical or header failures are atomic" {
  for
    bad in [
      "", "no,phone", "name,x", "姓名,name,email", "姓名,电话,手机号", "name,email,id,编号",
      "name,email,qj_line", "name,email,=1", "name,email\nA,a@e.invalid\n\"bad",
      "name,email\na\"x,b", "name,email\n\"a\"x,b", "name,email\na,b,c", "name,email\n\u{0},a@b.c",
    ] {
    let r = @src.clean_pipeline(bad, "last")
    assert_true(r.error != "")
    assert_eq(r.csv_out, "")
    assert_eq(r.ledger_csv, "")
    assert_eq(r.rows.length(), 0)
  }
}

///|
test "literal display and spreadsheet guard only in CSV outputs" {
  for v in ["=1+1", "   -1", "＋2", "@x", "\u{200B} =3", "\t+1"] {
    let r = @src.clean_pipeline(
      "name,email,note\n甲,a@example.invalid," + v,
      "first",
    )
    assert_eq(r.review_rows, 1)
    assert_eq(r.rows[0].values[2], v)
    assert_eq(@src.parse_csv(r.ledger_csv)[1][7], "[text] " + v)
  }
}

///|
test "determinism and conservation for both survivors" {
  let input = "name,email,member_id\n甲,a@x.invalid,0001\n甲,,0001\n甲,a@x.invalid,0001\n甲,a@x.invalid,0001"
  for policy in ["first", "last"] {
    let r = @src.clean_pipeline(input, policy)
    assert_eq(r.ledger_csv, @src.clean_pipeline(input, policy).ledger_csv)
    assert_eq(r.input_rows, r.kept_rows + r.review_rows + r.duplicate_rows)
    assert_eq(r.rows.length(), 4)
    assert_eq(r.review_rows, 1)
    assert_eq(r.duplicate_rows, 2)
    assert_eq(r.rows[2].retained_line, if policy == "first" { 2 } else { 5 })
  }
}

///|
test "mixed formatting prefixes cannot mask risky cells or headings" {
  for
    prefix in [
      "\u{200B}\u{3000}", "\u{200B}\u{A0}", "\u{2066}", "\u{202E}", "\u{AD}", "\u{FEFF}\u{3000}",
    ] {
    for marker in ["=", "+", "-", "@", "＝", "＋", "－", "＠"] {
      let note = prefix + marker + "1"
      let input = "name,email,note\n甲,a@e.invalid," + note
      let r = @src.clean_pipeline(input, "last")
      assert_eq(r.review_rows, 1)
      assert_eq(r.rows[0].values[2], note)
      assert_eq(r.rows[0].issues[0], "formula")
      assert_eq(@src.parse_csv(r.ledger_csv)[1][7], "[text] " + note)
      assert_eq(
        @src.clean_pipeline("name,email," + note, "first").error,
        "line 1 / invalid_header",
      )
    }
  }
}

///|
test "blank-looking names require review but interior joiners remain literal" {
  let v = "\u{2066}\u{200B}\u{3000}"
  let input = "name,email\n" +
    v +
    ",a@e.invalid\nA" +
    v +
    "B,a@e.invalid\nAB,a@e.invalid"
  let r = @src.clean_pipeline(input, "first")
  assert_eq(r.review_rows, 1)
  assert_eq(r.rows[0].issues[0], "missing:name")
  assert_eq(r.kept_rows, 2)
  assert_eq(r.rows[1].values[0], "A" + v + "B")
  assert_eq(
    @src.clean_pipeline("name,email," + v, "first").error,
    "line 1 / invalid_header",
  )
}

///|
test "ID check is opt-in and covers A A B regardless of survivor policy" {
  let text = "id,name,email\n001,A,a@e.invalid\n001,A,a@e.invalid\n001,B,a@e.invalid\n1,A,a@e.invalid"
  for keep in ["first", "last"] {
    let plain = @src.clean_pipeline(text, keep)
    assert_eq(plain.kept_rows, 3)
    assert_eq(plain.duplicate_rows, 1)
    let r = @src.clean_roster(text, keep, check_ids=true)
    assert_eq(r.review_rows, 3)
    assert_eq(r.kept_rows, 1)
    assert_eq(r.duplicate_rows, 0)
    for i in 0..<3 {
      assert_eq(r.rows[i].issues.join(","), "id_conflict")
      assert_eq(r.rows[i].retained_line, 0)
    }
    assert_eq(r.rows[3].values[0], "1")
    assert_eq(r.rows[3].retained_line, 5)
  }
}

///|
test "invalid variant quarantines the entire ID, missing IDs do not form a group" {
  let text = "姓名,邮箱,备注,报名号\n甲,a@e.invalid,x,01\n甲,broken,=1,01\n乙,a@e.invalid,y,\n乙,a@e.invalid,z\n甲,a@e.invalid,x,02\n甲,a@e.invalid,x,02"
  let r = @src.clean_roster(text, "last", check_ids=true)
  assert_eq(r.review_rows, 4)
  assert_eq(r.rows[0].issues.join(","), "id_conflict")
  assert_eq(r.rows[1].issues.join(","), "bad_email,formula,id_conflict")
  assert_eq(r.rows[2].issues.join(","), "missing:id")
  assert_eq(r.rows[3].issues.join(","), "width,missing:id")
  assert_eq(r.rows[4].retained_line, 7)
  assert_eq(r.kept_rows, 1)
  assert_eq(r.duplicate_rows, 1)
}

///|
test "ID mode treats extra fields as meaningful and refuses a missing ID header" {
  let no = @src.clean_roster(@src.demo_csv(), "first", check_ids=true)
  assert_eq(no.error, "line 1 / id_header")
  assert_eq(no.ledger_csv, "")
  let text = "name,email,member_id,note\n甲,a@e.invalid,01,x\n甲,a@e.invalid,01,x "
  let r = @src.clean_roster(text, "last", check_ids=true)
  assert_eq(r.review_rows, 2)
  assert_eq(r.kept_rows, 0)
  let plain = @src.clean_pipeline(text, "last")
  assert_true(
    r.verify_exports(plain.csv_out, plain.ledger_csv) is Some(("pass.csv", 2)),
  )
}
