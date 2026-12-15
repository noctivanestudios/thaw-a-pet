# Runner loops (spec rev 98, 2026-12-05)

Owner report: "щось дикий пет як тікає то дуже круги намотує" (a fleeing wild pet runs big circles).
Branch `worktree-agent-a69edea041e1edbf3`, offline (no Studio). Code: `src/shared/Logic/CatchLogic.luau`
(steering only), `tools/sim/catch_sim.luau` (measurement and gate). Decision: `design/DECISIONS.md`
"spec revision 98"; proposed AC: CAT-03-AC9 (below, for the coordinator to add with the revision bump).

## How it is measured

`lune run tools/sim/catch_sim.luau --loops [--runs N] [--zones 1,2,4,7,8] [--hold 30] [--profiles a,b]`
chases every style (and each twist in its zone) with five chasers at a real player's pace:

- **close**: the lead bot at the zone's gear (the `--check` bot); **direct**: walks straight at the pet;
- **slow**: the lead bot 3 gear levels behind; **stand**: never moves (an owner who gave up);
- **cut**: aims 1 s ahead of the pet, cutting across its circle.

Per chase: **loops** (its line turns a full 360 degrees one way; counted by a ratchet from the last
opposite extreme, so zigzags and S-bends never count), **orbits** of the block and of the owner (a full
turn of the bearing round them), the share of ticks within 3 studs of the leash or zone edge, degrees
turned per stud, stuck and inside counts. `--hold 30` keeps the ring from completing (a 30 s stress
chase); without it, chases run until caught or re-frozen, as a player sees them. `--debug` prints one
line per tick (position, heading, held line, turn memory, why a line was picked, state).

## Root cause

The runner held no line. Its keep term pulled towards wherever it was already heading, so any steady
sideways pull became a steady turn: the room term (sampled at points up to 2 looks, about 32 studs,
ahead in a 45-stud leash) bent every line long before the edge, an owner cutting inside the turn made
"away" rotate with it, and the wander was relative to that moving heading. Result: circles of 15 to 25
studs round the block with the owner in tow. Experiments (`--set`): room weight 0 cut block orbits in
zone 8 from 6.0 to 0.24 a minute but left owner orbits at 4 a minute with 37 % edge time; keep 0 made
it worse. The missing piece was a held line, not a weight.

## What changed (rev 98)

- It holds a line (weaving a little with the wander) and picks a new one only when the held one is
  **spent** (less than 0.5 s of run left before the edge), **blocked** for 0.4 s, or runs at the
  **owner** (their lead point within 6 studs of the line ahead: at once within 12 studs, after 0.6 s
  within two looks, or the line brings it closer to them). A new line is picked from all 16 directions
  with no pull to the old one; a turn still under way (over 45 degrees off, under 0.6 s) is not re-judged.
- Room is how far the line runs before what it sees or the edge, planned 5 studs inside the edge; a line
  whose reach ends nearer the edge loses room; a new line into a corner (run under 2 x the spent mark)
  loses room.
- A fading memory of its turns (8 s, free up to 90 degrees) costs up to 4 score for turning on the same way.
- A hairpin (over 100 degrees) keeps the way round it began (near 180 degrees the short way flipped every
  tick), goes the other way when a wall or prop is on the swing side, and is re-judged when it slides
  along something.
- Zigzagger: cuts alternate about the held line; a zigzag starts only where all three cuts fit inside the
  leash and the zone, and a later cut never repeats its side (at the edge the third cut failed and every
  zigzag bent the line the same way round the edge).
- Safety: a step pulled back from past the edge never lands inside a prop; a wedged runner tries the
  lines round the one it wants; the wall penalty covers the new terms (CAT-03-AC1).
- No new rays. Constants at the top of `CatchLogic` (RUN_FULL, CORNER, LINE_BLOCKED, LINE_MIN, WEAVE,
  TURNING, OWNER_AHEAD, HAIRPIN, SLID, WIND_FREE, WIND_TAU, UNWIND, EDGE_KEEP, EDGE_HUG).

## Before and after: chases until caught or re-frozen (6 per style and twist per zone)

Loops a minute / chases with a loop / orbits of the block a minute / orbits of the owner a minute / at the edge.

