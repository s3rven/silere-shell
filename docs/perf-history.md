# Performance history

One row per release, so a regression shows as a number that moved.

Rows compare only within one reference machine and one state.

## States

| State | Meaning |
|---|---|
| cold | Freshly restarted, menu never opened. Only the bar has drawn. |
| warm | The same session after one menu open and close. |

The menu releases its page instances after closing. Code, font and driver caches can stay
warm across opens. Warm is the state a session spends its day in.

## Reference machines

| Ref | CPU | Rendering GPU | Kernel | Quickshell | Qt |
|---|---|---|---|---|---|
| A | AMD Ryzen 7 8845HS, 16T | Radeon 780M iGPU, 2560x1600@240 | 7.2.0-cachyos | 0.3.1 | 6.11.2 |
| B | Intel Core i5-6200U, 4T | Intel HD 520, 1920x1080@60 | 7.3.0-4-cachyos | 0.3.2 | 6.12.0 |

Hardware not already listed takes a new letter.

## Recorded runs

| Version | Date | Ref | State | PSS | RSS avg | CPU | Threads | FDs |
|---|---|---|---|---|---|---|---|---|
| 0.9.0 | 2026-09-01 | A | cold | 142 MB | 271 MB | 1.4% | 31 | 51 |
| 0.9.0 | 2026-09-01 | A | warm | 154 MB | 292 MB | 3.3% | 42 | 52 |
| 1.0.0 | 2026-09-07 | A | cold | 87 MB | 179 MB | 0.1% | 21 | 46 |
| 1.0.0 | 2026-09-07 | A | warm | 96 MB | 191 MB | 0.0% | 23 | 47 |
| 1.1.0 | 2026-09-17 | A | cold | 82 MB | 181 MB | 0.0% | 21 | 50 |
| 1.1.0 | 2026-09-17 | A | warm | 93 MB | 195 MB | 0.0% | 22 | 50 |
| 1.1.1 | 2026-09-17 | A | cold | — | — | — | — | — |
| 1.1.1 | 2026-09-17 | A | warm | — | — | — | — | — |
| 1.2.0 | 2026-09-27 | A | cold | 88 MB | 177 MB | 0.1% | 21 | 52 |
| 1.2.0 | 2026-09-27 | A | warm | 96 MB | 186 MB | 0.2% | 21 | 52 |
| 1.3.0 | 2026-10-05 | A | cold | 83 MB | 174 MB | 0.4% | 21 | 50 |
| 1.3.0 | 2026-10-05 | A | warm | 91 MB | 184 MB | 0.5% | 21 | 50 |
| 1.4.0 | 2026-10-09 | A | cold | 91 MB | 177 MB | 1.0% | 21 | 50 |
| 1.4.0 | 2026-10-09 | A | warm | 100 MB | 188 MB | 0.8% | 21 | 50 |
| 1.4.1 | 2026-10-10 | A | cold | 98 MB | 185 MB | 0.2% | 26 | 54 |
| 1.4.1 | 2026-10-10 | A | warm | 106 MB | 193 MB | 0.0% | 27 | 54 |
| 1.4.2 | 2026-10-11 | A | cold | 84 MB | 177 MB | 0.0% | 24 | 53 |
| 1.4.2 | 2026-10-11 | A | warm | 95 MB | 189 MB | 0.0% | 24 | 53 |
| 1.4.3 | 2026-10-18 | A | cold | 90 MB | 183 MB | 0.0% | 25 | 54 |
| 1.4.3 | 2026-10-18 | A | warm | 99 MB | 193 MB | 0.0% | 26 | 55 |
| 1.4.4 | 2026-10-22 | A | cold | — | — | — | — | — |
| 1.4.4 | 2026-10-22 | A | warm | — | — | — | — | — |
| 1.5.0 | 2026-11-03 | A | cold | 93 MB | 192 MB | 0.2% | 26 | 55 |
| 1.5.0 | 2026-11-03 | A | warm | 101 MB | 202 MB | 0.3% | 26 | 55 |
| 1.6.0 | 2026-11-06 | A | cold | 78 MB | 172 MB | 0.2% | 24 | 58 |
| 1.6.0 | 2026-11-06 | A | warm | 86 MB | 181 MB | 0.2% | 25 | 58 |
| 1.7.0 | 2026-11-12 | A | cold | 106 MB | 225 MB | 0.8% | 26 | 61 |
| 1.7.0 | 2026-11-12 | A | warm | 115 MB | 234 MB | 0.4% | 29 | 61 |
| 1.8.0 | 2026-11-19 | A | cold | 107 MB | 228 MB | 0.3% | 25 | 55 |
| 1.8.0 | 2026-11-19 | A | warm | 108 MB | 230 MB | 0.3% | 25 | 55 |
| 1.9.0 | 2026-11-24 | A | cold | 96 MB | 217 MB | 0.4% | 20 | 59 |
| 1.9.0 | 2026-11-24 | A | warm | 105 MB | 226 MB | 0.4% | 20 | 59 |
| 1.10.0 | 2026-11-25 | A | cold | 91 MB | 209 MB | 0.5% | 20 | 58 |
| 1.10.0 | 2026-11-25 | A | warm | 100 MB | 219 MB | 0.6% | 21 | 58 |
| 1.11.0 | 2026-12-05 | A | cold | 122 MB | 237 MB | 0.6% | 25 | 62 |
| 1.11.0 | 2026-12-05 | A | warm | 129 MB | 247 MB | 2.5% | 22 | 61 |
| 1.11.1 | 2026-12-05 | A | cold | 100 MB | 212 MB | 0.3% | 20 | 60 |
| 1.11.1 | 2026-12-05 | A | warm | 111 MB | 224 MB | 0.9% | 21 | 60 |
| 1.12.0 | 2026-12-09 | A | cold | 98 MB | 214 MB | 0.4% | 20 | 60 |
| 1.12.0 | 2026-12-09 | A | warm | 112 MB | 230 MB | 0.3% | 22 | 61 |
| 1.13.0 | 2026-12-20 | A | cold | 97 MB | 215 MB | 0.4% | 24 | 56 |
| 1.13.0 | 2026-12-20 | A | warm | 108 MB | 227 MB | 0.3% | 24 | 56 |
| 1.14.0 | 2026-12-25 | A | cold | 110 MB | 241 MB | 0.3% | 25 | 57 |
| 1.14.0 | 2026-12-25 | A | warm | 128 MB | 267 MB | 0.3% | 25 | 57 |
| 1.15.0 | 2026-12-31 | A | cold | 95 MB | 219 MB | 0.0% | 17 | 53 |
| 1.15.0 | 2026-12-31 | A | warm | 108 MB | 234 MB | 0.0% | 17 | 53 |

