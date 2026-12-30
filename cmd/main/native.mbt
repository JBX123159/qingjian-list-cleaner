///|
const SOURCE_LIMIT = 2097152

///|
const EXPORT_LIMIT = 16777216

///|
priv suberror InputError {
  TooLarge
  NotRegular
  NotUtf8
}

///|
/// Never trust the initial file size or assume a pipe arrives in one chunk.
async fn limited(reader : &@io.BinaryReader, limit : Int32) -> String {
  let data = @buffer.Buffer()
  while reader.read() is Some(chunk) {
    if chunk.length() > limit - data.length() {
      raise TooLarge
    }
    data.write_bytesview(chunk)
  }
  @utf8.decode(data.to_bytes(), ignore_bom=false) catch {
    _ => raise NotUtf8
  }
}

///|
async fn read_file(path : String, limit : Int32) -> String {
  guard @fs.kind(path, follow_symlink=false) is Regular else {
    raise NotRegular
  }
  let file = @fs.open(path, mode=ReadOnly)
  defer file.close()
  limited(file, limit)
}

///|
async fn save(
  dir : @fs.Directory,
  name : String,
  text : String,
  bom~ : Bool = true,
) -> Unit {
  let file = dir.open(
    name,
    mode=WriteOnly,
    create_mode=CreateNew,
    permission=0o600,
  )
  defer file.close()
  file.write(@utf8.encode(text, bom~))
  file.sync()
}

///|
/// The user supplies a NEW directory, never individual output paths.
/// Do not recursively delete anything on failure. A partial directory
/// after an I/O failure is untrusted until a separate verification succeeds.
async fn export_new(
  path : String,
  first : (String, String),
  second : (String, String),
) -> Unit {
  @fs.mkdir(path, permission=0o700, allow_existing=false)
  let dir = @fs.opendir(path)
  defer dir.close()
  save(dir, first.0, first.1)
  save(dir, second.0, second.1)
}

///|
fn stop(code : Int32, message : String) -> Unit {
  eprintln("qingjian: " + message)
  @env.exit(code)
}

///|
fn usage() -> Unit {
  println("Qingjian | UTF-8 CSV up to 2 MiB, 10000 records, 64 columns")
  println("  main                     built-in demo")
  println("  main clean INPUT NEW_DIR [--keep first|last] [--check-ids]")
  println("  main verify INPUT DIR    [--keep first|last] [--check-ids]")
  println("  main diff BEFORE AFTER NEW_DIR")
  println("  main verify-diff BEFORE AFTER DIR")
  println("  main bind-diff BEFORE AFTER NEW_DIR")
  println("  main verify-bound BEFORE AFTER DIR TRUSTED_MANIFEST")
  println(
    "bind-diff also writes binding.txt. Preserve it separately. Not a signature.",
  )
  println(
    "diff reads two regular files with ID columns. Writes changes.csv and origins.csv.",
  )
  println("INPUT is a regular file or - for stdin. Default: first.")
  println(
    "--check-ids requires ID, holds missing IDs and all rows under conflicting IDs.",
  )
  println("clean creates pass.csv + ledger.csv. verify only reads them.")
  println(
    "Exit: 0 OK, 2 usage, 3 input, 4 invalid CSV, 5 export I/O, 6 mismatch.",
  )
}

///|
/// Read both artifacts back from disk, including BOM and exact line endings.
async fn check_bound(
  old : String,
  current : String,
  dir : String,
  trusted : String,
) -> String? {
  let changes = read_file(dir + "/changes.csv", EXPORT_LIMIT)
  let origins = read_file(dir + "/origins.csv", EXPORT_LIMIT)
  @lib.verify_bound(old, current, changes, origins, trusted)
}

///|
/// Write the receipt last. A partial directory is never success.
async fn issue(
  old : String,
  current : String,
  path : String,
  bound : @lib.BoundComparison,
) -> Bool {
  @fs.mkdir(path, permission=0o700, allow_existing=false)
  let dir = @fs.opendir(path)
  defer dir.close()
  save(dir, "changes.csv", bound.comparison.changes_csv)
  save(dir, "origins.csv", bound.comparison.origins_csv)
  save(dir, "binding.txt", bound.manifest, bom=false)
  let receipt = read_file(path + "/binding.txt", 1024)
  receipt == bound.manifest && check_bound(old, current, path, receipt) is None
}