| Chaser | Zone | Before | After |
|---|---|---|---|
| close | 1 | 0.00 / 0 % / 0.00 / 0.00 / 5 % | 0.25 / 3 % / 0.00 / 0.00 / 7 % |
| close | 2 | 0.00 / 0 % / 0.00 / 0.00 / 3 % | 0.33 / 4 % / 0.00 / 0.00 / 6 % |
| close | 4 | 2.56 / 39 % / 1.10 / 2.01 / 2 % | 0.37 / 6 % / 0.00 / 0.00 / 8 % |
| close | 7 | 7.73 / 96 % / 5.12 / 7.19 / 1 % | 1.49 / 27 % / 0.00 / 0.64 / 9 % |
| close | 8 | 8.07 / 100 % / 5.25 / 7.27 / 1 % | 0.94 / 17 % / 0.00 / 0.54 / 10 % |
| direct | 4 | 2.98 / 44 % / 0.93 / 2.79 / 1 % | 0.37 / 6 % / 0.00 / 0.37 / 7 % |
| direct | 7 | 6.82 / 96 % / 4.77 / 6.50 / 1 % | 1.50 / 27 % / 0.00 / 0.96 / 9 % |
| direct | 8 | 8.08 / 94 % / 5.92 / 7.94 / 1 % | 0.94 / 19 % / 0.00 / 0.54 / 10 % |
| slow | 2 | 3.07 / 65 % / 0.59 / 0.79 / 3 % | 0.59 / 12 % / 0.00 / 0.00 / 8 % |
| slow | 4 | 4.42 / 94 % / 3.37 / 3.27 / 1 % | 0.83 / 22 % / 0.00 / 0.00 / 8 % |
| slow | 7 | 8.40 / 100 % / 6.49 / 7.74 / 1 % | 2.99 / 62 % / 0.23 / 1.49 / 8 % |
| slow | 8 | 9.46 / 100 % / 7.24 / 8.94 / 1 % | 1.33 / 39 % / 0.00 / 0.88 / 10 % |
| stand | 1 | 1.52 / 78 % / 0.44 / 0.44 / 7 % | 0.27 / 8 % / 0.00 / 0.00 / 2 % |
| stand | 4 | 2.08 / 92 % / 1.04 / 1.04 / 2 % | 0.90 / 17 % / 0.00 / 0.00 / 5 % |
| stand | 8 | 2.81 / 94 % / 1.40 / 1.40 / 1 % | 0.55 / 14 % / 0.00 / 0.00 / 6 % |
| cut | 4 | 3.33 / 44 % / 0.00 / 0.00 / 3 % | 2.71 / 36 % / 0.00 / 0.00 / 22 % |
| cut | 7 | 7.72 / 94 % / 1.20 / 5.00 / 2 % | 4.30 / 62 % / 0.00 / 0.43 / 20 % |
| cut | 8 | 9.94 / 94 % / 2.82 / 6.32 / 1 % | 4.97 / 61 % / 0.00 / 0.54 / 26 % |

Close chaser, loops a minute by style and zone (before -> after):

| Style | Z1 | Z2 | Z4 | Z7 | Z8 | All |
|---|---|---|---|---|---|---|
| Runner | 0 -> 1.51 | 0 -> 0 | 3.27 -> 0 | 13.66 -> 1.77 | 12.28 -> 0.87 | 6.96 -> 0.89 |
| Vaulter | 0 -> 0 | 0 -> 1.45 | 6.00 -> 0 | 8.90 -> 2.80 | 10.65 -> 0 | 6.04 -> 0.91 |
| Heavy | 0 -> 0 | 0 -> 0 | 0 -> 0 | 4.63 -> 0.77 | 4.17 -> 0 | 2.30 -> 0.19 |
| Zigzagger | 0 -> 0 | 0 -> 0 | 2.33 -> 1.15 | 4.79 -> 2.88 | 5.96 -> 2.55 | 3.14 -> 1.55 |
| Flyer | 0 -> 0 | 0 -> 0 | 3.30 -> 0 | 11.03 -> 1.84 | 9.12 -> 2.48 | 5.58 -> 1.08 |
| Blinker | 0 -> 0 | 0 -> 0 | 1.06 -> 1.06 | 7.48 -> 0.81 | 7.44 -> 0 | 4.06 -> 0.40 |
| Slide on Runner / Heavy | | | | 9.61 -> 0.86 / 3.65 -> 0.73 | | |
| Dig on Vaulter / Runner | | 0 -> 0 / 0 -> 1.23 | | | | |

Close chaser, all zones and styles: chases with a loop 47 % -> 12 %, block orbits 2.87 -> 0.00 a minute, owner
orbits 4.08 -> 0.31 a minute, edge 2 % -> 8 %. One loop in a 10 s chase reads as 6 a minute, so the
small zone 1 and 2 values after are single loops in single chases.

30 s stress chase (`--hold 30`, the ring never completes), loops a minute, zones 1 / 4 / 8:
close 3.42 / 5.75 / 9.50 -> 0.50 / 1.08 / 1.17; direct 3.42 / 5.67 / 9.17 -> 1.08 / 1.17 / 1.25; slow
3.42 / 5.42 / 9.58 -> 0.50 / 1.25 / 1.58; stand 1.07 / 2.23 / 3.12 -> 0.24 / 0.55 / 0.37; cut 7.50 /
9.67 / 14.42 -> 3.67 / 2.92 / 6.08. Close, direct and slow chases with a loop 96-100 % -> 21-38 %
(cut 100 % -> 58-83 %).

## Catch times (`--runs 30 --check`, PASSED)

