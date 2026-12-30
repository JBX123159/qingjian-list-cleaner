///|
/// A local comparison plus its canonical v1 receipt. Store the receipt
/// independently. Anyone can issue a receipt for a different set of inputs.
#derive(ToJson)
pub struct BoundComparison {
  comparison : Comparison
  manifest : String
}

///|
fn digest(bytes : Bytes) -> String {
  @hex.encode(@sha256.sum256(bytes))
}

///|
/// Byte counts, role names and SHA-256 over the actual file contents.
/// The header fixes serialization. The policy fixes algorithm semantics.
/// Incompatible changes require a new version and verifier.
fn entry(role : String, bytes : Bytes) -> String {
  "\{role} \{bytes.length()} \{digest(bytes)}\n"
}

///|
fn binding_error(reason : String) -> BoundComparison {
  { comparison: failed_comparison(reason), manifest: "", }
}

///|
/// Validate UTF-16 before Core encoding (FFI can supply lone surrogates). Preserve initial U+FEFF, all whitespace, line
/// endings and Unicode composition. Never repair invalid code units.
fn source_bytes(text : String) -> Bytes? {
  if text.length() > 2097152 {
    return None
  }
  let mut pending = false
  for i in 0..<text.length() {
    let unit = text[i]
    if pending != unit.is_trailing_surrogate() {
      return None
    }
    pending = unit.is_leading_surrogate()
  }
  if pending {
    return None
  }
  let bytes = @utf8.encode(text)
  if bytes.length() > 2097152 {
    None
  } else {
    Some(bytes)
  }
}

///|
/// Supply the exact, strictly decoded UTF-8 files, preserving BOM if present.
/// Only success returns a nonempty manifest. Write the manifest as UTF-8
/// without BOM or newline translation. Both CSV files include one UTF-8 BOM.
pub fn bind_snapshots(before : String, after : String) -> BoundComparison {
  guard source_bytes(before) is Some(old) else {
    return binding_error("before / invalid_utf8_or_size")
  }
  guard source_bytes(after) is Some(current) else {
    return binding_error("after / invalid_utf8_or_size")
  }
  let comparison = reconcile(before, after)
  if comparison.error != "" {
    return { comparison, manifest: "", }
  }
  let manifest = "qingjian-binding-v1 sha256\n" +
    "policy snapshot-v1 exact-id ambiguous-repeats before-first csv-utf8-bom\n" +
    entry("before", old) +
    entry("after", current) +
    entry("changes.csv", @utf8.encode(comparison.changes_csv, bom=true)) +
    entry("origins.csv", @utf8.encode(comparison.origins_csv, bom=true))
  { comparison, manifest, }
}

///|
/// Recompute from both originals. Require byte-exact reports INCLUDING
/// their BOMs, then compare the entire receipt to a separately trusted copy.
/// No fields, paths or digest fragments are returned in a failure.
/// On success use the returned comparison for decisions. On failure
/// no actionable rows escape. Do not re-open file paths after checking.
pub fn checked_snapshot(
  before : String,
  after : String,
  changes : String,
  origins : String,
  trusted : String,
) -> Result[Comparison, String] {
  let bound = bind_snapshots(before, after)
  let r = bound.comparison
  if r.error != "" || bound.manifest == "" {
    return Err("source")
  }
  if changes != "\u{FEFF}" + r.changes_csv {
    return Err("changes.csv")
  }
  if origins != "\u{FEFF}" + r.origins_csv {
    return Err("origins.csv")
  }
  if bound.manifest != trusted {
    return Err("manifest")
  }
  Ok(r)
}

///|
/// A convenience check for callers that only need an error code. None
/// denotes consistency with the supplied receipt, not authentication.
pub fn verify_bound(
  before : String,
  after : String,
  changes : String,
  origins : String,
  trusted : String,
) -> String? {
  match checked_snapshot(before, after, changes, origins, trusted) {
    Ok(_) => None
    Err(code) => Some(code)
  }
}
