import hashlib
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import daybook
import exchange

with tempfile.TemporaryDirectory() as tmp:
    folder = Path(tmp)
    daybook.agenda = folder / "test.json"
    daybook.folder = folder
    daybook.alerts = folder / "alerts"
    item = dict(
        id="abc",
        day="2026-12-14",
        time="09:30",
        end="10:45",
        done=False,
        title='<img src="https://example.invalid"> & tea',
        category="work",
        notes="Žluťoučký, test",
        repeat="week",
        interval=2,
        until="2027-02-01",
        skip=["2026-12-28"],
        remind=10,
        color="#74a4cc",
        location="Praha, Karlín",
    )
    raw = json.dumps(dict(version=2, items=[item], prefs={"private": False})).encode()
    daybook.agenda.write_bytes(raw)
    alarm = {
        "op": "alert",
        "batch": [dict(key="abc/2026-12-14/09:30/10")],
        "expected": hashlib.md5(raw).hexdigest(),
        "labels": ["Alarm", "Done", "Later"],
    }
    with patch("subprocess.run") as send:
        daybook.run(alarm)
        daybook.run(alarm)
        assert send.call_count == 1
        args = send.call_args.args[0]
        assert "<" not in args[4] and "tea" in args[4]
        token = args[-1]
        daybook.run(dict(op="action", action="10", token=token))
        daybook.run(alarm)
        assert send.call_count == 1
        history = json.loads(daybook.alerts.read_bytes())
        next(iter(history.values()))["snooze"] = 1
        daybook.alerts.write_text(json.dumps(history))
        daybook.run(alarm)
        assert send.call_count == 2
        daybook.run(dict(op="action", action="done", token=send.call_args.args[0][-1]))
        series, done = json.loads(daybook.agenda.read_bytes())["items"]
        assert done["done"] and not series["done"] and done["day"] in series["skip"]

    ics = exchange.export([item])
    (folder / "inbox.ics").write_bytes(ics)
    new = exchange.merge([], folder, False)
    for key in set(item) - {"id", "remind"}:
        assert new[0][key] == item[key], key
    assert len(exchange.merge(new, folder, False)) == 1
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
    subprocess.run(
        [
            "uv",
            "run",
            "--offline",
            "--no-project",
            "--with",
            "vdirsyncer[google]==0.21.0",
            "vdirsyncer",
            "-c",
            str(config),
            "discover",
            "daybook",
        ],
        check=True,
        stdin=subprocess.DEVNULL,
    )
    with patch.dict(os.environ, XDG_CONFIG_HOME=tmp):
        result = json.loads(
            daybook.run(dict(op="sync", snapshot=json.dumps(dict(items=[]))))
        )
        assert len(result["items"]) == 2
    print("Notifications, snooze, done, ICS and source refresh passed")