Zone medians, all styles, Common, matched gear: before 6.8, 7.3, 8.2, 8.8, 9.3, 10.3, 11.3, 12.1 s;
after 6.8, 7.3, 8.3, 8.8, 9.4, 10.4, 11.3, 12.2 s. Every style within 0.2 s of before. Zone 1 stays at the gate's floor (6.8 s >= 1.3 x 5.2 s), as before:
a 6-stud inner planning margin or more drops it to 6.6-6.7 s, which is why the margin is 5. 7680 chases:
0 stuck, 0 inside, 0 outside, 0 bad landings or low arcs; 305 vaults (350 before).

## Trade-offs (accepted, reversible)

- A standing owner now gets the pet re-frozen after 15-20 s instead of 34-58 s: it runs off in a line
  past 60 studs instead of circling them (re-freeze rules unchanged).
- More time near the leash edge (6-10 %, 11-26 % against the cutting chaser, was 1-7 %): it runs to its
  room and turns there. The gate caps it at 30 %; watch it in Studio (it should read as turning at the
  edge of its space, not sliding along an invisible wall).
- The Zigzagger still loops most (1.9 a minute over every chaser but the cut, 33 % of chases); a glued
  owner keeps it zigzagging round the edge. Polar (zone 7) is the worst zone: slick sheets halve turning.

## Gate

`lune run tools/sim/catch_sim.luau --loops --check` (about 2 min; also runs inside `--check`): every style
and twist x zones 1, 2, 4, 7, 8 x the five chasers, until caught or re-frozen. Limits per chaser and zone:
chases with a loop <= 40 % (70 % slow and cut), loops <= 2 a minute (4 slow, 6 cut), block orbits <= 0.5
and owner orbits <= 2 a minute, edge <= 30 %, 0 stuck or inside; each style and twist over all zones and
chasers but the cut <= 3 loops a minute. Why: before, zones 7-8 looped in 94-100 % of chases at 7-10 a
minute with 5-7 block orbits; after, the worst cells are 27 % (close), 62 % (slow, cut), 2.99 a minute
(slow), 4.97 (cut), 0.23 block orbits. The pre-fix steering fails it in 62 places (snapshot run in
`C:/Noctivane/Sandbox/thaw-a-pet/runner-loops/gate-before.txt`), the fix passes.

## Proposed CAT-03-AC9 (add to `design/features.json` with the spec_revision bump at merge)

```json
{
  "id": "CAT-03-AC9",
  "given": "every escape style and twist (rev 98, owner 2026-12-05: \"щось дикий пет як тікає то дуже круги намотує\", a fleeing wild pet runs round in circles) in zones 1, 2, 4, 7 and 8",
  "when": "it is chased until caught or re-frozen by a close, a direct, a 3-levels-behind, a standing and a circle-cutting chaser (lune run tools/sim/catch_sim.luau --loops --check, also inside --check)",
  "then": "per chaser and zone at most 40 % of chases contain a loop (its line turning a full 360 degrees one way; 70 % for the behind and cutting chasers), at most 2 loops a minute (4 behind, 6 cutting), at most 0.5 orbits of the block and 2 of the owner a minute, at most 30 % of the time within 3 studs of the leash or zone edge, none stuck or inside a prop; each style and twist over all zones and chasers but the cutting one at most 3 loops a minute; in Studio a chased runner reads as running lines and sharp turns, not circles",
  "verify": [
    "unit",
    "playtest"
  ]
}
```

## Evidence lines (ready to paste; offline parts only)

--evidence "CAT-03-AC9=lune run tools/sim/catch_sim.luau --loops --check PASSED (2026-12-05, branch worktree-agent-a69edea041e1edbf3): worst cells close 27 % of chases with a loop, slow 62 % / 2.99 per min, cut 61 % / 4.97 per min, block orbits <= 0.23 / min, owner <= 1.49 / min, edge <= 26 %, 0 stuck or inside; pre-fix steering fails it in 62 places; docs/notes/RUNNER-LOOPS.md"
--evidence "CAT-03-AC1=tests/Catch.spec.luau 38/38 offline after rev 98 (wall line never best, inside the leash and zone, no stop-go, owner behind fled, tricks); catch_sim --runs 30 --check PASSED: 7680 chases 0 stuck, 0 inside, 0 outside"

## Studio checklist (after the merge; one agent drives Studio)

1. `rojo serve`, Play. Run `tests/CatchEngine.spec.luau` (TestRunner): 10 runners under 1 ms per tick
   (no new rays, but the step now may try up to 8 lines when wedged).
2. Desktop, zones 7 and 8 at matched gear: chase a Common Runner, Vaulter, Zigzagger, Flyer, Blinker and
   Heavy, 20-30 s each, staying close. Record a clip per style from a high camera (top-down if possible).
   Look for: straight runs, sharp turns at the edge of its space or a double back, never a pet circling
   its block or you. Count full circles per clip (target: none in most chases).
3. Same, staying 2-3 studs behind and cutting inside its turn (chase where it will be, not where it is).
   It should break off sideways or double back, not orbit you.
4. Stand still after the crack for 20 s: it runs off in a line and re-freezes when far; it does not
   circle you.
