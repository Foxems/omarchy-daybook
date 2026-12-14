"""Bounded calendar conversion. The provider owns network access, never the shell."""

import hashlib
import re
from datetime import UTC, date, datetime, timedelta

from icalendar import Calendar, Event

rules = {
    "day": "DAILY",
    "week": "WEEKLY",
    "month": "MONTHLY",
    "year": "YEARLY",
    "weekday": "WEEKLY",
}
weekdays = ["MO", "TU", "WE", "TH", "FR"]


def stamp(day, clock):
    return (
        datetime.fromisoformat(day + "T" + clock) if clock else date.fromisoformat(day)
    )


def export(items):
    cal = Calendar()
    cal.add("prodid", "-//Foxems//Daybook//EN")
    cal.add("version", "2.0")
    for item in items:
        event = Event()
        event.add("uid", item["id"] + "@daybook")
        event.add("dtstamp", datetime.now(UTC))
        event.add("summary", item["title"])
        event.add("dtstart", stamp(item["day"], item["time"]))
        if item.get("end"):
            event.add("dtend", stamp(item["day"], item["end"]))
        if item.get("notes"):
            event.add("description", item["notes"])
        if item.get("location"):
            event.add("location", item["location"])
        if item.get("color"):
            event.add("x-daybook-color", item["color"])
        if item.get("category"):
            event.add("categories", [item["category"]])
        if item.get("priority"):
            event.add("priority", {"high": 1, "normal": 5, "low": 9}[item["priority"]])
        if item.get("done"):
            event.add("x-daybook-done", "TRUE")
        if item.get("repeat"):
            rule = {"freq": rules[item["repeat"]], "interval": item.get("interval", 1)}
            if item["repeat"] == "weekday":
                rule["byday"] = weekdays
            if item.get("until"):
                rule["until"] = stamp(item["until"], item["time"])
            event.add("rrule", rule)
            if item.get("skip"):
                event.add("exdate", [stamp(day, item["time"]) for day in item["skip"]])
        cal.add_component(event)
    return cal.to_ical()


def local(value):
    if isinstance(value, datetime) and value.tzinfo:
        return value.astimezone().replace(tzinfo=None)
    return value


def parse_event(event, source):
    start = local(event.decoded("dtstart"))
    timed = isinstance(start, datetime)
    uid = str(event["uid"])
    if not uid or len(uid) > 512:
        raise ValueError("Invalid event identifier")
    title = " ".join(str(event.get("summary", "")).split())
    if not title or len(title) > 180:
        raise ValueError("Invalid title")
    key = hashlib.sha256((source + "\n" + uid).encode()).hexdigest()[:32]
    item = {
        "id": "ics-" + key,
        "title": title,
        "day": start.isoformat()[:10],
        "time": start.strftime("%H:%M") if timed else "",
        "done": str(event.get("x-daybook-done")) == "TRUE",
    }
    if source:
        item["external"] = True
    if "dtend" in event or "duration" in event:
        end = (
            local(event.decoded("dtend"))
            if "dtend" in event
            else start + event.decoded("duration")
        )
        if timed:
            if end.date() != start.date() or end < start:
                raise ValueError("Multi-day event")
            if end > start:
                item["end"] = end.strftime("%H:%M")
        elif end != start + timedelta(days=1):
            raise ValueError("Multi-day event")
    if "description" in event:
        item["notes"] = " ".join(str(event["description"]).split())[:500]
    if "location" in event:
        item["location"] = " ".join(str(event["location"]).split())[:200]
    color = str(event.get("x-daybook-color", ""))
    if re.fullmatch(r"#[0-9a-fA-F]{6}", color):
        item["color"] = color
    if "categories" in event:
        cats = event["categories"]
        name = str((cats[0] if isinstance(cats, list) else cats).cats[0]).lower()
        if re.fullmatch(r"[a-z0-9_\u00c0-\u024f-]{1,24}", name):
            item["category"] = name
    if event.get("priority"):
        n = int(event["priority"])
        item["priority"] = "high" if n < 5 else "low" if n > 5 else "normal"
    if "rrule" in event:
        rule = event["rrule"]
        if isinstance(rule, list) or set(rule) - {
            "FREQ",
            "INTERVAL",
            "UNTIL",
            "BYDAY",
            "WKST",
        }:
            raise ValueError("Unsupported rule")
        freq = str(rule["FREQ"][0])
        item["repeat"] = {v: k for k, v in rules.items() if k != "weekday"}[freq]
        item["interval"] = int(rule.get("INTERVAL", [1])[0])
        if "BYDAY" in rule:
            days = list(map(str, rule["BYDAY"]))
            if (
                freq == "WEEKLY"
                and sorted(days) == sorted(weekdays)
                and item["interval"] == 1
            ):
                item["repeat"] = "weekday"
            elif freq != "WEEKLY" or days != [
                ["MO", "TU", "WE", "TH", "FR", "SA", "SU"][start.weekday()]
            ]:
                raise ValueError("Unsupported weekdays")
        if "UNTIL" in rule:
            cutoff = local(rule["UNTIL"][0])
            if timed and isinstance(cutoff, datetime) and cutoff.time() < start.time():
                # Daybook stores an inclusive date, not a time-of-day cutoff.
                cutoff -= timedelta(days=1)
            item["until"] = cutoff.isoformat()[:10]
    if "exdate" in event:
        skips = event["exdate"]
        item["skip"] = [
            local(d.dt).isoformat()[:10]
            for row in (skips if isinstance(skips, list) else [skips])
            for d in row.dts
        ]
    return item


def merge(items, folder, refresh):
    if refresh:
        sources = folder / "sources"
        files = sorted(sources.rglob("*.ics"))
        if not files or len(files) > 5000:
            raise ValueError("No sources or too many files")
        items = [v for v in items if not v.get("external")]
    else:
        files = [folder / "inbox.ics"]
    seen = {v["id"] for v in items}
    budget = 4_000_000
    for path in files:
        if not path.is_file() or path.is_symlink():
            raise ValueError("Invalid source")
        with path.open("rb") as f:
            data = f.read(budget + 1)
        budget -= len(data)
        if budget < 0 or b"BEGIN:VCALENDAR" not in data.upper():
            raise ValueError("Invalid calendar")
        cal = Calendar.from_ical(data)
        for event in cal.walk("VEVENT"):
            # Skipping a cancelled override would resurrect its occurrence.
            if any(key in event for key in ("recurrence-id", "rdate", "exrule")):
                raise ValueError("Unsupported recurrence exception")
            if str(event.get("status")) == "CANCELLED":
                continue
            item = parse_event(event, str(path.relative_to(sources)) if refresh else "")
            if item["id"] not in seen:
                items.append(item)
                seen.add(item["id"])
                if len(items) > 5000:
                    raise ValueError("Too many events")
    return items
