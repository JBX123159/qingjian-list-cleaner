///|
test "same reports are not enough: bind original values and roles" {
  let base = "id,name,email,note\n01,A,a@x.invalid,"
  let a = base + "old"
  let b = base + "new"
  let c = base + "different"
  let bound = @src.bind_snapshots(a, b)
  let r = bound.comparison
  assert_eq(r.error, "")
  let changes = "\u{FEFF}" + r.changes_csv
  let origins = "\u{FEFF}" + r.origins_csv
  let m = bound.manifest
  assert_true(m != "")
  assert_eq(@src.verify_bound(a, b, changes, origins, m), None)
  for (left, right) in [(a, c), (b, a), ("\u{FEFF}" + a, b), (a, b + "\n")] {
    assert_true(
      @src.reconcile(left, right).verify_exports(changes, origins) is None,
    )
    assert_eq(
      @src.verify_bound(left, right, changes, origins, m),
      Some("manifest"),
    )
  }
  assert_eq(
    @src.verify_bound(a, b, r.changes_csv, origins, m),
    Some("changes.csv"),
  )
  assert_eq(
    @src.verify_bound(a, b, changes, origins + "x", m),
    Some("origins.csv"),
  )
  assert_eq(
    @src.verify_bound(a, b, changes, origins, m + "\n"),
    Some("manifest"),
  )
  assert_eq(@src.verify_bound(a, b, changes, origins, ""), Some("manifest"))
  // No signature. A new, untrusted receipt can accompany different originals.
  let replaced = @src.bind_snapshots(a, c)
  assert_eq(@src.verify_bound(a, c, changes, origins, replaced.manifest), None)
}

///|
test "no receipt on failed reconciliation or failed source validation" {
  let a = "id,name,email\n1,A,a@x.invalid"
  let err = @src.bind_snapshots(a, "invalid")
  assert_true(err.comparison.error != "")
  assert_eq(err.manifest, "")
  assert_eq(@src.verify_bound(a, "invalid", "", "", ""), Some("source"))
}

///|
test "preserve UTF-8 composition, line endings, and astral characters" {
  let base = "id,name,email,note\r\n01,李,a@x.invalid,"
  let a = base + "😀"
  let b = base + "é"
  let c = base + "e\u{0301}"
  let x = @src.bind_snapshots(a, b)
  let y = @src.bind_snapshots(a, c)
  let z = @src.bind_snapshots(a, "id,name,email,note\n01,李,a@x.invalid,é")
  assert_true(x.manifest != "" && y.manifest != "" && z.manifest != "")
  assert_true(x.manifest != y.manifest && x.manifest != z.manifest)
  assert_eq(x.comparison.changes_csv, y.comparison.changes_csv)
  assert_eq(x.manifest, @src.bind_snapshots(a, b).manifest)
}

///|
/// Independently checked via Python hashlib on the four files (test_binding.py
/// uses the same fixture). Pin the actual cross-target v1 wire format.
test "v1 exact transcript including BOM, CRLF, astral and multibyte input" {
  let a = "\u{FEFF}id,name,email,note\r\n001,甲,a@e.invalid,old"
  let b = "id,name,email,note\r\n001,甲,a@e.invalid,😀é"
  let receipt = "qingjian-binding-v1 sha256\n" +
    "policy snapshot-v1 exact-id ambiguous-repeats before-first csv-utf8-bom\n" +
    "before 46 fb3a060dac23b34950ea702f7aba792cf08d2a1f2ff2312a3171e8042d984b22\n" +
    "after 46 14708e720cb09d3cb976215dbca560c8b1871aae41ca3e81f786e53a8b34efac\n" +
    "changes.csv 103 62a65dc4aafe404a4bf228ec35d95abd903f6304b6bf24be9e517644396e0ff0\n" +
    "origins.csv 89 a863b2f8a19e3fb75e3f510a9fa583c059bda4d40df8f8dc0e785ab4d90e76d9\n"
  let bound = @src.bind_snapshots(a, b)
  assert_eq(bound.manifest, receipt)
  let changes = "\u{FEFF}" + bound.comparison.changes_csv
  let origins = "\u{FEFF}" + bound.comparison.origins_csv
  guard @src.checked_snapshot(a, b, changes, origins, receipt) is Ok(r) else {
    abort("valid transcript rejected")
  }
  assert_eq(r.changed, 1)
  assert_eq(r.groups[0].before_lines, [2])
  assert_eq(r.groups[0].changed_columns, [4])
  assert_true(
    @src.checked_snapshot(b, a, changes, origins, receipt) is Err("manifest"),
  )
}