5. Polar (zone 7) on a slick sheet: turns are wider but still not loops; a Snow Penguin slide stays straight.
6. Phone, Device Simulator 667x375 (touch): repeat 2 with the Runner and the Zigzagger; the zigzag tells
   still read before each cut, cuts alternate, and no edge hugging (running along an invisible line).
7. Watch near trees, rocks and fences: no runner swings into a wall on a sharp turn, none sticks or
   jitters in place.
8. Clips and a verdict per style (opus/high visual review) go to `docs/HANDOFF.md`.

## Zones 7-8 after rev 100: "pets run faster" measured (2026-12-06, offline, branch worktree-agent-ae758e43bdf716d1f)

Task: the owner chose "Пети тікають швидше" (`design/owner-input/2026-12-05-runners-z78.md`): runners in
Polar and the Sanctuary run faster, keyed to a player with full Speed (64 studs/s), so that
`catch_sim --loops --check` (CAT-03-AC9) passes in every zone, the zone-4 cut "30 % at the edge" cell
with margin, and the catch-time gates still pass. Result: **faster runners make every chaser loop more,
so they were not shipped**; two steering defects were fixed instead; five cells still fail and need an
owner decision (options at the end).

### Why the cells fail

- Rev 98's limits were set when the Sanctuary's owner walked 25.5 studs/s (cut owner orbits 0.54 a
  minute then). Rev 100 made it 44.8 (Polar) and 49.6 (Sanctuary) in the same 45-stud leash.
- The cutting chaser's owner orbits follow **its own walk**, not the runner's speed. Zone 2 runner
  (16.2 studs/s), chases held 18 s, cut chaser walking 20.8 / 30 / 49.6 studs/s (`--walkx`): 0.24 / 1.88
  / 4.38 owner orbits a minute. A Sanctuary runner against a 20.8 walker: 1.9.
- Chase length drives "chases with a loop": Polar and Sanctuary chases last 14-18 s (the ring's run-up
  allowance, 1.1 s a zone). Holding zone 2 and 4 chases to 18 s: cut loops 1.09 -> 3.40 and 4.47 -> 6.85 a
  minute, chases with a loop 14 -> 54 % and 57 -> 90 %.

### Faster runners (the owner's choice), measured