A dash means that release was not measured.

The 1.4.0 runs use the same reference-A hardware with kernel `7.2.9-1-cachyos`,
Quickshell 0.3.1, Qt 6.12.0, and the display at 60 Hz / 125% scale. Earlier rows
used the environment listed above; this is not a controlled comparison of code changes
alone. Both 30-second samples were classified as steady, with a per-second CPU median
of 1.0% of one core, 21 threads and 50 file descriptors. The cold descriptor count stayed
flat; the warm count fell by three during its run. The visualizer
was stopped, and no second Quickshell instance was running.

Raw reports: [cold](perf/1.4.0-cold.json) · [warm](perf/1.4.0-warm.json). They were collected
from runtime commit `11ea599` while the release metadata and notes were being prepared,
so their Git description still names the preceding tag.

The 1.4.1 runs use reference-A hardware with kernel `7.2.9-2-cachyos`, Quickshell 0.3.2,
Qt 6.12.0, and the display at 60 Hz / 125% scale. Quickshell and the kernel changed since
1.4.0, so this is not a controlled comparison of code changes alone. Both 30-second samples
were steady, with a per-second CPU median of 0.0% of one core, and both descriptor counts
stayed flat. One of the extra threads is the Qt pool thread that the five-second interface
check for the VPN indicator keeps alive. The visualizer was stopped, and no second
Quickshell instance was running.

