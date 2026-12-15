# Runners, spec revision 73: escape styles, Diggers and Sliders, Polar slick ice

2026-12-04, Runners agent, branch `worktree-agent-acfb1097140c97a0c`. Built and tested offline only; no
Studio session was used. Features: CAT-04 (new), the runner part of ZON-02 (trick rate, Diggers), ZON-08.

Owner: "Різні види утікачів що вони будуть тікати по різному? Треба щоб деякі дикі пети могли
перестрибувати через об'єкти, деякі різкі зизгаги робити, хтось тепортуватись." (Different kinds of
runaways that flee differently: some vault over objects, some make sharp zigzags, someone teleports.)

## What a player sees

| Style (archetype id) | Trick | Tell | Every (÷ zone trick rate) |
|---|---|---|---|
| Runner (`runner`) | sprint ×1.35 for 1 s | none | 3.5 s |
| Vaulter (`jumper`) | jumps a fence, rock, log or small block in its flee line (≤ 6 studs high), arc ≥ 0.5 s, 1 stud over the top, lands clear | take-off and landing puffs | 1.6 s |
| Zigzagger (`trickster`) | 3 cuts 55° off its line, alternating, 0.4 s at ×1.25 | 0.2 s plant, lean and ground chevron before each cut | 2.6 s |
| Blinker (`phantom`) | jumps to a mark up to 8 studs on, waits there 0.25 s drawn faint, runs on | 0.5 s shimmer at half speed with a glowing mark and pillar | 4 s |
| Heavy, Flyer | plod, wide low flutter | | |
| Digger twist (Amber) | 0.8 s underground, pops up 6 studs on | dirt mound | 5 s |
| Slider twist (Polar) | belly slide ×1.3 for 1 s (2 s on a sheet), turns at 1/3, rises 0.4 s | belly pose | 4 s |

The owner's own live runner gets a 48 px edge arrow (72 px in from the edge) while off screen; it
points at the blink mark while the Blinker is gone. Puffs follow the Low effects setting; tells always show.

## Catch-time medians (`lune run tools/sim/catch_sim.luau --runs 30 --check`, after the merge with main)