A runner's top speed keyed to a share of the full-Speed walk (Runner style = share x 64; prototype
`catch.runnerWalk` per zone in `EconomyData`, not kept). Same 45-stud leash, every chaser, 6 chases per
style and twist (the gate's sample):

| Runner style top speed in zones 7 / 8 | Loop-gate cells failing (all zones) |
|---|---|
| 22.2 / 23.4 (rev 21 speeds, before) | 10 |
| same, with the two fixes below | 5 |
| 28.8 (share 0.45), with the fixes | 16 |
| 35.2 (share 0.55), with the fixes | 37 |

Zones 7-8, close and cut chasers, loops a minute (zone 7 / 8), no fixes: rev 21 speeds 2.04 / 1.40 and
6.37 / 7.01; share 0.39: 2.81 / 1.29 and 7.83 / 8.68; 0.46: 3.36 / 2.91 and 7.91 / 8.23; 0.55: 6.91 / 6.54
and 10.96 / 12.47; 0.65: 8.96 / 8.10 and 11.72 / 13.48. A faster runner in the same leash reaches its edge
sooner and turns more often per minute; the owner still gains on it, so it is still circled. Catch times
barely move (close chase 14.1 -> 14.5 s in Polar at share 0.65): the chase is ring-bound.

Faster runners **plus a chase space scaled with their speed** (leash, look, room, owner-ahead, pass,
edge keep and the alarm distances x 1.6 to 2.4; 12 chases per style, zones 7-8 only, with the fixes):
close, direct, behind and standing chasers pass (share 0.5 x 2: loops 1.17 / 1.01, 0.98 / 1.06, 1.74 /
1.24, 0 / 0), but the cut chaser does not (5.59 / 4.64 loops, 82 / 68 % of chases, owner orbits 3.30 /
4.78; share 0.6 x 2.4: 4.08 / 4.78, 73 / 79 %, 2.87 / 4.00). Costs: a 90-108 stud leash in a 240-stud wide
zone, and a standing owner's pet re-freezes in about 5 s (REFREEZE_DIST 60 unscaled). Also tried without
effect on the cut cells: turn rate scaled with speed, the speed ceiling lifted to the full walk, an
owner-orbit memory, stronger turn-memory weights, and CORNER, LINE_MIN, OWNER_AHEAD, PASS or LEAD sweeps.

### What changed (two steering defects)

- **Owner lead since rev 100.** `CatchLogic.steer` dropped any owner velocity over a fixed 40 studs/s as
  a respawn, so every owner with Speed 25 or more read as standing still and the runner fled from where
  they were, not where they would be (LEAD). Now `CatchLogic.OWNER_RUN_MAX` = 1.5 x the full-Speed walk
  (96 studs/s; a run is at most 64 x 1.12 Sure-foot x 1.3 R21 slack = 93).
- **Turn memory saturated.** A line's penalty was measured from WIND_FREE alone, so once the memory
  passed half a turn every line cost the full UNWIND and the runner could no longer prefer unwinding.
  Now it pays for how far it would wind past what it has already wound (`math.max(|wind|, WIND_FREE)`).

### Gate before and after (`lune run tools/sim/catch_sim.luau --loops --check`, 6 chases per style)

Loops a minute / chases with a loop / block orbits a minute / owner orbits a minute / at the edge.

| Chaser | Zone | Before | After |
|---|---|---|---|
| close | 1 | 0.25 / 3 % / 0.00 / 0.00 / 7 % | 0.25 / 3 % / 0.00 / 0.00 / 7 % |
| close | 2 | 0.17 / 2 % / 0.00 / 0.00 / 4 % | 0.35 / 4 % / 0.00 / 0.00 / 4 % |
| close | 4 | 0.36 / 6 % / 0.00 / 0.18 / 8 % | 0.89 / 14 % / 0.00 / 0.36 / 6 % |
| close | 7 | 2.04 / 44 % / 0.09 / 1.51 / 9 % | 1.58 / 31 % / 0.18 / 0.70 / 8 % |
| close | 8 | 1.40 / 31 % / 0.00 / 1.19 / 9 % | 1.40 / 33 % / 0.00 / 0.76 / 9 % |
| direct | 1 | 0.00 / 0 % / 0.00 / 0.00 / 6 % | 0.00 / 0 % / 0.00 / 0.00 / 4 % |
| direct | 2 | 0.00 / 0 % / 0.00 / 0.00 / 5 % | 0.00 / 0 % / 0.00 / 0.00 / 4 % |
| direct | 4 | 0.71 / 8 % / 0.00 / 0.36 / 7 % | 0.71 / 11 % / 0.00 / 0.36 / 6 % |
| direct | 7 | 1.69 / 31 % / 0.00 / 1.34 / 9 % | 1.93 / 46 % / 0.09 / 1.23 / 7 % |
| direct | 8 | 1.40 / 31 % / 0.00 / 1.19 / 9 % | 1.40 / 36 % / 0.11 / 1.40 / 8 % |
| slow | 1 | 0.25 / 3 % / 0.00 / 0.00 / 7 % | 0.25 / 3 % / 0.00 / 0.00 / 7 % |
| slow | 2 | 0.99 / 23 % / 0.00 / 0.27 / 7 % | 0.72 / 17 % / 0.00 / 0.00 / 7 % |
| slow | 4 | 1.14 / 28 % / 0.00 / 0.48 / 8 % | 1.05 / 28 % / 0.00 / 0.38 / 6 % |
| slow | 7 | 2.16 / 56 % / 0.09 / 1.56 / 10 % | 2.18 / 69 % / 0.70 / 1.62 / 7 % |
| slow | 8 | 1.46 / 39 % / 0.12 / 1.17 / 9 % | 1.46 / 44 % / 0.41 / 1.05 / 9 % |
| stand | 1 | 0.27 / 8 % / 0.00 / 0.00 / 2 % | 0.45 / 14 % / 0.00 / 0.00 / 3 % |
| stand | 2 | 0.26 / 8 % / 0.00 / 0.00 / 4 % | 0.20 / 6 % / 0.00 / 0.00 / 4 % |
| stand | 4 | 0.90 / 17 % / 0.00 / 0.00 / 5 % | 0.49 / 11 % / 0.00 / 0.00 / 4 % |
| stand | 7 | 0.81 / 23 % / 0.00 / 0.00 / 6 % | 1.00 / 27 % / 0.00 / 0.00 / 5 % |
| stand | 8 | 0.64 / 17 % / 0.00 / 0.00 / 6 % | 0.44 / 14 % / 0.00 / 0.00 / 6 % |
| cut | 1 | 1.70 / 19 % / 0.00 / 0.00 / 11 % | 1.70 / 19 % / 0.00 / 0.00 / 9 % |
| cut | 2 | 1.15 / 15 % / 0.00 / 0.00 / 18 % | 0.69 / 8 % / 0.00 / 0.00 / 11 % |
| cut | 4 | 4.25 / 53 % / 0.00 / 0.68 / 30 % | 3.76 / 50 % / 0.00 / 0.68 / 18 % |
| cut | 7 | 6.37 / 88 % / 0.00 / 3.11 / 29 % | 5.44 / 85 % / 0.00 / 1.84 / 22 % |
| cut | 8 | 7.01 / 97 % / 0.00 / 2.98 / 33 % | 5.49 / 81 % / 0.00 / 4.00 / 19 % |

Fixed: close zone 7 (2.04 -> 1.58, 44 -> 31 %), cut zone 4 at the edge (30 -> 18 %, the margin asked
for), cut zones 7-8 loops a minute (6.37 / 7.01 -> 5.44 / 5.49) and at the edge (33 -> 19 %), cut zone 7
owner orbits (3.11 -> 1.84). **Still failing (5):** cut zone 7 and 8 chases with a loop (85 / 81 %, limit
70), cut zone 8 owner orbits (4.00, limit 2), and two new zone-7 cells next to their limits: direct 46 %
of chases (limit 40) and behind 0.70 block orbits a minute (limit 0.5). Zones 1, 2 and 4 stay inside
every limit (close zone 4 0.36 -> 0.89 loops a minute, limit 2). The gate's 6-chase sample moves a cell
by about +-0.5 loops a minute between nearby steering variants.

Catch times (`catch_sim --runs 30 --check`, after the fixes): gear-matched Common medians 6.8, 7.0, 7.9,
8.9, 10.3, 11.8, 13.4, 15.0 s (identical to Integration 4), 3 levels behind 180/180 caught in every
zone, Rare / Common 1.72-1.86; no stuck, inside, outside or bad-landing checks failed. Only the five path
cells fail. The economy inputs did not change (no `docs/ECONOMY_SIM.md` regeneration).

### Options for the owner (measured, zones 7-8, 12 chases per style, with the fixes)

| Option | Cut chaser zone 7 / 8: loops a minute, chases with a loop, owner orbits | Other chasers |
|---|---|---|
| Nothing more (this branch) | 5.29 / 6.10, 83 / 83 %, 2.57 / 4.42 | close zone 8 42 % of chases, behind zone 7 0.61 block orbits |
| Faster runners + chase space x 2 (share 0.5) | 5.59 / 4.64, 82 / 68 %, 3.30 / 4.78 | pass |
| Walk capped at 35 studs/s while chasing your own pet | 4.86 / 4.85, 74 / 65 %, 1.72 / 1.95 | close passes (others not run) |
| Walk cap 35 + ring run-up 0.9 s a zone in 7-8 (chases 1.5-2 s shorter) | 4.64 / 4.70, 70 / 62 %, 1.56 / 1.92 | direct zone 8 42 % of chases; behind block orbits 0.44 / 0.48 |
| Re-baseline the cut limits for rev 100 walks (needs approval: looser) | limits about 90 % and 4.5 owner orbits | - |

No measured combination is inside every limit. The walk cap (the option the owner did not pick, "cap
the player's speed during a chase") with shorter Polar / Sanctuary rings comes closest: cut zone 7 sits
at its 70 % limit and direct zone 8 at 42 % (limit 40). `--walkx W` (owner bot walk) and `--runup S` reproduce these rows.

### Studio checklist, zones 7-8 (after the merge; one agent drives Studio; rev 116 adds its own list below)

1. `rojo serve`, Play, `QA` profile with Speed 48 and the zone's Net. Polar and the Sanctuary: chase a
   Common Runner, Zigzagger, Heavy and Blinker for 20 s each staying close; record a high-camera clip per
   style. Look for lines and sharp turns; count full circles round you (target: under one per chase).
2. Same with Speed at the zone's gear (Polar 29, Sanctuary 34): the runner now flees from where you
   will be (owner lead restored above 40 studs/s): it should break sideways earlier instead of letting
   you run onto it.
3. Cut across its turn (aim where it is going): note whether it orbits you (the open cell) and how it
   reads; this is the clip the owner decision needs.
4. Polar slick sheets: wide turns, no spin in place; a Snow Penguin slide stays straight.
5. Zone 4 (Pine): chase by cutting across; the runner should not slide along the invisible leash edge
   (gate 30 -> 18 % of the time within 3 studs of it).
6. `tests/CatchEngine.spec.luau`: 10 runners under 1 ms per tick (no new rays).

## Zones 7-8, rev 116: faster pets in a chase space x 2.4 (2026-12-06, offline, branch worktree-agent-ae758e43bdf716d1f)

Owner's choice (`design/owner-input/2026-12-05-runners-z78.md`, option 2): "Швидші пети в удвічі більшому
колі погоні. Кружляння меншає, але погоня розтягується майже на всю зону, а пет, від якого ти відстав, швидко
знову замерзає." (Faster pets in a chase circle twice as big; less circling, the chase stretches over almost
the whole zone, and a pet you fall behind quickly freezes again.) Gate limits unchanged (option 3 rejected).

### What changed

- `EconomyData.catch.zoneChase`: `polar` and `sanctum` = `{ speed = 1.2, space = 2.4 }`; zones without an
  entry are 1 / 1 (zones 1-6 behave exactly as before: every zone 1, 2 and 4 gate cell is identical).
- `CatchLogic.zoneSpeed` x the chase speed: Runner 26.6 / 28.1 studs/s in Polar / the Sanctuary (was 22.2 /
  23.4); Vaulter 25.8 / 27.1, Heavy 18.6 / 19.7, Zigzagger and Flyer 24.9 / 26.2, Blinker 23.1 / 24.3. Every
  top speed and trick stays under the zone's walk (44.8 / 49.6; Catch.spec).
- `World.space` (server `Systems/Catch`, `catch_sim`) = `CatchLogic.chaseSpace(zone)`. Scaled by it: the
  leash (`CatchLogic.leash`: 45 x 2.4 = 108), the edge keep (`EDGE_KEEP` 5 -> 12), the probe length
  (`SENSE` 18 -> 43.2), the look cap (`LOOK_MAX` 16 -> 38.4), the owner's line it avoids (`PASS` 6 -> 14.4,
  `OWNER_AHEAD` 12 -> 28.8), the alarm distances (`NEAR` / `FAR` 12 / 32 -> 28.8 / 76.8: full speed within
  28.8 studs, cruise past 76.8) and the re-freeze distances
  (`CatchLogic.refreezeDist` 60 -> 144, `CatchLogic.chaseDist` 25 -> 60). Not scaled: tricks, BODY, the
  turn rate, the ray count (9 a tick), the walkable-ground rules.
