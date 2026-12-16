import hashlib
import json
import pathlib
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parent.parent
lock_path = root / ".agents/house-rules.lock.json"
copies = {
    ".agents/house-rules.md": "house-rules.md",
    ".agents/hooks/format-on-edit.sh": "project/hooks/format-on-edit.sh",
    ".agents/hooks/guard-bash.sh": "project/hooks/guard-bash.sh",
    ".agents/hooks/post-compact.sh": "project/hooks/post-compact.sh",
}


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.exists() else "missing"


def sync(capo):
    for rel, source in copies.items():
        (root / rel).write_bytes((capo / source).read_bytes())
    commit = subprocess.run(["git", "-C", str(capo), "rev-parse", "HEAD"], capture_output=True, text=True, check=True).stdout.strip()
    lock = {"source": "github.com/MRdevX/capo", "commit": commit, "files": {rel: sha256(root / rel) for rel in copies}}
    lock_path.write_text(json.dumps(lock, indent=2) + "\n")
    print(f"house rules: copied {len(copies)} files from capo {commit[:7]}")


def check():
    lock = json.loads(lock_path.read_text())
    drifted = [rel for rel, expected in lock["files"].items() if sha256(root / rel) != expected]
    if drifted:
        print("house rules drifted from .agents/house-rules.lock.json; edit capo and run `make house-rules-sync`:")
        for rel in drifted:
            print(f"  {rel}")
        sys.exit(1)
    print(f"house rules: {len(lock['files'])} copied files match the lock")


if len(sys.argv) == 3 and sys.argv[1] == "--sync":
    sync(pathlib.Path(sys.argv[2]).expanduser())
else:
    check()
