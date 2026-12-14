import hashlib
import json
import os
import subprocess
import tempfile
from pathlib import Path

script = Path(__file__).resolve().parents[1] / "daybook.py"


def run(op, old="", text=""):
    request = {
        "op": op,
        "expected": hashlib.md5(old.encode()).hexdigest(),
        "text": text,
    }
    return subprocess.check_output(
        ["python3", "-B", script],
        input=json.dumps(request),
        text=True,
        env=dict(os.environ, XDG_DATA_HOME=tmp),
    ).strip()


with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp) / "omarchy-daybook.json"
    original = '{"version":1,"items":[]}'
    path.write_text(original)
    assert run("backup") == "backed"
    old = original
    for n in range(6):
        new = json.dumps({"version": 2, "items": [], "prefs": {"n": n}})
        assert run("save", old, new) == "saved"
        assert run("previous") == old
        old = new
    assert run("save", original, "stale") == "conflict"
    assert path.read_text() == old
    assert run("restore") == original
    assert len(list(path.parent.glob("daybook/previous-*"))) == 3
    assert path.stat().st_mode & 0o777 == 0o600
    print("Storage passed")