- Leash vs the real zone: zones are 240 x 440, the runner rectangle 228 x 428 (ZONE_MARGIN 6), so 108 fits
  inside the 114 half width; `CatchLogic.leash` clamps the scaled leash to the smaller half extent (never
  under 45), and a block nearer a side has its circle cut by the zone edge as before.
- `catch_sim`: `--chase speed,space` (tuning), the cut bot aims inside the real leash, and the path tables
  gained "Re-frozen" and "Mean chase to a re-freeze".
- `tests/CatchLag.spec.luau`: the jittery-link off-path guard (3 studs, set for the 22.6 studs/s Sanctuary
  Vaulter) is now 3 studs or 0.133 s of the pet's run, whichever is more: the rev 116 Vaulter (27.1)
  strays 3.25 studs at 350 ms (bound 3.6). The AC8 checks (in range, misses, draw lag cap) are unchanged.
  `tests/Escape.spec.luau` unchanged: vault intervals Polar +1.0 %, Sanctuary +1.6 % (limit 5 %; at speed
  1.3 the Sanctuary was +5.0 % and failed).

### Tuning (zones 7-8, 6-12 chases per style)

- Space 2-2.4 helps every chaser but the cutting one a lot; speed 1.7 or more makes them loop again.
- SENSE and the look left unscaled: the cut chaser loops more.
- A hairpin flipped away from or towards the owner (100-165 degrees): cut 12-16 loops a minute; dropped.
- No lever brought the cut chaser's owner orbits under 2 a minute (2.6-5.6 over every variant) or its zone 7
  chases with a loop under 70 % reliably (67-81 %).
