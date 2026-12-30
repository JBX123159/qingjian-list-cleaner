///|
/// A quoted newline spans lines 2 and 3. Only the records starting on
/// physical lines 2 and 6 match in every field. No network or real roster.
fn main {
  let input = "姓名,邮箱,编号,备注\n同名,a@example.invalid,0001,\"分组,\n甲\"\n同名,a@example.invalid,0002,乙\n,,0003,待确认\n同名,a@example.invalid,0001,\"分组,\n甲\""
  for strategy in ["first", "last"] {
    let r = @lib.clean_pipeline(input, strategy)
    if r.error != "" {
      abort(r.error)
    }
    println(
      "\{strategy} input=\{r.input_rows} pass=\{r.kept_rows} review=\{r.review_rows} duplicate=\{r.duplicate_rows}",
    )
    for row in r.rows {
      let detail = if row.status == "review" {
        row.issues.join(",")
      } else {
        "retained=\{row.retained_line}"
      }
      println("line \{row.line} id=\{row.values[2]} \{row.status} \{detail}")
    }
  }
}
