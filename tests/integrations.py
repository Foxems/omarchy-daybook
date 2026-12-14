import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from unittest.mock import patch

repo = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(repo))
import calendar_tools
import daybook

if Path(sys.prefix) != calendar_tools.environment:
    with tempfile.TemporaryDirectory() as tmp:
        env = dict(os.environ, XDG_DATA_HOME=tmp, UV_OFFLINE="1")
        subprocess.run(
            ["python3", "-I", repo / "calendar_tools.py", "setup"], env=env, check=True
        )
        python = next(Path(tmp).glob("daybook/calendar-tools/*/bin/python"))
        # A changed lock must not reuse the existing environment. Bad hashes
        # must fail even when all the wheels are already in the local cache.
        script = shutil.copy(repo / "calendar_tools.py", tmp)
        lock = (repo / "calendar.lock").read_text()
        (Path(tmp) / "calendar.lock").write_text(
            re.sub(r"sha256:[0-9a-f]{64}", "sha256:" + "0" * 64, lock)
        )
        rejected = subprocess.run(
            ["python3", "-I", script, "setup"],
            env=env,
            capture_output=True,
            check=False,
        )
        assert rejected.returncode and b"hash mismatch" in rejected.stderr.lower()
        missing = subprocess.run(["python3", "-I", script, "run"], env=env, check=False)
        assert missing.returncode == 2
        subprocess.run([python, "-I", "-B", __file__], env=env, check=True)
    sys.exit(0)

import exchange

with tempfile.TemporaryDirectory() as tmp:
    folder = Path(tmp)
    daybook.agenda = folder / "test.json"
    daybook.folder = folder
    daybook.alerts = folder / "alerts"
    item = {
        "id": "abc",
        "day": "2026-12-14",
        "time": "09:30",
        "end": "10:45",
        "done": False,
        "title": '<img src="https://example.invalid"> & tea',
        "category": "work",
        "notes": "Žluťoučký, test",
        "repeat": "week",
        "interval": 2,
        "until": "2027-02-01",
        "skip": ["2026-12-28"],
        "remind": 10,
        "color": "#74a4cc",
        "location": "Praha, Karlín",
    }
    raw = json.dumps(
        {"version": 2, "items": [item], "prefs": {"private": False}}
    ).encode()
    daybook.agenda.write_bytes(raw)
    alarm = {
        "op": "alert",
        "batch": [{"key": "abc/2026-12-14/09:30/10"}],
        "expected": hashlib.md5(raw).hexdigest(),
        "labels": ["Alarm", "Done", "Later"],
    }
    with patch("subprocess.run") as send:
        daybook.run(alarm)
        daybook.run(alarm)
        assert send.call_count == 1
        args = send.call_args.args[0]
        assert args[4] == "09:30  ·  Alarm"
        for arg in args:
            assert all(
                text not in arg
                for text in ("tea", "example.invalid", item["notes"], item["location"])
            )
        token = args[-1]
        for change in ({"day": "2026-12-15"}, {"remind": 30}, {"until": "2026-12-13"}):
            moved = json.loads(raw)
            moved["items"][0].update(change)
            daybook.agenda.write_text(json.dumps(moved))
            assert daybook.run({"op": "action", "action": "done", "token": token}) == "stale"
            assert json.loads(daybook.agenda.read_bytes()) == moved
        daybook.agenda.write_bytes(raw)
        daybook.run({"op": "action", "action": "10", "token": token})
        daybook.run(alarm)
        assert send.call_count == 1
        history = json.loads(daybook.alerts.read_bytes())
        next(iter(history.values()))["snooze"] = 1
        daybook.alerts.write_text(json.dumps(history))
        daybook.run(alarm)
        assert send.call_count == 2
        daybook.run(
            {"op": "action", "action": "done", "token": send.call_args.args[0][-1]}
        )
        series, done = json.loads(daybook.agenda.read_bytes())["items"]
        assert done["done"] and not series["done"] and done["day"] in series["skip"]

    ics = exchange.export([item])
    (folder / "inbox.ics").write_bytes(ics)
    new = exchange.merge([], folder, False)
    for key in set(item) - {"id", "remind"}:
        assert new[0][key] == item[key], key
    assert len(exchange.merge(new, folder, False)) == 1
    inbox = folder / "inbox.ics"
    early = ics.replace(b"UNTIL=20270201T093000", b"UNTIL=20270201T080000")
    inbox.write_bytes(early)
    assert exchange.merge([], folder, False)[0]["until"] == "2027-01-31"
    for exception in (
        b"RDATE:20261216T093000",
        b"RECURRENCE-ID:20261214T093000\r\nSTATUS:CANCELLED",
    ):
        inbox.write_bytes(ics.replace(b"END:VEVENT", exception + b"\r\nEND:VEVENT"))
        try:
            exchange.merge([], folder, False)
        except ValueError as error:
            assert "recurrence exception" in str(error)
        else:
            raise AssertionError("Unsupported recurrence silently discarded")
    inbox.write_bytes(ics)
    (folder / "sources").mkdir()
    (folder / "sources/work.ics").write_bytes(ics)
    combined = exchange.merge(new, folder, True)
    assert len(combined) == 2 and combined[-1]["external"]
    (folder / "sources/work.ics").write_bytes(
        exchange.export([dict(item, title="Moved")])
    )
    assert exchange.merge(combined, folder, True)[-1]["title"] == "Moved"
    # A real vdirsyncer pair, with a temporary filesystem in place of a server.
    remote = folder / "remote"
    remote.mkdir()
    (remote / "one.ics").write_bytes(ics)
    config = folder / "daybook/vdirsyncer"
    config.parent.mkdir()
    config.write_text(f'''[general]
status_path = "{folder}/status/"
[pair daybook]
a = "origin"
b = "local"
collections = null
[storage origin]
type = "filesystem"
path = "{remote}/"
fileext = ".ics"
read_only = true
[storage local]
type = "filesystem"
path = "{folder}/sources/mirror/"
fileext = ".ics"
''')
    (folder / "sources/mirror").mkdir()
    with patch.object(calendar_tools, "config", config):
        subprocess.run(
            calendar_tools.provider("discover"), check=True, stdin=subprocess.DEVNULL
        )
        result = json.loads(
            daybook.run({"op": "sync", "snapshot": json.dumps({"items": []})})
        )
        assert len(result["items"]) == 2
    print("Notifications, snooze, done, ICS and source refresh passed")