- Speed 1.3 (same space) fails the same 3 cells (cut zone 7 73 %, owner orbits 4.18 / 4.31) and puts the zone
  7 gear-matched Common median at 13.8 s, exactly the catch-curve limit (12.0 s + 15 %); 1.2 gives 13.6 s.
  Zone 7 / 8 medians by chase speed at space 2.4: 1.0 13.4 / 15.0, 1.15 13.6 / 15.1, 1.2 13.6 / 15.1, 1.25 13.7 /
  15.2, 1.3 13.8 / 15.2 s.

### Gate before and after (`lune run tools/sim/catch_sim.luau --loops --check`, 6 chases per style)

Loops a minute / chases with a loop / block orbits a minute / owner orbits a minute / at the edge. Before =
this branch before rev 116 (the "After" column above). Zones 1, 2 and 4: identical to before in every cell.

| Chaser | Zone | Before | Rev 116 |
|---|---|---|---|
| close | 7 | 1.58 / 31 % / 0.18 / 0.70 / 8 % | 0.26 / 6 % / 0.00 / 0.18 / 1 % |
| close | 8 | 1.40 / 33 % / 0.00 / 0.76 / 9 % | 0.43 / 11 % / 0.00 / 0.43 / 1 % |
| direct | 7 | 1.93 / **46 %** / 0.09 / 1.23 / 7 % | 0.26 / 6 % / 0.00 / 0.26 / 1 % |
| direct | 8 | 1.40 / 36 % / 0.11 / 1.40 / 8 % | 0.11 / 3 % / 0.00 / 0.00 / 1 % |
| slow (3 levels behind) | 7 | 2.18 / 69 % / **0.70** / 1.62 / 7 % | 0.81 / 31 % / 0.05 / 0.47 / 1 % |
| slow | 8 | 1.46 / 44 % / 0.41 / 1.05 / 9 % | 1.16 / 44 % / 0.06 / 0.93 / 1 % |
| stand | 7 | 1.00 / 27 % / 0.00 / 0.00 / 5 % | 0.00 / 0 % / 0.00 / 0.00 / 0 % |
| stand | 8 | 0.44 / 14 % / 0.00 / 0.00 / 6 % | 0.37 / 14 % / 0.00 / 0.00 / 0 % |
| cut | 7 | 5.44 / **85 %** / 0.00 / 1.84 / 22 % | 4.16 / **71 %** / 0.00 / **3.27** / 6 % |
| cut | 8 | 5.49 / **81 %** / 0.00 / **4.00** / 19 % | 5.05 / 67 % / 0.00 / **4.42** / 5 % |

