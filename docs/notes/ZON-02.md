# ZON-02 — zone levers: seam styles, tolerance, trick rate and Diggers

Seams agent, build round 2026-12-05 (`docs/notes/ROUND-2026-12-05-BUILD.md`), branch
`worktree-agent-a6efee427feefee8c`, offline (no Studio). AC2-AC4 were built before this round (rev 69
contact, rev 73 Diggers); this round adds AC1's ring style and turns the Field Note "dig" on.

## What exists now

- `Logic/IceLogic`: `SEAM_STYLES = { zigzag, arc, jagged, bolt, ring }`. A ring draw (`ring`) is an open
  loop: n = max(12, ceil(L / 0.3)) equal chords turning through a sweep of 240-300 degrees (one draw)
  in either direction (one draw), built with + - * / sqrt only (half-angle tangents, no trig), so the
  server and every client build bit-identical seams. If the ends would be closer than 1.3 units it tries
  the 240 degree sweep; if still closer, or the loop is wider than the face, the seam is drawn as an
  arc instead (R27: "else the seam is an arc"). The loop is shifted inside the face.
- `IceLogic.styleOf(seam)` (weak side table) tells which style a seam was drawn with (tests, sims);
  the Seam type is unchanged (Luau array types are invariant with TraceLogic/ThawAssist seams).
- `Config/Biomes`: Polar and the Sanctuary add "ring" to their style lists.
- `Config/Notes`: `MECHANICS.dig = true` (Amber "Catch a Digger" is live; the twist was built rev 73).
- `tests/Notes.spec`: the hidden-note test follows the flags instead of a fixed list.

## Finding: no rev 69 line is long enough for a ring

A ring with its ends 1.3 apart needs about 3.14 units of line (a 300 degree loop's chord). Rev 69
lines are 1.0-2.1 units (the longest of 32,000 sampled seams: 2.06). So every ring draw is an arc today:
Polar and the Sanctuary draw about twice as many arcs as each other style (styles log below), and no
ring appears. The AC's wording ("else the seam is an arc") holds; the look the AC wants does not show.
Options for the owner (not done; recorded in `design/DECISIONS.md`, Seams agent 2026-12-05):

1. Leave it: rings appear only if lines get longer later.
2. A smaller ring: drop the 1.3 gap to about 0.6 (a 2.06 line then closes to 300 degrees) — an AC change.
3. Join two consecutive lines of a layer into one ring when both are drawn "ring" (changes the line count).

## Evidence (offline)

- `lune run tools/sim/run_specs.luau Seams.spec`: passed 5, failed 0, skipped 1 (engine). The new test
  "ZON-02-AC1 seam styles": 60 layouts per zone and class, only the zone's styles, determinism,
  rings in real layouts = 0, the generator's rings at L = 3.2/4/5/6/7 (40 each: length, gap >= 1.3,
  sweep 240-300, inside the face), nil at L = 1.0/1.5/2.1/3.0.
- `lune run tools/sim/trace_sim.luau --styles` (2000 layouts per zone and class, 10,000 per zone):
  outside the zone's list 0; birch zigzag 37118 arc 36940; amber/coral about 24.7k each of zigzag, arc,
  jagged; pine about 31k each; forge/grotto about 23.5k each of four; polar zigzag 22805, arc 45852,
  jagged 23033, bolt 23008, ring 0; sanctum zigzag 22929, arc 45551, jagged 23122, bolt 22766, ring 0.
- `lune run tools/sim/trace_sim.luau --check` after the change: PASS every gate (Polar and Sanctuary
  layouts changed: ring draws became arcs).
- `Notes.spec`: 14 passed.

## Studio checklist (coordinator)

1. Engine: `QA:Invoke("runTests", uid, "Seams")`: the engine test passes (the client builds the
   server's layout from the block attributes, now with ring draws).
2. Visual (Polar, Sanctuary): `thawBlock(uid, "large")` a few times: arcs and the other styles, no
   broken or closed loops; screenshots in a visual-review subagent.
3. Amber: the Field Notes panel lists "Catch a Digger"; catching a Digger completes it once.

## Ready-to-paste evidence

- `--evidence "ZON-02-AC1=Seams.spec 5 passed (lune, <commit>): styles per zone exact over 60 layouts per zone and class; ring generator 240-300 deg, ends >= 1.3, else arc; trace_sim --styles 2000 per zone and class: 0 outside the list; rev 69 lines (<= 2.06 u) never reach a ring (3.14 u), so ring draws are arcs (docs/notes/ZON-02.md)"`
