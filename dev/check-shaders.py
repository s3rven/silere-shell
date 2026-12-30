#!/usr/bin/env python3
"""Fails when a compiled shader is missing, stale, too new for the oldest Qt, or without a language some driver needs,
and when QML names one that is not there or by an address Qt would resolve against whoever uses the component."""
import hashlib
import os
import re
import struct
import sys
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOLDER = os.path.join(ROOT, "modules", "common", "shaders")
# the file version Qt 6.4 reads, and with it every later Qt
NEWEST = 6
LANGUAGES = {"OpenGL ES 2": b"#version 100\n", "OpenGL ES 3": b"#version 300 es\n", "OpenGL 2": b"#version 120\n",
             "OpenGL 3": b"#version 150\n", "Vulkan": b"\x03\x02\x23\x07"}
problems = []

names = sorted(name for name in os.listdir(FOLDER) if name != "SHA256SUMS")
with open(os.path.join(FOLDER, "SHA256SUMS"), encoding="ascii") as listing:
    recorded = dict(reversed(line.split()) for line in listing)
for name in names:
    with open(os.path.join(FOLDER, name), "rb") as file:
        data = file.read()
    if recorded.get(name) != hashlib.sha256(data).hexdigest():
        problems.append(f"{name} is not what was last compiled; run dev/shaders.sh")
    if name.endswith((".frag", ".vert")) and name + ".qsb" not in names:
        problems.append(f"{name} was never compiled; run dev/shaders.sh")
    if name.endswith(".qsb"):
        # Qt's qCompress: a big-endian length, then zlib; inside, a big-endian file version first
        content = zlib.decompress(data[4:])
        version = struct.unpack(">i", content[:4])[0]
        if version > NEWEST:
            problems.append(f"{name} has file version {version}, and the oldest supported reader takes {NEWEST}")
        problems += [f"{name} has nothing for {label}" for label, mark in LANGUAGES.items() if mark not in content]
problems += [f"{name} is recorded but missing" for name in sorted(set(recorded) - set(names))]

used = set()
for folder, _, files in os.walk(os.path.join(ROOT, "modules")):
    for name in files:
        if not name.endswith(".qml"):
            continue
        path = os.path.join(folder, name)
        with open(path, encoding="utf-8") as file:
            source = file.read()
        for value in re.findall(r"\b(?:fragment|vertex)Shader:\s*(.+)", source):
            address = re.fullmatch(r'Qt\.resolvedUrl\("([^"]+\.qsb)"\)', value.strip())
            where = os.path.relpath(path, ROOT)
            if not address:
                problems.append(f"{where}: name a shader as Qt.resolvedUrl(\"....qsb\"), not {value.strip()}")
                continue
            target = os.path.normpath(os.path.join(folder, address[1]))
            used.add(target)
            if not os.path.isfile(target):
                problems.append(f"{where}: no shader at {address[1]}")
problems += [f"{name} is used by nothing" for name in names
             if name.endswith(".qsb") and os.path.join(FOLDER, name) not in used]

if problems:
    print("\n".join(problems))
    sys.exit(1)
print(f"{len(used)} compiled shaders match their sources and load from Qt 6.4 on")
