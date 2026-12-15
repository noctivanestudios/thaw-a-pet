# ICE-07 — zone ice looks, class seams and low-graphics readability

Seams agent, build round 2026-12-05, branch `worktree-agent-a6efee427feefee8c`, offline (no Studio).
The plan note said: "AC1's 3/5/7/9/12 s are the R14 base times before the rarity factor; re-measure
with the rev 69 melt (trace_sim) when this feature starts." This round measures them, fixes the gap it
found and leaves AC2 (visual) for Studio.

## AC1: class times (spec rev 92)

**Measure** (`lune run tools/sim/trace_sim.luau --only ice07 --check`; also part of every `--check`):
every class at its full-speed heat (rev 90: the heat its class seconds are set for; at the needed heat
a block thaws slower), speed 1, full line width; 12 blocks per zone and class (96 per class), rarities
by the class weights; each time divided by its rarity factor; gate: the median within 15 % of 3/5/7/9/12
s. "Active trace time" (rev 92 wording) = the beam's time on the ice (the specs' honest hand,
`tests/TraceHand`: lands at once on the next open line and keeps the spot's trailing edge on its first
open sample) plus R14's move allowance (0.25 s per line after the first of a layer, 0.4 s per layer
after the first). The honest mouse (its 0.2 s / 0.4 s waits and every warm-up) is printed beside it.

**Finding.** Before this round R14's dwell budget left out the warm-up of the first line (0.4 s on the
ice with nothing melting), so a Small block ran 21 % over:

| class | active before | active after (rev 92) | honest mouse before / after |
|---|---|---|---|
| Small (3 s) | 3.63 s (+21 %) FAIL | 3.35 s (+12 %) | 4.88 s (+63 %) / 4.48 s (+49 %) |
| Medium (5 s) | 5.57 s (+11 %) | 5.22 s (+4 %) | 7.47 s (+49 %) / 7.07 s (+41 %) |
| Large (7 s) | 7.86 s (+12 %) | 7.45 s (+6 %) | 10.60 s (+51 %) / 10.17 s (+45 %) |
| Titan (9 s) | 9.80 s (+9 %) | 9.48 s (+5 %) | 13.40 s (+49 %) / 13.05 s (+45 %) |
| Core (12 s) | 12.44 s (+4 %) | 12.15 s (+1 %) | 15.79 s (+32 %) / 15.60 s (+30 %) |

**Fix (rev 92, reversible).** `IceLogic.thaw`: the dwell budget is the base time less the moves and
one `Trace.WARMUP` (the first line's). Lines get a little narrower (0.4 s less dwell); nothing else
changes. Every other trace_sim gate still passes (see Evidence), the top time gate included (a Divine
Core's 102 s base hardly moves).

**Open.** The honest mouse, a model of a real hand that waits 0.2 s before each line and 0.4 s before
each layer and warms up on every line, still runs 30-49 % over the class seconds. R14's allowance covers the
waits but not the warm-up of every line after the first. Owner question (recorded in DECISIONS, not
decided here): should the class seconds hold for a real hand (count one warm-up per line in the
allowance, making every line narrower) or for the beam's own time as now?

## AC2: pet silhouette at graphics quality 1

Not built: nothing in the game reads the graphics quality, and whether the pet silhouette shows through
the ice at quality 1 can only be seen in Studio. If it does not: the client reads
`UserSettings().GameSettings.SavedQualityLevel` and raises the ice body's transparency (or adds the
silhouette as a non-occluded overlay) at quality 1-2. Per-zone ice forms: the ACs ask for none
(IceController already gives each zone its ice colour and material); none built.

## Evidence (offline)

- `lune run tools/sim/trace_sim.luau --only ice07 --check` before the fix: FAIL Small 3.63 s (+21 %),
  the rest PASS; after: PASS for every class (table above).
- `lune run tools/sim/trace_sim.luau --check` with the fix: PASS every gate (abuse, honest players, flow 576/576, top time Divine Core 40.2 s vs 45 s +- 15 %).
- `lune run tools/sim/run_specs.luau Thaw.spec TracePath.spec Seams.spec Heat.spec Ice02.spec
  SeamMechanics.spec Beam.spec Economy.spec`: passed 74, failed 0, skipped 10 (engine).

## Studio checklist (coordinator)

1. AC2: Studio Settings, Rendering quality 1 (and the Device Simulator's low-end phone): `thawBlock(uid,
   "small")` and `thawBlock(uid, "core")` in Birch, Coral and Polar; screenshot each block from 8
   studs; a visual-review subagent says whether the pet silhouette is visible through the ice.
2. AC1 by hand (optional): `thawBlock(uid, "medium")` with a heater at the class's full-speed heat;
   `traceState(uid)` before and after; the time from the first melt to the crack is about 5-7 s.

## Ready-to-paste evidence

- `--evidence "ICE-07-AC1=trace_sim --only ice07 --check (lune, <commit>): full-speed heat, speed 1, width 1, 96 blocks per class, active time / rarity factor medians 3.35/5.22/7.45/9.48/12.15 s vs 3/5/7/9/12 (+12/+4/+6/+5/+1 %); rev 92 counts the first warm-up in the R14 allowance (Small was +21 %)"`
- `--evidence "ICE-07-AC2=Studio quality 1 (<commit>): pet silhouette visible through the ice on Small and Core blocks in Birch, Coral, Polar (screenshots <paths>)"`
