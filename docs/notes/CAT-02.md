# CAT-02 notes: catch timing on the phone preset (AC1, automated run)

2026-12-03, solo Play, place 91425961797923, Device Simulator iPhone 7 (667x375, LandscapeLeft).
Zone Birch (gear 1), Heater 1, Boots 0, Net 0 (net radius 7), walk speed 16.

**This is an automated pursuit, not a human playtest.** A client `Humanoid:MoveTo` driver chased the
runner every frame and stepped round any `IceBlock` part in the straight line (a side waypoint), as
a person would. No touch input was used. AC2 (the owner's phone check, "kept vs Thermal Overdrive")
is still open.

## Method

For each trial the server moved the player to the Birch entry (`QA zoneMove`), waited 2 s, then ran
`QA catchNear(uid, species)`: a block of that species 8 studs in front of the player, cracked in
catch mode. The server sampled the owner's runner part (`Workspace.World.Runners`) every Heartbeat
from its appearance to its removal: `Ring`, `InRange`, distance, player speed. Caught = last `Ring`
>= 1 (the server sets it before granting).

## Results (20 trials, all caught)

| Rarity | Species (archetype) | Total time from release, s | Ring time in range, s | First in range, s |
|---|---|---|---|---|
| Common | moss_bun (jumper) | 2.95, 2.67 | 1.52, 1.52 | 1.45, 1.17 |
| Common | acorn_squeak (jumper) | 2.67, 2.65 | 1.43, 1.42 | 1.25, 1.25 |
| Common | birch_fawn (runner) | 3.23, 3.33 | 1.45, 1.47 | 1.80, 1.88 |
| Common | puddlehop (jumper) | 2.68, 2.60 | 1.44, 1.45 | 1.27, 1.17 |
| Common | reedling (flyer) | 3.32, 3.32 | 1.64, 1.65 | 1.70, 1.68 |
| Rare | dambuilder (jumper) | 4.95, 5.07 | 4.00, 4.02 | 0.96, 1.07 |
| Rare | hootlet (flyer) | 7.00, 8.30 | 4.53, 4.93 | 1.63, 1.62 |
| Rare | ripple_otter (runner) | 5.77, 5.90 | 3.93, 3.97 | 1.85, 1.95 |
| Epic | mosscoat_badger (runner) | 6.82, 6.82 | 4.97, 5.02 | 1.87, 1.82 |
| Epic | silverbirch_stag (runner) | 6.87, 6.78 | 5.00, 5.02 | 1.88, 1.78 |

| Rarity | Median total | Target (EconomyData) | Target +-50 % | Verdict |
|---|---|---|---|---|
| Common | 2.82 s | 1-2 s | 0.5-3.0 s | inside (3 of 10 trials 3.2-3.3 s, above) |
| Rare | 5.84 s | 3-5 s | 1.5-7.5 s | inside (hootlet 8.3 s once) |
| Epic | 6.82 s | 4-6 s | 2-9 s | inside |

The ring time in range matches the rarity targets themselves (Common 1.4-1.7 s, Rare 3.9-4.9 s,
Epic 5.0 s); the rest is the approach (1-2 s).

Other AC1 items:
- Client frame rate during the chases: 60 FPS average, worst frame 20 ms (Studio on a desktop PC,
  not a low-end phone: the low-end budget is not proven by this run).
- Camera: the default follow camera stayed on the character during the chases (screens
  `cat02-epic-a/b/c`). Two artefacts of the test tools were ruled out: the MCP client bridge put a
  Scriptable camera back after each Client call (LESSONS), and the ice blocks in Birch can come
  between the camera and the player for a moment (default occlusion, no fight).
- Ring readability: **not verified by capture.** The ring is an `AlwaysOnTop` BillboardGui;
  CaptureService does not draw those (control test: a red AlwaysOnTop and a blue normal billboard,
  only blue captured, on phone and desktop, Workspace and PlayerGui parents). Properties during a
  chase: `CatchRing` enabled, 150x46 px, on screen at (344, 203) of 667x375, fill 0.21, 15 studs from
  the camera. Needs a human look (owner phone check, AC2).

## Findings

1. **The cracked block blocks the first chase step (fixed).** The runner flees straight away from
   the player, so the block that just cracked stands between them. A straight-line pursuit stalled
   there for about 2 s and measured Common catches of 5.5-7 s (first run, discarded). Root cause:
   clients drop the ice visual at the crack, but the server hitbox stayed solid for `CRACK_LINGER`
   (2.5 s), an invisible wall. `Ice.crack` now sets `CanCollide = false` at the crack, and
   `CatchEngine.spec` asserts it (tests 171/0/1). The timings above came from the detour bot, so
   they do not include this stall; a re-run without detours would show how much a player gains.
2. **Daily reward card opened during play (fixed).** It covered the centre of the phone screen until
   closed. `DailyController` showed it on a 2 s poll once the quiet minute had passed, whatever the
   player was doing. It now also waits while the player is busy: Thaw focus, own runner out
   (`CatchController.chasing()`), or a HUD panel open. The FTUE chip and hand also hide while the
   player's runner is out.
3. **AC2 data point for the owner:** median Common catch from release is 2.8 s with this bot; the
   ring alone takes 1.5 s. "Kept" needs a median of 1-2 s on the phone, so as tuned today the chase
   likely misses that bar unless the approach shrinks (finding 1) or the net radius grows.