Raw reports: [cold](perf/1.4.1-cold.json) · [warm](perf/1.4.1-warm.json). They were collected
from runtime commit `d1b3154` while the release metadata and notes were being prepared.

The 1.4.2 runs use the same reference-A setup as 1.4.1: kernel `7.2.9-2-cachyos`, Quickshell
0.3.2, Qt 6.12.0, and the display at 60 Hz / 125% scale. Both 30-second samples were steady,
with a per-second CPU median of 0.0% of one core, and both descriptor counts stayed flat. The
visualizer was stopped, and no second Quickshell instance was running.

Raw reports: [cold](perf/1.4.2-cold.json) · [warm](perf/1.4.2-warm.json). They were collected
from runtime commit `4e467c3` while the release metadata and notes were being prepared.

The 1.4.3 runs use reference-A hardware with kernel `7.2.10-1-cachyos`, Quickshell 0.3.2,
Qt 6.12.0, and the display at 60 Hz / 125% scale. Only the kernel changed since 1.4.2, and the
window title widget was hidden in this bar, so this is not a controlled comparison of code
changes alone. Each restart takes both samples, and three restarts were needed: the cold row
comes from the second and the warm row from the third, since each other sample was noisy. Both
recorded samples were steady, with a per-second CPU median of 0.0% of one core. The cold
descriptor count stayed flat and the warm count fell by four. The visualizer was stopped, and
no second Quickshell instance was running.

Raw reports: [cold](perf/1.4.3-cold.json) · [warm](perf/1.4.3-warm.json). They were collected
from runtime commit `15531e8` while the release metadata and notes were being prepared.

The 1.5.0 runs use reference-A hardware with kernel `7.3.1-1-cachyos`, Quickshell 0.3.2,
Qt 6.12.0, and the display at 240 Hz / 125% scale. The kernel and refresh rate changed since
1.4.3, and the bar now carries the system monitor, so this is not a controlled comparison of
code changes alone. Both samples come from one restart and were steady, with a per-second CPU
median of 0.0% of one core, and both descriptor counts stayed flat. Each sample started just
after a minute boundary: the clock's minute roll redraws the bar for one busy second at 240 Hz,
and a window holding it reads as noisy. The visualizer was stopped, and no second Quickshell
instance was running.

Raw reports: [cold](perf/1.5.0-cold.json) · [warm](perf/1.5.0-warm.json). They were collected
from runtime commit `03d2653` while the release metadata and notes were being prepared.

The 1.6.0 runs use reference-A hardware with kernel `7.3.1-1-cachyos`, Quickshell 0.3.2 and
Qt 6.12.0, with the display at 60 Hz / 125% scale (240 Hz for 1.5.0). The user service also
gained `QT_QPA_PLATFORMTHEME=` and `QT_QUICK_CONTROLS_STYLE=` on 2026-11-05, worth about 4 MB, so
this is not a controlled comparison of code changes alone. Most of the rest is popups and the
menu's large pages compiling when first wanted instead of at startup. Both samples come from one
restart and were steady, with a per-second CPU median of 0.0% of one core, and both descriptor
counts stayed flat. Each sample started just after a minute boundary, with the session locked,
the visualizer stopped and no second Quickshell instance running.

Raw reports: [cold](perf/1.6.0-cold.json) · [warm](perf/1.6.0-warm.json). They were collected
from runtime commit `d4d6d47` while the release metadata and notes were being prepared.

The tagged commit came after another round of fixes, so it was checked against that tree in
`dev/bench-lab.sh startup`, with both trees copied to the same filesystem and 8 trials per state.
Cold and warm PSS matched within 1 to 2 MB, and the bar started no later. Live on the tagged
commit with the session unlocked and in use, cold read 82 MB (steady). Warm read 95 to 96 MB but
never steady, so it is not recorded. A locked session pauses readings and animations, so these
two live numbers do not compare with the row above.

