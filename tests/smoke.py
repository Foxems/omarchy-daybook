import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

repo = Path(__file__).resolve().parents[1]
shell = Path(os.environ.get("OMARCHY_PATH", "/usr/share/omarchy")) / "shell"
with tempfile.TemporaryDirectory() as directory:
    work = Path(directory)
    for name in ("Commons", "Ui"):
        shutil.copytree(shell / name, work / name)
    shutil.copytree(repo / "i18n", work / "plugin/i18n")
    shutil.copy(repo / "manifest.json", work / "plugin")
    shutil.copy(repo / "calendar.lock", work / "plugin")
    for ext in ("*.qml", "*.js", "*.py"):
        for path in repo.glob(ext):
            shutil.copy(path, work / "plugin")
    shutil.copy(repo / "tests/Smoke.qml", work / "shell.qml")
    sender = work / "omarchy-notification-send"
    sender.write_text('#!/bin/sh\nprintf "%s\\n" "$@" >> "$XDG_DATA_HOME/notices"\n')
    sender.chmod(0o700)
    env = dict(
        os.environ,
        PATH=directory + os.pathsep + os.environ["PATH"],
        XDG_DATA_HOME=directory,
        XDG_CONFIG_HOME=directory,
        UV_CACHE_DIR=os.environ.get("UV_CACHE_DIR", str(Path.home() / ".cache/uv")),
        XDG_CACHE_HOME=directory,
        QT_QPA_PLATFORM="offscreen",
        QT_QUICK_BACKEND="software",
    )
    env.pop("WAYLAND_DISPLAY", None)
    if env.get("EXCHANGE"):
        subprocess.run(
            ["python3", "-I", work / "plugin/calendar_tools.py", "setup"],
            env=dict(env, UV_OFFLINE="1"),
            check=True,
        )
    result = subprocess.run(
        ["qs", "--no-color", "-p", directory],
        check=False,
        env=env,
        timeout=8,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )
    if (
        result.returncode
        or "Daybook passed" not in result.stdout
        or "WARN qml" in result.stdout
        or "WARN scene" in result.stdout
        or "ERROR qml" in result.stdout
    ):
        raise SystemExit(result.stdout)
    items = json.loads((work / "omarchy-daybook.json").read_text())["items"]
    assert len(items) == 5 and items[-1]["done"] and items[0]["done"]
    notices = (work / "notices").read_text().splitlines()
    assert notices.count("--app-name") == 1 and notices.count("--action") == 2
    if env.get("EXCHANGE"):
        assert (work / "daybook/daybook.ics").read_text().count("BEGIN:VEVENT") == 5
    if os.environ.get("BENCH"):
        print("\n".join(line for line in result.stdout.splitlines() if "BENCH" in line))
    if os.environ.get("NARROW"):
        if os.environ.get("PREVIEW"):
            shutil.copy(work / "edit.png", repo / "assets/narrow.png")
    elif os.environ.get("PREVIEW"):
        shutil.copy(work / "preview.png", repo)
        for name in ("week.png", "settings.png", "edit.png", "empty.png"):
            shutil.copy(work / name, repo / "assets")
    print("Daybook passed")