///|
/// Two named, regular files. No ambiguous reuse of one stdin stream.
/// Keep OS errors and customer values out of diagnostics.
async fn compare_files(
  action : String,
  before : String,
  after : String,
  dir : String,
  trusted? : String,
) -> Unit {
  for path in [before, after, dir] {
    if path == "" || path.has_prefix("-") {
      return stop(2, "diff expects two file paths and a directory")
    }
  }
  let old = read_file(before, SOURCE_LIMIT) catch {
    _ => return stop(3, "cannot read before file: expected UTF-8 up to 2 MiB")
  }
  let current = read_file(after, SOURCE_LIMIT) catch {
    _ => return stop(3, "cannot read after file: expected UTF-8 up to 2 MiB")
  }
  if trusted is Some(path) {
    if path == "" || path.has_prefix("-") {
      return stop(2, "expected trusted manifest path")
    }
    let receipt = read_file(path, 1024) catch {
      _ => return stop(5, "cannot read trusted manifest")
    }
    let result = check_bound(old, current, dir, receipt) catch {
      _ => return stop(5, "cannot read report files")
    }
    if result is Some(reason) {
      if reason == "source" {
        return stop(4, "invalid comparison inputs")
      }
      return stop(6, "mismatch " + reason)
    }
    return println(
      "verify-bound OK: originals, policy and both reports match supplied manifest",
    )
  }
  if action == "bind-diff" {
    let bound = @lib.bind_snapshots(old, current)
    if bound.comparison.error != "" || bound.manifest == "" {
      return stop(4, "invalid comparison inputs")
    }
    let ok = issue(old, current, dir, bound) catch { _ => false }
    if !ok {
      return stop(
        5, "cannot create and verify new output. Do not use partial results",
      )
    }
    return println(
      "bind-diff OK: preserve binding.txt separately from both reports",
    )
  }
  let r = @lib.reconcile(old, current)
  if r.error != "" {
    return stop(4, r.error)
  }
  if action == "diff" {
    export_new(
      dir,
      ("changes.csv", r.changes_csv),
      ("origins.csv", r.origins_csv),
    ) catch {
      _ =>
        return stop(5, "cannot create new output. Do not use partial results")
    }
  } else {
    let changes = read_file(dir + "/changes.csv", EXPORT_LIMIT) catch {
      _ => return stop(5, "cannot read changes.csv")
    }
    let origins = read_file(dir + "/origins.csv", EXPORT_LIMIT) catch {
      _ => return stop(5, "cannot read origins.csv")
    }
    if r.verify_exports(changes, origins) is Some((file, n)) {
      return stop(6, "mismatch \{file} at physical line \{n}")
    }
  }
  println(
    "\{action} before=\{r.before_rows} after=\{r.after_rows} groups=\{r.groups.length()} unchanged=\{r.unchanged} added=\{r.added} removed=\{r.removed} changed=\{r.changed} ambiguous=\{r.ambiguous}",
  )
}

///|
async fn main {
  let args = @env.args()[1:]
  guard !args.is_empty() else { return demo() }
  if args is ["--help"] || args is ["-h"] {
    return usage()
  }
  if args is ["verify-bound", before, after, directory, trusted] {
    return compare_files("verify-bound", before, after, directory, trusted~)
  }
  if args is [mode, before, after, directory] &&
    (mode == "diff" || mode == "verify-diff" || mode == "bind-diff") {
    return compare_files(mode, before, after, directory)
  }
  guard args is [action, source, dir, .. rest] else {
    return stop(2, "missing command or path. See --help")
  }
  guard (action == "clean" || action == "verify") &&
    dir != "" &&
    !dir.has_prefix("-") &&
    source != "" &&
    (source == "-" || !source.has_prefix("-")) else {
    return stop(2, "invalid command or path. See --help")
  }
  let mut keep = None
  let mut check_ids = false
  for flags = rest {
    match flags {
      [] => break
      ["--check-ids", .. more] if !check_ids => {
        check_ids = true
        continue more
      }
      ["--keep", policy, .. more] if keep is None &&
        (policy == "first" || policy == "last") => {
        keep = Some(policy)
        continue more
      }
      _ => return stop(2, "unknown, invalid or repeated flag. See --help")
    }
  }
  let strategy = keep.unwrap_or("first")
  let text = try {
    if source == "-" {
      limited(@stdio.stdin, SOURCE_LIMIT)
    } else {
      read_file(source, SOURCE_LIMIT)
    }
  } catch {
    TooLarge => return stop(3, "input exceeds 2 MiB")
    NotUtf8 => return stop(3, "expected strict UTF-8")
    NotRegular => return stop(3, "expected a regular input file")
    _ => return stop(3, "cannot read input")
  }
  let result = @lib.clean_roster(text, strategy, check_ids~)
  if result.error != "" {
    return stop(4, result.error)
  }
  if action == "clean" {
    export_new(
      dir,
      ("ledger.csv", result.ledger_csv),
      ("pass.csv", result.csv_out),
    ) catch {
      _ =>
        return stop(5, "cannot create new output. Do not use partial results")
    }
  } else {
    let passed = read_file(dir + "/pass.csv", EXPORT_LIMIT) catch {
      _ => return stop(5, "cannot read pass.csv")
    }
    let ledger = read_file(dir + "/ledger.csv", EXPORT_LIMIT) catch {
      _ => return stop(5, "cannot read ledger.csv")
    }
    if result.verify_exports(passed, ledger) is Some((file, line)) {
      return stop(6, "mismatch \{file} at physical line \{line}")
    }
  }
  let detail = if check_ids { " check_ids=on" } else { "" }
  println(
    "\{action} keep=\{strategy} input=\{result.input_rows} pass=\{result.kept_rows} review=\{result.review_rows} duplicate=\{result.duplicate_rows}\{detail}",
  )
}
