///|
test "64 columns accepted, 65 rejected even when last is empty" {
  let header = StringBuilder()
  let row = StringBuilder()
  header.write_string("姓名,邮箱")
  row.write_string("甲,ok@example.invalid")
  for i in 0..<62 {
    header.write_string(",c\{i}")
    row.write_string(",")
  }
  let data = header.to_string() + "\n" + row.to_string()
  let r = @src.clean_pipeline(data, "first")
  assert_eq(r.kept_rows, 1)
  assert_eq(r.rows[0].values.length(), 64)
  let over = @src.clean_pipeline(data + ",", "first")
  assert_eq(over.error, "line 2 / column_limit")
  assert_eq(over.ledger_csv, "")
}

///|
test "10000 accepted, extra logical record rejects the entire batch" {
  let file = StringBuilder()
  file.write_string("name,email\n")
  for _ in 0..<10000 {
    file.write_string("A,a@e.invalid\n")
  }
  let input = file.to_string()
  let r = @src.clean_pipeline(input, "last")
  assert_eq(r.kept_rows, 1)
  assert_eq(r.duplicate_rows, 9999)
  assert_eq(r.rows[0].retained_line, 10001)
  for suffix in ["B,b@e.invalid", "B,b@e.invalid\r\n"] {
    let over = @src.clean_pipeline(input + suffix, "first")
    assert_eq(over.error, "line 10002 / row_limit")
    assert_true(over.rows.is_empty())
    assert_eq(over.csv_out, "")
  }
}

///|
test "preserve CR, LF, doubled quotes and supplementary characters" {
  let input = "姓名,邮箱,备注\r\n𠮷,ok@e.invalid,\"a\rb\nc\r\nd\"\"e\"\r乙,b@e.invalid,0001"
  let r = @src.clean_pipeline(input, "first")
  assert_eq(r.rows[0].values[0], "𠮷")
  assert_eq(r.rows[1].line, 6)
  let saved = @src.parse_csv(r.csv_out)
  assert_eq(saved[1][3], "a\rb\nc\r\nd\"e")
  assert_eq(saved[2][3], "0001")
}

///|
test "a later review cannot displace the winner or change the next call" {
  let a = "name,phone,id\nA,13800000000,0001\nA,13800000000,0001\nA,,0001"
  let last = @src.clean_pipeline(a, "last")
  assert_eq(last.rows[0].retained_line, 3)
  assert_eq(last.rows[2].status, "review")
  assert_eq(last.rows[2].retained_line, 0)
  assert_eq(last.anomalies[0], "row 4: missing:contact")
  let bad = @src.clean_pipeline(a, "other")
  assert_eq(bad.error, "line 1 / strategy")
  assert_true(bad.rows.is_empty())
  assert_eq(@src.clean_pipeline(a, "first").rows[1].retained_line, 2)
}

///|
test "invalid contact is reviewed even with a valid phone" {
  for
    address in [
      "a@b", "a@b..c", "a@-b.c", "a@b-.c", ".a@b.c", "a..x@b.c", "a b@b.c", "a@b.c@d",
    ] {
    let r = @src.clean_pipeline(
      "姓名,手机,邮箱\n甲,13800000000," + address,
      "first",
    )
    assert_eq(r.review_rows, 1)
    assert_eq(r.rows[0].issues[0], "bad_email")
  }
}

///|
test "header only is a valid zero-record ledger, no fallback to first column" {
  let r = @src.clean_pipeline("\u{FEFF}编号,姓名,邮箱\r\n", "first")
  assert_eq(r.error, "")
  assert_eq(r.input_rows, 0)
  assert_eq(@src.parse_csv(r.ledger_csv).length(), 1)
  assert_eq(
    @src.clean_pipeline("编号,邮箱\n甲,a@e.invalid", "first").error,
    "line 1 / name_header",
  )
}

///|
test "entire exported ledger is a source-order partition under both policies" {
  let text = "姓名,email,id,备注\n" +
    "甲,a@example.invalid,0001,\"A,\nB\"\n" +
    "甲,a@example.invalid,0002,\"A,\nB\"\n" +
    "甲,a@example.invalid,0001,\"A,\nB\"\n" +
    "乙,not-an-email,0003,复核\n" +
    "乙,not-an-email,0003,复核\n" +
    "甲,a@example.invalid,0001,\"A,\nB\"\n"
  let source = @src.parse_csv(text)
  let positions = ["2", "4", "6", "8", "9", "10"]
  for policy in ["first", "last"] {
    let r = @src.clean_pipeline(text, policy)
    let ledger = @src.parse_csv(r.ledger_csv)
    let passed = @src.parse_csv(r.csv_out)
    let winner = if policy == "first" { "2" } else { "10" }
    assert_eq(r.input_rows, 6)
    assert_eq(ledger.length(), source.length())
    assert_eq(passed.length(), 3)
    assert_eq(r.anomalies.length(), 2)
    assert_eq(r.duplicate_rows, 2)
    let mut next = 1
    for i, line in positions {
      let data = source[i + 1]
      let entry = ledger[i + 1]
      assert_eq(entry[0], line)
      assert_eq(entry[4], "4")
      for j, raw in data {
        assert_eq(entry[5 + j], raw)
      }
      if data[2] == "0003" {
        assert_eq(entry[1], "review")
        assert_eq(entry[2], "bad_email")
        assert_eq(entry[3], "")
      } else if data[2] == "0001" && line != winner {
        assert_eq(entry[1], "duplicate")
        assert_eq(entry[2], "")
        assert_eq(entry[3], winner)
      } else {
        assert_eq(entry[1], "pass")
        assert_eq(entry[3], line)
        assert_eq(passed[next][0], line)
        for j, raw in data {
          assert_eq(passed[next][1 + j], raw)
        }
        next += 1
      }
    }
    assert_eq(next, passed.length())
  }
}

///|
test "CSV export and audit isolation across sequential calls" {
  let original = @src.clean_pipeline(@src.demo_csv(), "first")
  let clean = original.csv_out
  let audit = original.audit.copy()
  original.rows[0].values[0] = "changed"
  original.audit[0] = "changed"
  let fresh = @src.clean_pipeline(@src.demo_csv(), "first")
  assert_eq(fresh.rows[0].values[0], "a")
  assert_eq(fresh.csv_out, clean)
  assert_eq(fresh.audit.length(), audit.length())
  for n, event in audit {
    assert_eq(fresh.audit[n], event)
  }
}

///|
test "input size is rejected before parsing or generating partial exports" {
  let r = @src.clean_pipeline(String::make(2097153, 'x'), "first")
  assert_eq(r.error, "line 1 / size")
  assert_eq(r.kept_rows, 0)
  assert_eq(r.ledger_csv, "")
  assert_eq(r.csv_out, "")
}

///|
test "all header aliases dispatch without changing exported spelling" {
  for name in ["Name", "姓名", "名字", "FULL_NAME"] {
    for
      mobile in [
        "phone", "TEL", "mobile", "电话", "手机", "手机号", "手机号码",
      ] {
      let heading = "编号," + name + "," + mobile
      let r = @src.clean_pipeline(heading + "\n001,甲,13800000000", "first")
      assert_eq(r.kept_rows, 1)
      assert_eq(r.header.join(","), heading)
      assert_eq(r.rows[0].values[0], "001")
    }
  }
  for address in ["email", "e-mail", "邮箱", "电子邮箱", "电子邮件"] {
    let r = @src.clean_pipeline(
      "姓名," + address + "\n甲,a@example.invalid",
      "first",
    )
    assert_eq(r.kept_rows, 1)
    assert_eq(r.header[1], address)
  }
}
