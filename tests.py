import sys; sys.path.insert(0,"src")
from cleaner import dedup, anomalies
assert len(dedup([{"name":"a"},{"name":"a"},{"name":"b"}],["name"]))==2
assert anomalies([{"name":"","phone":"123"}],["name"])[0]["issues"]
print("ok")
