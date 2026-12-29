// Qingjian core (MoonBit): dedup key normalization
pub fn normalize(s : String) -> String { s.trim().to_lower() }
pub fn is_duplicate(a : String, b : String) -> Bool { normalize(a) == normalize(b) }
