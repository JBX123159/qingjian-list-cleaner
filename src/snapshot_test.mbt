///|
test "snapshot comparison aligns roles and preserves leading-zero IDs" {
  let before = "编号,姓名,邮箱,备注\n0001,A,a@example.invalid,old\n0002,B,b@example.invalid,same\n0003,C,c@example.invalid,left"
  let after = "备注,Email,ID,Name\nsame,b@example.invalid,0002,B\nnew,a@example.invalid,0001,A\nnew,d@example.invalid,0004,D"
  let r = @src.reconcile(before, after)
  assert_eq(r.error, "")
  assert_eq(r.before_rows, 3)
  assert_eq(r.after_rows, 3)
  assert_eq(r.changed, 1)
  assert_eq(r.unchanged, 1)
  assert_eq(r.removed, 1)
  assert_eq(r.added, 1)
  assert_eq(r.ambiguous, 0)
  assert_eq(r.groups[0].id, "0001")
  assert_eq(r.groups[0].changed_columns, [4])
  assert_eq(r.groups[0].before_lines, [2])
  assert_eq(r.groups[0].after_lines, [3])
  assert_true(r.changes_csv.contains("ID:0001"))
  assert_true(!r.changes_csv.contains("a@example.invalid"))
  assert_true(!r.origins_csv.contains("a@example.invalid"))
}

///|
test "duplicate identical IDs and rows without IDs are ambiguous" {
  let before = "id,name,email\n0001,A,a@example.invalid\n0001,A,a@example.invalid\n,B,b@example.invalid\nmissing:1,C,c@example.invalid"
  let after = "id,name,email\n0001,A,a@example.invalid\n,B,b@example.invalid\nmissing:1,C,c@example.invalid"
  let r = @src.reconcile(before, after)
  assert_eq(r.error, "")
  assert_eq(r.ambiguous, 3)
  assert_eq(r.unchanged, 1)
  assert_eq(r.groups[0].before_lines, [2, 3])
  assert_eq(r.groups[0].after_lines, [2])
  assert_eq(r.groups[0].status, "ambiguous")
  assert_true(r.groups[0].reasons.contains("multiple_before"))
  assert_eq(r.groups[2].status, "unchanged")
  assert_eq(r.groups[3].id, "")
}

///|
test "invalid records are never classified as a certain change" {
  let before = "id,name,email,note\n0001,A,a@example.invalid,ok"
  let after = "id,name,email,note\n0001,A,a@example.invalid,=1+2\n0002,B,not-email,ok"
  let r = @src.reconcile(before, after)
  assert_eq(r.error, "")
  assert_eq(r.ambiguous, 2)
  assert_eq(r.changed, 0)
  assert_eq(r.added, 0)
  assert_true(!r.changes_csv.contains("=1+2"))
  assert_true(!r.origins_csv.contains("not-email"))
}

///|
test "snapshot schema mismatch and lexical errors never produce reports" {
  let before = "id,name,email\n0001,A,a@example.invalid"
  for
    after in [
      "id,name,email,note\n0001,A,a@example.invalid,extra", "id,name,email\n0001,A,\"missing",
      "name,email\nA,a@example.invalid",
    ] {
    let r = @src.reconcile(before, after)
    assert_true(r.error != "")
    assert_eq(r.changes_csv, "")
    assert_eq(r.origins_csv, "")
    assert_eq(r.groups.length(), 0)
  }
}

///|
test "snapshot multiline input uses physical row provenance and deterministic verification" {
  let before = "id,name,email,note\n0001,A,a@example.invalid,\"line1\nline2\"\n0002,B,b@example.invalid,ok"
  let after = "id,name,email,note\n0002,B,b@example.invalid,ok\n0001,A,a@example.invalid,\"line1\nline2\""
  let r = @src.reconcile(before, after)
  assert_eq(r.error, "")
  assert_eq(r.unchanged, 2)
  assert_eq(r.groups[1].before_lines, [4])
  assert_eq(r.groups[1].after_lines, [2])
  assert_eq(@src.parse_csv(r.origins_csv).length(), 5)
  assert_true(r.verify_exports(r.changes_csv, r.origins_csv) is None)
  assert_true(
    r.verify_exports(r.changes_csv + "extra", r.origins_csv)
    is Some(("changes.csv", _)),
  )
  assert_true(
    r.verify_exports(r.changes_csv, "bad") is Some(("origins.csv", 1)),
  )
}
