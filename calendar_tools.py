"""Prepare optional adapters explicitly. Runtime never resolves or installs packages."""

import hashlib
import os
import subprocess
import sys
import tempfile
import venv
from pathlib import Path

root = Path(__file__).resolve().parent
lock = root / "calendar.lock"
data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
tools = data / "daybook/calendar-tools"
digest = hashlib.sha256(lock.read_bytes()).hexdigest()
environment = tools / f"{sys.implementation.cache_tag}-{digest}"
python = environment / "bin/python"
config = (
    Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    / "daybook/vdirsyncer"
)


def setup():
    if python.is_file():
        return
    tools.mkdir(mode=0o700, parents=True, exist_ok=True)
    # Publish only a complete installation. Run modules via Python, never the
    # generated entry-point scripts with their temporary absolute shebangs.
    with tempfile.TemporaryDirectory(dir=tools) as tmp:
        stage = Path(tmp)
        venv.create(stage, with_pip=False, symlinks=True)
        interpreter = stage / "bin/python"
        subprocess.run(
            [
                "uv",
                "--no-config",
                "pip",
                "install",
                "--python",
                interpreter,
                "--require-hashes",
                "--only-binary",
                ":all:",
                "--link-mode",
                "copy",
                "--strict",
                "-r",
                lock,
            ],
            check=True,
        )
        subprocess.run(
            ["uv", "--no-config", "pip", "check", "--python", interpreter], check=True
        )
        if hashlib.sha256(lock.read_bytes()).hexdigest() != digest:
            raise RuntimeError("Calendar lock changed during setup; retry.")
        stage.rename(environment)


def provider(action):
    return [
        str(python),
        "-I",
        "-B",
        "-m",
        "vdirsyncer",
        "-c",
        str(config),
        action,
        "daybook",
    ]


if __name__ == "__main__":
    os.umask(0o077)
    action = sys.argv[1:]
    if action == ["setup"]:
        setup()
        print("Daybook calendar tools ready:", environment)
    elif not python.is_file():
        sys.exit(2)
    elif action == ["run"]:
        os.execv(python, [str(python), "-EsB", str(root / "daybook.py")])
    elif action in (["discover"], ["sync"]):
        os.execv(python, provider(action[0]))
    else:
        sys.exit("Usage: calendar_tools.py setup|discover|sync")
