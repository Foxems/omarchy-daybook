import os
import shutil
import subprocess
import tempfile
from pathlib import Path

repo = Path(__file__).resolve().parents[1]
shell = Path(os.environ.get("OMARCHY_PATH", "/usr/share/omarchy")) / "shell"
lint = shutil.which("qmllint") or "/usr/lib/qt6/bin/qmllint"

# Quickshell maps qs.* to the shell root; Qt's standalone linter needs a directory.
with tempfile.TemporaryDirectory() as imports:
    (Path(imports) / "qs").symlink_to(shell, target_is_directory=True)
    subprocess.run(
        [lint, "--max-warnings", "0", "-I", imports, *sorted(repo.glob("*.qml"))],
        check=True,
    )
