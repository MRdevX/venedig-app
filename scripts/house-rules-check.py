import hashlib
import json
import pathlib
import sys

root = pathlib.Path(__file__).resolve().parent.parent
lock_path = root / ".agents/house-rules.lock.json"


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.exists() else "missing"


def check():
    lock = json.loads(lock_path.read_text())
    drifted = [rel for rel, expected in lock["files"].items() if sha256(root / rel) != expected]
    if drifted:
        print("house rules drifted from .agents/house-rules.lock.json; edit capo and run `make house-rules-sync`:")
        for rel in drifted:
            print(f"  {rel}")
        sys.exit(1)
    print(f"house rules: {len(lock['files'])} copied files match the lock")


check()
