import hashlib
import json
import pathlib
import sys

root = pathlib.Path(__file__).resolve().parent.parent
lock = json.loads((root / ".agents/house-rules.lock.json").read_text())
drifted = []
for rel, expected in lock["files"].items():
    path = root / rel
    actual = hashlib.sha256(path.read_bytes()).hexdigest() if path.exists() else "missing"
    if actual != expected:
        drifted.append(rel)
if drifted:
    print("house rules drifted from .agents/house-rules.lock.json; edit the source repo and run `make house-rules-sync`:")
    for rel in drifted:
        print(f"  {rel}")
    sys.exit(1)
print(f"house rules: {len(lock['files'])} vendored files match the lock")
