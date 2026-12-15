# ECO-01 notes: AC3 walking report (Hooks agent, 2026-12-05)

> Closed 2026-12-09 (spec rev 162) against revisions 156-161: current numbers, evidence and findings in
> `docs/notes/ECO-CLOSE-2026-12-09.md`; the tables below are history.

ECO-01-AC3 asks for the walk from pen slot 1 along the chain's centre line to each zone entry at the
free profile's median Boots level when that zone unlocks (level 0 for zone 1) and at max Boots
(29.5 studs/s), with one-way trips over 60 s listed for the owner. The column was missing.

## What was built

- `tools/sim/economy_sim.mjs` "Walking from pen 1": per zone, runs that unlocked it, the median Speed
  level at the unlock (counted from each run's purchase log, no model change), the one-way walk to the
  entry at that level and at max Speed (the middle-of-zone columns stay); a list of trips over 60 s
  under the table and in the Summary. Reported, not gated: `--check` is unchanged and passes.
- `docs/ECONOMY_SIM.md` regenerated (`node tools/sim/economy_sim.mjs --check --md docs/ECONOMY_SIM.md`).
  No price, speed or other number changed (AC2's and AC3's retune calls are the owner's).

## Result before rev 100 (free profile, 200 seeds, gate runs; Speed 0-30 at 16 + 0.45 x level)

| Zone | Entry (studs) | Boots at unlock | One way at that level | at max |
|---|---|---|---|---|
| 1 birch | 191 | 0 | 12 s | 6 s |
| 2 amber | 655 | 3 | 38 s | 22 s |
| 3 coral | 1119 | 7 | 58 s | 38 s |
| 4 pine | 1583 | 11 | 76 s | 54 s |
| 5 forge | 2047 | 15 | 90 s | 69 s |
| 6 grotto | 2511 | 19 | 102 s | 85 s |
| 7 polar | 2975 | 23 | 113 s | 101 s |
| 8 sanctum | 3439 | 29 | 118 s | 117 s |

Over 60 s: zones 4-8 at their unlock level, zones 5-8 even at max Speed.

## Owner's call (2026-12-05): more Speed levels, spec rev 100 (Speed levels agent)

The owner chose "Більше рівнів Speed" (`design/owner-input/2026-12-05-speed-and-wishlist.md`). AC2 is
settled by rev 97 (waits over 4 min accepted for the build round). Full reasoning, alternatives and the
before/after table: `design/DECISIONS.md` "spec revision 100".

- Speed (Boots) 0-48, walk 16 + 1 x level (64 studs/s at 48; was 0-30 at 16 + 0.45 x level); price
  60 x 1.6135^level, the old curve sampled 1.6 times as densely. Boots counts as level / 1.6 against the
  zone gear (`CatchLogic.bootsGear`, `speedCap` 16 + 1.6 x gear).
- Runners keep their speeds; the ring's run-up allowance went 0.6 -> 1.1 s a zone so chases still rise
  with the zone (catch_sim gate).
- `economy_sim --check` now fails on any one-way walk to a zone entry over 60 s.
- Saves keep their level (no schema bump); above 48 clamps to 48.

## Result after rev 100 (free profile, 200 seeds, gate runs)

| Zone | Entry (studs) | Boots at unlock | One way at that level | at max (64) |
|---|---|---|---|---|
| 1 birch | 191 | 0 | 12 s | 3 s |
| 2 amber | 655 | 4 | 33 s | 10 s |
| 3 coral | 1119 | 10 | 43 s | 17 s |
| 4 pine | 1583 | 17 | 48 s | 25 s |
| 5 forge | 2047 | 23 | 52 s | 32 s |
| 6 grotto | 2511 | 29 | 56 s | 39 s |
| 7 polar | 2975 | 39 | 54 s | 46 s |
| 8 sanctum | 3439 | 46 | 55 s | 54 s |

Over 60 s: none. G1 free medians: zone 2 5.9 min, 3 15.3 min, 4 32.9 min, 5 62.9 min, 6 2.10 h,
7 3.94 h, 8 8.47 h. Catch (`lune run tools/sim/catch_sim.luau --runs 30 --check`, PASSED): gear-matched
Common 6.8, 6.9, 7.9, 8.9, 10.3, 11.8, 13.4, 15.0 s; every chase caught, also 3 gear levels behind;
0 stuck runners, 0 ticks inside an obstacle.

## Evidence lines (offline parts ready; ECO-01 closes after the Studio checklist below)

- `--evidence "ECO-01-AC1=node tools/sim/economy_sim.mjs --check: check PASSED, 200 seeds per profile; free medians inside every §1 window (G1 10/10: zone 2 5.9 min .. zone 8 8.47 h); all-passes reported; no balance above 1e15"`
- `--evidence "ECO-01-AC3=economy_sim --check PASSED (walk gate on); docs/ECONOMY_SIM.md 'Walking from pen 1': median Speed at unlock 0/4/10/17/23/29/39/46, one way to the entry at that level 12-56 s and at max Speed (64 studs/s) 3-54 s; no trip over 60 s; owner's call DECISIONS 2026-12-05 spec revision 100"`

## Studio checklist (rev 100, not run: this round was offline)

Run on a dev-data server; set Speed with the QA command (`setForQA` boots). Record numbers, not "fine".

1. Walk each zone at the new speeds, desktop 1920x1080 and a 667x375 phone (Device Simulator): from pen
   slot 1 to each zone entry at Speed 0, at the table's median level and at 48. Time the one-way walk with
   a stopwatch or `os.clock` on arrival; it should be within about 10 % of the table (turns add a little).
2. Humanoid.WalkSpeed on the server: 16 at 0, 17 at 1, 18 at 2, 64 at 48 (71.68 with full Sure-foot
   followers); the same after a reset (LoadCharacterAsync).
3. Speed card: '16.0 -> 17.0', '17.0 -> 18.0', at 48 'Walk speed 64.0 studs/s (max)' with MAX; another buy
   refused, Coins unchanged (UPG-01-AC4 re-check).
4. Jump and slope feel at 64: a running jump (about 33-35 studs, default jump) does not clear a zone wall
   or frost barrier into a locked zone; ramps and slopes do not launch the character; stepping off a ledge
   does not fling. Compare with Speed 0 and the old top (Speed 13-14 = 29-30 studs/s).
5. Movement sanity (R21): walking, jumping and turning at 64 for 2 minutes in every zone never trips the
   movement check (no rubber-band, no server warning in the console).
6. Camera: at 64 the default camera keeps up on desktop and phone (no lag behind the character, no clipping
   into walls on turns between zones).
7. Slick ice in Polar: at 64 the slide stays controllable and stops before the zone edge.
8. Followers keep up: a full follower line follows at 64 without snapping every few seconds (FOLLOW_SNAP
   40 studs) and without pets left behind at zone boundaries.
9. Catch feel at the zone's expected Speed (gear x 1.6): a Common runner in Birch, Pine and the Sanctuary
   is caught in roughly the catch_sim times above and the owner can overtake it but still has to stay on
   it for the ring.
10. Engine specs in Studio: Upgrades, Movement, CatchEngine, Slick pass.
