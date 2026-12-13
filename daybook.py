"""Short-lived, locked local I/O. No entry text is passed on the command line."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import sys
import tempfile

home = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
agenda = home / "omarchy-daybook.json"
folder = home / "daybook"
limit = 16_000_000


def load(path):
    with path.open("rb") as source:
        content = source.read(limit + 1)
    if len(content) > limit:
        raise ValueError("Too large")
    return content


def atomic(path, data):
    if len(data) > limit:
        raise ValueError("Too large")
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as output:
        temp = Path(output.name)
        try:
            output.write(data)
            output.flush()
            os.fsync(output.fileno())
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)


def write(request):
    old = load(agenda) if agenda.exists() else b""
    if hashlib.md5(old).hexdigest() != request["expected"]:
        return "conflict"
    data = request["text"].encode()
    if old:
        for n in (2, 1):
            prev = folder / f"previous-{n}.json"
            if prev.exists():
                os.replace(prev, folder / f"previous-{n+1}.json")
        atomic(folder / "previous-1.json", old)
    atomic(agenda, data)
    return "saved"


def run(request):
    op = request["op"]
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (folder / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if op == "save":
            return write(request)
        if op == "backup":
            atomic(folder / "backup.json", load(agenda))
            return "backed"
        if op in ("restore", "previous"):
            return load(folder / ("backup.json" if op == "restore" else "previous-1.json")).decode()
    raise ValueError("Unknown operation")


if __name__ == "__main__":
    os.umask(0o077)
    try:
        print(run(json.loads(sys.stdin.readline())))
    except (ValueError, KeyError, OSError):
        sys.exit(1)