Failing cells (bold): 5 -> 3, all the cutting chaser's. **Still failing:** cut zone 7 chases with a loop 71 %
(34 of 48, limit 70 %: one chase over), cut zone 7 owner orbits 3.27 a minute and cut zone 8 4.42 (limit 2).
Cut zone 7 owner orbits got worse (1.84 -> 3.27): in the bigger space the runner swings round a chaser who
cuts across it in wide arcs instead of turning at a 45-stud leash edge. Loops a minute stay under the cut
limit of 6 (4.16 / 5.05). The style table (every chaser but cut, all zones) stays under 3 loops a minute:
Zigzagger 1.22, Runner 0.65, the rest 0.16-0.83. No stuck, inside or outside ticks.

### Re-freeze: a pet you fall behind (12 chases per style and twist; mean chase to the re-freeze)

| Owner | Zones 1-6 | Zones 7 / 8 before | Rev 116, distances unscaled (60 / 25) | Rev 116, only 60 scaled | Rev 116 (shipped) |
|---|---|---|---|---|---|
| Stands at the block (`stand`) | 16.4-20.7 s, every chase | 19.9 / 18.3 s | 4.9 / 4.7 s | 20.3 / 20.3 s | 22.1 / 22.2 s |
| Chases (close, direct, 3 levels behind, cut) | 0 re-freezes | 0 | 0 | 0 | 0 |

The unscaled and "only 60 scaled" columns were measured at speed 1.3. In the shipped version, an owner 100
studs away for 5 s or 55 studs away out of range for 30 s keeps the pet (Catch.spec); the 60 s out-of-range
clock is unchanged.

A player with no Speed upgrades at all (16 studs/s, `--gear 0`, 12 chases per style) is slower than every
Polar / Sanctuary pet but the Heavy:

| Zone | Before (22.2 / 23.4 Runner) | Rev 116 | Speed 1.3, space 2.4, 60 / 25 unscaled |
|---|---|---|---|
| 5 / 6 | 72 / 72 caught (unchanged) | 72 / 72 | - |
| 7 Polar | 69 / 72 | 22 / 72 (Heavy 12, Blinker 9, Zigzagger 1) | 6 / 72 |
| 8 Sanctuary | 60 / 72 | 22 / 72 (Heavy 12, Zigzagger 5, Blinker 5) | 9 / 72 |

The owner accepted this risk on 2026-12-05 ("a player who skipped Speed upgrades finds them hard to catch").
The gate's 3-levels-behind player still catches all (below).

### Catch times (`lune run tools/sim/catch_sim.luau --runs 30 --check`)

Gear-matched Common medians, 30 chases per archetype; every catch limit passes (only the 3 path cells
above fail the `--check`): matched within 15 % of Birch x 1.10^(k-1), 3 levels behind all caught, Rare /
Common 1.72-1.86. Zones 1-6 identical to before.

| Zone | Common, matched (limit) | Before | Common, 3 levels behind | Before | Rare, matched | Before |
|---|---|---|---|---|---|---|
| 7 Polar | 13.6 s (10.2-13.8) | 13.4 s | 25.2 s (180/180) | 24.9 s (180/180) | 23.6 s | 23.6 s |
| 8 Sanctuary | 15.1 s (11.3-15.3) | 15.0 s | 27.8 s (180/180) | 27.5 s (180/180) | 26.0 s | 25.8 s |

Runner checks over 7680 chases: 0 stuck, 0 inside an obstacle, 0 outside the zone, 0 bad vault landings.
The catch is still ring-bound (the chase lengthens 0.1-0.3 s), so the economy inputs do not change (no
`docs/ECONOMY_SIM.md` regeneration; `economy_model` uses ring time only).

### Studio checklist, zones 7-8 rev 116 (after the merge; one agent drives Studio)

1. `rojo serve`, Play, `QA` profile at the zone's gear (Polar Speed 29, Sanctuary 34) and Net. In each zone
   chase a Common Runner, Vaulter, Zigzagger, Heavy and Blinker for 20 s staying close; record a high-camera
   clip per style. Expect long lines across most of the zone (up to 108 studs from the block), sharp turns,
   under one full circle round you per chase.
2. Cut across its turn (aim where it is going): this is the open cell (owner orbits 3-4 a minute in the
   sim). Record how it reads; the owner decides whether it is acceptable.
3. Stand still at the block after the crack: the pet should run off and re-freeze after about 20 s (not 5 s).
   Walk after it at the gear's Speed but stay 60-140 studs behind: it must not re-freeze within 20 s.
4. Speed 0 (`QA` with no Speed): note how far behind you fall; expected: most pets but the Heavy get away
   (owner-accepted risk); the re-freeze marker and 90 s countdown show over the new block.
5. Edges: a block near the zone's side or end; the runner stays inside the zone (no sliding along an
   invisible edge, no pass through the zone border), and a Vaulter clears fences at the higher speed.
6. Phone preset: the pet stays readable at 100 studs; the ring UI and the chase banner keep up.
7. `tests/CatchEngine.spec.luau` (Studio): 10 runners under 1 ms a tick, 16 under 1.6 ms (rev 112): the
   rays are the same count but 2.4 x longer in Polar and the Sanctuary.
8. Network: Studio 25 + 150 ms: the drawn pet in the net counts (CAT-03-AC8) at the higher speed.