The 1.7.0 runs use reference-A hardware with kernel `7.3.3-1-cachyos`, Quickshell 0.3.2 and
Qt 6.12.0, with the display at 240 Hz / 125% scale. Most of the rise over 1.6.0 is the machine,
not the code: the shell now also loads NVIDIA's EGL libraries while the AMD iGPU drives the
screen, which it did not on 2026-11-09, and the session was unlocked and in use rather than
locked. In `dev/bench-lab.sh startup` on this machine, with both trees as clean git checkouts
and 8 trials per state, 1.6.0 itself read 104 MB cold and 122 MB warm against 1.7.0's 106 and
125 MB (no caches, medians), and the bar started no later. Both samples come from one restart
and were steady, and both descriptor counts stayed flat. Each sample started just after a minute
boundary, with the visualizer stopped and no second Quickshell instance running.

Raw reports: [cold](perf/1.7.0-cold.json) · [warm](perf/1.7.0-warm.json). They were collected
from runtime commit `de39889` while the release metadata and notes were being prepared.

The 1.8.0 runs use reference-A hardware with kernel `7.3.4-1-cachyos` and Arch's Quickshell 0.3.2.
Both samples come from one restart and were steady, with a per-second CPU median of 0.0% of one
core, and both descriptor counts stayed flat; the visualizer was stopped and no second Quickshell
instance was running.

Raw reports: [cold](perf/1.8.0-cold.json) · [warm](perf/1.8.0-warm.json). They were collected
from runtime commit `d25ef9f` while the release metadata and notes were being prepared.

The 1.9.0 runs use reference-A hardware with kernel `7.3.5-2-cachyos` and Arch's Quickshell 0.3.2,
under the same conditions as 1.8.0: one restart, both samples steady, a per-second CPU median of
0.0%, flat descriptor counts, the visualizer stopped and no second instance. Cold read 96 MB
against 1.8.0's 107 MB with the same Quickshell and allocator setting; this pair alone does not
say which change made the difference.

Raw reports: [cold](perf/1.9.0-cold.json) · [warm](perf/1.9.0-warm.json). They were collected
from runtime commit `44d19770` with uncommitted release preparation in the tree.

The 1.10.0 runs use reference-A hardware on a newer stack, kernel `7.3.6-1-cachyos`, Quickshell 0.3.2 and
Qt 6.12.0, while two terminal windows animated their titles: both runs flag "noisy" on one 3.9% second, which
moves CPU, not PSS.

Raw reports: [cold](perf/1.10.0-cold.json) · [warm](perf/1.10.0-warm.json). They were collected
from runtime commit `aaec3d5b` with uncommitted release preparation in the tree.

The 1.11.0 runs use reference-A hardware with kernel `7.3.6-3-cachyos` and Qt 6.12.1, with Quickshell 0.3.2 rebuilt
against it (the reports name the packaged binary, which is not the one that ran), within the first hour after a boot.
Both were sampled two minutes after the restart and flag "noisy" on a single 13% second; the per-second median was
0.0%. The rise over 1.10.0 is not the release's code: the same day, a nested lab on one stack with the same settings
and allocator (n=4 per cache mode) measured 1.10.0 at 73.9 MB cold and 84.8 MB warm and 1.11.0 at 78.9 and 90.3 MB,
about 5 MB for the new dropdowns and menus, and the 1.11.1 runs below, an hour later on the same machine and nearly
the same code, measured 22 MB less. What held the extra 20 MB of private memory in these two runs was not found.

Raw reports: [cold](perf/1.11.0-cold.json) · [warm](perf/1.11.0-warm.json). They were collected
from runtime commit `7dd53ccb` with uncommitted release preparation in the tree.

The 1.11.1 runs use the same setup as 1.11.0, an hour later, with a web browser using about half a core throughout.
The cold sample was steady; the warm one flags "noisy" on a single 8.7% second, with a per-second median of 0.0%.
The code differs from 1.11.0 by one renamed variable.

