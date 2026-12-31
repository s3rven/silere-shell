#!/usr/bin/env python3
"""A copy of the shell for dev/test-walk.sh, with dev/walk inside it and every Timer and Process saying where it is written."""
import re
import shutil
import sys
from pathlib import Path

root, copy = Path(sys.argv[1]), Path(sys.argv[2])
for name in ("assets", "config", "modules", "services", "scripts"):
    shutil.copytree(root / name, copy / name)
for name in ("release.json", "shell.qml"):
    shutil.copy(root / name, copy / name)
shutil.copytree(root / "dev/walk", copy / "walk")


def change(path, old, new):
    text = (copy / path).read_text()
    if text.count(old) != 1:
        sys.exit(f"FAIL: the walk could not be hooked into {path}: {old!r} is there {text.count(old)} times")
    (copy / path).write_text(text.replace(old, new))


# past the loader at its top, which would make a second one
change("shell.qml", "\n    ClockDemand {}\n", "\n    ClockDemand {}\n    Walk {}\n")
change("shell.qml", '\nimport "services"\n', '\nimport "services"\nimport "walk"\n')
# nobody there, without the ten minutes: a virtual KWin has no input to go quiet
change("services/Idle.qml", "readonly property bool isIdle: _monitor.isIdle",
       "property bool walkIdle: false\n    readonly property bool isIdle: root.walkIdle || _monitor.isIdle")
change("services/Idle.qml", "_quiet.isIdle || _monitor.isIdle", "_quiet.isIdle || root.isIdle")
# a battery at 62%, whatever the computer has: without one its dropdown is empty, and no bar has a widget that opens it
change("services/Battery.qml", "readonly property bool present: upowerReady && UPower.displayDevice.isPresent",
       "readonly property bool present: true")
change("services/Battery.qml", "readonly property real _raw: upowerReady ? UPower.displayDevice.percentage : 0",
       "readonly property real _raw: 0.62")

wrapped = 0
for path in [copy / "shell.qml", *copy.glob("config/**/*.qml"), *copy.glob("modules/**/*.qml"), *copy.glob("services/**/*.qml")]:
    name = path.relative_to(copy)
    lines = path.read_text().split("\n")
    found = 0
    for number, line in enumerate(lines, 1):
        if line.lstrip().startswith("//"):
            continue
        lines[number - 1], hits = re.subn(r"(?<![A-Za-z.])(Timer|Process) \{", rf'Walk\1 {{ walkAt: "{name}:{number}";', line)
        found += hits
    if found and name.name != "shell.qml":
        first = next(i for i, line in enumerate(lines) if line.startswith("import "))
        lines.insert(first, f'import "{"../" * (len(name.parts) - 1)}walk"')
    if found:
        path.write_text("\n".join(lines))
    wrapped += found
if wrapped < 100:
    sys.exit(f"FAIL: the walk found only {wrapped} timers and processes to watch")
