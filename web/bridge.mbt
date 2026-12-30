///|
#export_name("runQingjian")
pub fn run(text : String, strategy : String, check_ids : Bool) -> String {
  ToJson::to_json(@lib.clean_roster(text, strategy, check_ids~)).stringify()
}

///|
#export_name("compareQingjian")
pub fn compare(before : String, after : String) -> String {
  ToJson::to_json(@lib.reconcile(before, after)).stringify()
}

///|
#export_name("bindQingjian")
pub fn bind(before : String, after : String) -> String {
  ToJson::to_json(@lib.bind_snapshots(before, after)).stringify()
}

///|
#export_name("verifyQingjian")
pub fn verify(
  before : String,
  after : String,
  changes : String,
  origins : String,
  trusted : String,
) -> String {
  @lib.verify_bound(before, after, changes, origins, trusted).unwrap_or("")
}