Raw reports: [cold](perf/1.11.1-cold.json) · [warm](perf/1.11.1-warm.json). They were collected
from runtime commit `580d72f5` with uncommitted release preparation in the tree.

The 1.12.0 runs use reference-A hardware with kernel `7.3.7-2-cachyos`, Qt 6.12.1 and Quickshell 0.3.2 rebuilt
against it, sampled 70 and 120 s after a restart. Another program's Chromium used one to two and a half cores on and
off: the warm sample was steady, and the cold one, taken after a second restart, flags "noisy" on a single 4.9%
second, with a per-second median of 0.0%. The first restart's cold sample, under the same load, read 104 MB and
0.8%. Memory is flat against 1.11.1.

Raw reports: [cold](perf/1.12.0-cold.json) · [warm](perf/1.12.0-warm.json). They were collected
from runtime commit `be64c454` with uncommitted release preparation in the tree.

The 1.13.0 runs use reference-A hardware with kernel `7.3.9-2-cachyos`, Qt 6.12.1 and Quickshell 0.3.2 rebuilt
against it, sampled 71 and 151 s after a restart, on AC. A browser and a looping script held two to three cores
throughout; both samples read steady. The first restart's cold sample, which drew the "updated" notice, read 117 MB;
the cold row is from a second restart. Memory is flat against 1.12.0.

Raw reports: [cold](perf/1.13.0-cold.json) · [warm](perf/1.13.0-warm.json). They were collected
from runtime commit `89a321e1` with uncommitted release preparation in the tree.

The 1.14.0 runs use reference-A hardware with kernel `7.4.0-4-cachyos`, Mesa 26.3.3, Qt 6.12.1 and Quickshell 0.3.2,
sampled 76 and 117 s after one restart, on AC, with the window title added to the bar. A 3D render held about ten
cores during the runs; both samples read steady. They read 13 MB (cold) and 20 MB (warm) above 1.13.0. The two
releases were not measured side by side, so how much of that is Silere's own is not known.

Raw reports: [cold](perf/1.14.0-cold.json) · [warm](perf/1.14.0-warm.json). They were collected
from runtime commit `ed97552c`.

The 1.15.0 runs use reference-A hardware with kernel `7.4.0-6-cachyos`, Mesa 26.3.3, Qt 6.12.1 and Quickshell 0.3.2.
The desktop was in use: the first four cold samples read noisy, and the cold row is the first steady one, 230 s after a
second restart. The warm one was taken 101 s after the first restart. They read 15 MB (cold) and 20 MB
(warm) below 1.14.0, whose runs shared the machine with a 3D render.

Raw reports: [cold](perf/1.15.0-cold.json) · [warm](perf/1.15.0-warm.json). They were collected
from runtime commit `c997c9a3`.

## Reference B

A 2015 laptop, run the way the installer set it up: started by Hyprland, KDE platform theme
set (with no KDE libraries installed) and on battery. Its rows compare only with each other.
Each pair comes from one restart, both samples steady, the visualizer stopped and no other
Quickshell running.

| Ref | Version | Date | State | Allocator | PSS | RSS avg | CPU | Threads | FDs |
|---|---|---|---|---|---|---|---|---|---|
| B | 1.7.0 | 2026-11-13 | cold | default | 159 MB | 212 MB | 0.1% | 17 | 53 |
| B | 1.7.0 | 2026-11-13 | warm | default | 179 MB | 231 MB | 0.1% | 18 | 54 |
| B | 1.7.0 | 2026-11-13 | cold | one pool, 1 s decay | 106 MB | — | — | 17 | 53 |
| B | 1.7.0 | 2026-11-13 | warm | one pool, 1 s decay | 121 MB | — | — | 18 | 54 |

"One pool, 1 s decay" is the `MALLOC_CONF` that `silere run` sets from the release after 1.7.0;
the 1.7.0 rows above it ran with jemalloc's defaults.