Lead chaser (the zone's matched gear, pet ahead), median catch s, rev 73 (rev 72 archetype):

| Style | Z1 | Z2 | Z3 | Z4 | Z5 | Z6 | Z7 | Z8 |
|---|---|---|---|---|---|---|---|---|
| Runner | 6.7 (6.7) | 7.0 (7.0) | 7.8 (7.8) | 8.4 (8.4) | 9.0 (9.0) | 9.9 (9.9) | 10.8 (10.8) | 11.5 (11.5) |
| Vaulter | 6.6 (6.6) | 6.8 (6.8) | 7.7 (7.7) | 8.3 (8.3) | 9.0 (9.1) | 9.9 (9.9) | 10.8 (10.8) | 11.5 (11.5) |
| Heavy | 7.0 (7.0) | 7.8 (7.8) | 9.1 (9.1) | 9.8 (9.8) | 11.0 (11.0) | 12.2 (12.2) | 13.4 (13.4) | 14.6 (14.6) |
| Zigzagger | 6.6 (6.6) | 7.2 (7.3) | 8.0 (8.0) | 8.6 (8.6) | 9.4 (9.4) | 10.3 (10.3) | 11.1 (11.2) | 12.0 (12.0) |
| Flyer | 6.8 (6.8) | 7.5 (7.5) | 8.3 (8.2) | 9.0 (9.0) | 9.6 (9.6) | 10.6 (10.6) | 11.4 (11.4) | 12.3 (12.3) |
| Blinker | 7.2 (8.7) | 7.9 (9.7) | 8.9 (10.7) | 9.4 (12.4) | 10.5 (13.2) | 11.4 (14.2) | 12.7 (16.3) | 13.7 (17.3) |

Blinker with the other chasers: direct 7.3-13.7 s (rev 72 Phantom 8.7-17.3), 3 levels behind
7.2-25.0 s (8.7-32.1), phone ping (50-350 ms) 6.7-13.4 s. Twists in their zones (lead / direct /
behind 3 / phone): Dig on Vaulter, zone 2: 7.5 / 7.6 / 12.6 / 7.4 s; Dig on Runner: 7.9 / 7.9 / 12.9 /
7.6 s; Slide on Heavy, zone 7: 13.4 / 13.4 / 24.3 / 13.2 s; Slide on Runner: 10.8 / 11.0 / 19.1 / 10.5 s.
Every chase in every row was caught.

Reading: the styles change how a chase looks, not how long it lasts. Every trick is capped at the
zone's walk speed, so an honest chaser stays in range and the time is set by the ring. The Blinker is
faster to catch than the Phantom was, because its blink is told and lands where the mark says instead of
gliding on unseen.

Runner health over 7680 chases: 346 vaults, 0 landings inside a body's room of an obstacle, 0 arcs below
an obstacle + 1 stud, 0 stuck for 2 s, 0 ticks inside an obstacle, 0 outside the zone. The first full
run found 58 stuck and 950 inside ticks, all Zigzaggers cutting into 2-stud gaps; fixed in 6aca09a.

## Evidence lines (ready to paste; offline parts only)

```
--evidence "CAT-04-AC1=tests/Escape.spec.luau 10/10 (lune run tools/sim/run_specs.luau Escape.spec, 2026-12-04): fence and block vaults clear by 1 stud, land a body clear, never a 10-stud wall; zig tells >= 2 ticks, sides alternate; blink mark constant, clocks paused, trail cut, whole trick <= walk; no 1 s window without a blink over the cap"
--evidence "CAT-04-AC2=catch_sim --runs 30 --check PASSED after the merge with main: every style x zone x lead/direct/behind 3/phone ping caught, twists caught in their zones; 7680 chases: 0 stuck, 0 inside, 0 outside, 0 bad landings, 0 low arcs; medians in docs/notes/RUNNERS-73.md"
--evidence "ZON-02-AC3=tests/Escape.spec.luau 'ZON-02-AC3 trick intervals' passes: 10000 s per zone, every trick's mean interval = archetype interval / trick rate within 5 %"
--evidence "ZON-08-AC2=tests/Escape.spec.luau 'ZON-08-AC2' passes: accel and turn halved on a sheet; Snow Penguin, Walrus Pup, Comet Seal slide x1.3 for 1 s (2 s on a sheet), turn at 1/3, rise 0.4 s at x0.6; no other species slides"
```

Still open before `done` (need Studio or another owner's hook):
- CAT-04-AC3: run `tests/CatchEngine.spec.luau` in Play (10 runners with the live hurdle < 1 ms;
  the fence, block and tall wall vault test).
- CAT-04-AC4, ZON-02-AC5, ZON-08-AC4: the playtests and visual verdicts below.
- ZON-02-AC4 unit part passes (Escape.spec "ZON-02-AC4"); its engine part needs a Digger in Play.
- ZON-02-AC1/AC2 (seam styles, tolerance) belong to the trace owner.
- ZON-08-AC1 unit part passes (Slick.spec layout and hooks); its engine part needs the world builder
  hook below, then World.spec and PlacementLint.
- ZON-08-AC3 unit part passes (Slick.spec drift <= 20 studs/s², 5 min within the R21 budget at Boots 0
  and max with 50-350 ms jitter); mechanism and doc pages in DECISIONS; needs the 5-minute Play walk.

## Studio checklist

1. `rojo serve`, Play. Run `tests/CatchEngine.spec.luau` (TestRunner): 10-runner cost < 1 ms per tick and
   the rev 73 Vaulter test (fence 3 high, block 4.5 high, 10-stud wall).
2. Zones 1 and 2, matched gear: chase a Common Runner, Vaulter, Zigzagger, Heavy, Flyer and Blinker on
   keyboard, then again with the Device Simulator phone preset. Each is caught; no stop-go.
3. Vaulter: lead it into a fence run and a small ice block; the arc clears them, puffs at both ends,
   landing on the floor beyond. Lead it at a tree trunk or wall: it goes round.
4. Zigzagger: the plant, lean and chevron show before every cut, at phone size.
5. Blinker near a wall: the mark never shows through or behind the wall; the pet appears on the mark,
   faint for a moment; the ring pauses while it is gone; the edge arrow follows the mark off screen.
6. Amber Digger: dirt mound, ring paused, pops up about 6 studs on.
7. Polar (after the world builds the sheets): walk, turn and stop on a sheet for a few minutes; the
   character drifts, no server correction or kick. A runner turns wide on the ice; a Snow Penguin
   slides on its belly. Screenshots or video into `docs/HANDOFF.md` with an opus/high visual verdict.

## Hooks into other owners' files

- `world/Biome.luau` (Assets): in Polar, build `SlickLogic.forZone(field)` with `SlickLogic.parts(sheet)`
  (one cylinder per lobe) into a folder named `SlickLogic.FOLDER` ("Slick") beside the IceField, a slick
  ice look (not water), CanCollide on, and keep PlacementLint passing (architecture-like flat sheets).
  Until it exists Polar has no slick ice (gated on purpose).
- `Logic/IceSpawnLogic.find` / `Systems/Ice` (P0 thaw): refuse block spots where
  `SlickLogic.blocks(sheets, pos, footprintRadius)` is true (ZON-08-AC1 "no block place overlaps a sheet").
- `Config/Notes` (Field Notes): set `Notes.MECHANICS.dig` and `slide` true after the Digger and Slider
  playtests, `slick` after the sheets are built. Done here: species `twist` in Config/Pets (from
  Config/Archetypes), the `slick` flag reader in `Systems/Catch`, and the Notes.spec twist fixture.
- Sure-foot follower skill (R32): pass its acceleration (40 studs/s²) as `SlickLogic.drift`'s `accel`.
