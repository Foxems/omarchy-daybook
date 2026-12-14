"""Short-lived, locked local I/O. No entry text is passed on the command line."""

import fcntl
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import time
import uuid
from pathlib import Path

home = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
agenda = home / "omarchy-daybook.json"
folder = home / "daybook"
alerts = Path(str(agenda) + ".alerts")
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
                os.replace(prev, folder / f"previous-{n + 1}.json")
        atomic(folder / "previous-1.json", old)
    atomic(agenda, data)
    return "saved"


def schedule(item):
    # The occurrence key alone cannot tell whether its series has moved.
    return [item.get(k) for k in ("day", "repeat", "interval", "until")]


def notify(request):
    history = json.loads(load(alerts)) if alerts.exists() else {}
    now = int(time.time() * 1000)
    raw = load(agenda)
    data = json.loads(raw)
    records = {i["id"]: i for i in data["items"]}
    if request["op"] == "alert":
        if hashlib.md5(raw).hexdigest() != request["expected"]:
            return "conflict"
        heading, done, later = request["labels"]
        for alarm in request["batch"]:
            key = alarm["key"]
            previous = history.get(key)
            if previous and (not previous.get("snooze") or previous["snooze"] > now):
                continue
            ident, day, clock, _lead = key.split("/")
            item = records[ident]
            if item["done"] or day in item.get("skip", []):
                continue
            # Notification arguments are process-visible, even with clock privacy off.
            body = clock + "  ·  " + heading
            token = uuid.uuid4().hex
            args = [
                "omarchy-notification-send",
                "--app-name",
                "Daybook",
                "Daybook",
                body,
            ]
            delay = data.get("prefs", {}).get("snooze", 10)
            if delay not in (5, 10, 15, 30):
                delay = 10
            for label, action in ((f"{later} {delay}m", str(delay)), (done, "done")):
                args.extend(
                    [
                        "--action",
                        label,
                        sys.executable,
                        "-B",
                        str(Path(__file__).resolve()),
                        action,
                        token,
                    ]
                )
            subprocess.run(args, check=True, timeout=5)
            history = {
                k: v for k, v in history.items() if v["sent"] >= now - 10 * 86400000
            }
            history[key] = {"sent": now, "token": token, "schedule": schedule(item)}
            atomic(alerts, json.dumps(history).encode())
    else:
        for key, record in history.items():
            if record.get("token") != request["token"]:
                continue
            ident, day, clock, lead = key.split("/")
            item = records.get(ident)
            if (
                not item
                or item["done"]
                or day in item.get("skip", [])
                or item["time"] != clock
                or str(item.get("remind")) != lead
                or record.get("schedule") != schedule(item)
            ):
                return "stale"
            record.pop("token")
            if request["action"] == "done":
                if item.get("repeat"):
                    if len(records) >= 5000 or len(item.get("skip", [])) >= 5000:
                        return "full"
                    item.setdefault("skip", []).append(day)
                    copy = {
                        k: v
                        for k, v in item.items()
                        if k not in ("repeat", "skip", "interval", "until")
                    }
                    item = dict(copy, id=uuid.uuid4().hex, day=day)
                    data["items"].append(item)
                item["done"] = True
                write(
                    {
                        "expected": hashlib.md5(raw).hexdigest(),
                        "text": json.dumps(data) + "\n",
                    }
                )
            elif request["action"] in ("5", "10", "15", "30"):
                record["snooze"] = now + int(request["action"]) * 60000
            atomic(alerts, json.dumps(history).encode())
            break
    return "ok"


def run(request):
    op = request["op"]
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    if op == "folder":
        (folder / "sources").mkdir(exist_ok=True)
        subprocess.run(
            ["xdg-open", str(folder)], check=True, timeout=10, stdout=subprocess.DEVNULL
        )
        return "ok"
    if op in ("export", "import", "sync"):
        import calendar_tools

        if Path(sys.prefix) != calendar_tools.environment:
            return "missingLib"
        try:
            import exchange
        except ImportError:
            return "missingLib"
        data = json.loads(request["snapshot"])
        if op == "export":
            atomic(folder / "daybook.ics", exchange.export(data["items"]))
            return "exported"
        if op == "sync" and calendar_tools.config.is_file():
            # Only an explicitly configured, previously discovered Daybook pair.
            subprocess.run(
                calendar_tools.provider("sync"),
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=20,
                check=True,
            )
        data["items"] = exchange.merge(data["items"], folder, op == "sync")
        return json.dumps(data)
    with (folder / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if op in ("alert", "action"):
            return notify(request)
        if op == "save":
            return write(request)
        if op == "backup":
            atomic(folder / "backup.json", load(agenda))
            return "backed"
        if op in ("restore", "previous"):
            return load(
                folder / ("backup.json" if op == "restore" else "previous-1.json")
            ).decode()
    raise ValueError("Unknown operation")


if __name__ == "__main__":
    os.umask(0o077)
    try:
        request = (
            {"op": "action", "action": sys.argv[1], "token": sys.argv[2]}
            if len(sys.argv) == 3
            else json.loads(sys.stdin.readline())
        )
        print(run(request))
    except (ValueError, KeyError, OSError, subprocess.SubprocessError):
        sys.exit(1)
