///|
/// Only column names are canonicalised. The original header and values survive.
fn role(s : String) -> String {
  match normalize(s) {
    "姓名" | "名字" | "name" | "full_name" => "name"
    "电话"
    | "手机号"
    | "手机"
    | "手机号码"
    | "phone"
    | "mobile"
    | "tel" => "phone"
    "邮箱" | "电子邮件" | "电子邮箱" | "email" | "e-mail" => "email"
    "编号" | "会员编号" | "报名号" | "member_id" | "id" => "id"
    other => other
  }
}

///|
/// Deliberately limited ASCII mailbox syntax, not a deliverability test.
fn mailbox(value : String) -> Bool {
  if value.length() > 254 {
    return false
  }
  let parts = value.split("@").to_array()
  if parts.length() != 2 {
    return false
  }
  let account = parts[0].to_owned()
  if account == "" ||
    account.length() > 64 ||
    account.has_prefix(".") ||
    account.has_suffix(".") ||
    account.contains("..") {
    return false
  }
  for c in account {
    if !(letter_digit(c) || "._%+-".contains_char(c)) {
      return false
    }
  }
  let labels = parts[1].to_owned().split(".").to_array()
  if labels.length() < 2 {
    return false
  }
  for label in labels {
    let t = label.to_owned()
    if t == "" || t.length() > 63 || t.has_prefix("-") || t.has_suffix("-") {
      return false
    }
    for c in t {
      if !(letter_digit(c) || c == '-') {
        return false
      }
    }
  }
  true
}

///|
fn letter_digit(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
}

///|
// Conservative prefix scan only. Never rewrite field values or identity keys.
// Whitespace may alternate with zero-width or bidi controls, so trim() alone
// is insufficient. This is a bounded policy, not Unicode name normalization.
fn ignorable_prefix(c : Char) -> Bool {
  c <= ' ' ||
  c.is_whitespace() ||
  c == '\u{7F}' ||
  c == '\u{AD}' ||
  c == '\u{61C}' ||
  c == '\u{FEFF}' ||
  (c >= '\u{200B}' && c <= '\u{200F}') ||
  (c >= '\u{202A}' && c <= '\u{202E}') ||
  (c >= '\u{2060}' && c <= '\u{206F}')
}

///|
fn only_ignored(s : String) -> Bool {
  for c in s {
    if !ignorable_prefix(c) {
      return false
    }
  }
  true
}

///|
fn spreadsheet_risk(value : String) -> Bool {
  for c in value {
    if ignorable_prefix(c) {
      continue
    }
    return "=+-@＝＋－＠".contains_char(c)
  }
  false
}

///|
fn inspect_record(
  row : Array[String],
  columns : Array[String],
  name : Int32,
  phone : Int32,
  email : Int32,
) -> Array[String] {
  let issues : Array[String] = []
  if row.length() != columns.length() {
    issues.push("width")
  }
  if only_ignored(cell(row, name)) {
    issues.push("missing:name")
  }
  let p = cell(row, phone).trim().to_owned()
  let e = cell(row, email).trim().to_owned()
  if p == "" && e == "" {
    issues.push("missing:contact")
  }
  if p != "" && !valid_phone(p) {
    issues.push("bad_phone")
  }
  if e != "" && !mailbox(e) {
    issues.push("bad_email")
  }
  if row.any(spreadsheet_risk) {
    issues.push("formula")
  }
  issues
}

///|
/// Length prefixes distinguish embedded delimiters and all empty fields.
fn record_key(row : Array[String]) -> String {
  let key = StringBuilder()
  for s in row {
    key.write_string(s.length().to_string())
    key.write_char(':')
    key.write_string(s)
  }
  key.to_string()
}
