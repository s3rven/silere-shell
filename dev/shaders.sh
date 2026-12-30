#!/usr/bin/env bash
# Compiles modules/common/shaders and records what was compiled from what; run it after editing a shader and commit all
# it writes. Users and CI need no shader tool: the compiled .qsb files are in the repository, and dev/check-shaders.py
# (in dev/ci-lint.sh) fails when a source has changed since. Needs qsb, from Qt's shader tools (Arch: qt6-shadertools).
# Qt keeps a shader by its address until the process ends, so a running shell shows an edit after a restart, not after
# a hot reload
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../modules/common/shaders"
qsb="${QSB:-}"
for candidate in "$(command -v qsb || true)" /usr/lib/qt6/bin/qsb /usr/lib64/qt6/bin/qsb /usr/lib/x86_64-linux-gnu/qt6/bin/qsb; do
    [ -n "$qsb" ] || [ ! -x "$candidate" ] || qsb="$candidate"
done
[ -n "$qsb" ] || { echo "dev/shaders.sh needs qsb, from Qt's shader tools" >&2; exit 1; }
rm -f -- *.qsb
for source in *.frag *.vert; do
    # OpenGL ES 2 and 3, desktop OpenGL 2 and 3 on, and SPIR-V for Vulkan, which qsb always adds. The file version is
    # Qt 6.4's, the oldest qsb writes: a Qt refuses a file newer than itself, and reads every older one from there on
    "$qsb" --glsl "100 es,300 es,120,150" --qsbversion 64 -o "$source.qsb" "$source"
    printf '%s.qsb  %s bytes\n' "$source" "$(stat -c %s "$source.qsb")"
done
LC_ALL=C sha256sum -- *.frag *.vert *.glsl *.qsb > SHA256SUMS
