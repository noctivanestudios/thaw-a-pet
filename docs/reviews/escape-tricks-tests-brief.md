# Escape tricks (spec rev 167): tests brief for Codex

Branch `feat/escape-tricks` (from `integration-10` 8d746db). Owner rule 2026-12-10: Claude writes the tests and Codex judges them. Please judge whether these tests really lock what spec rev 167 promises, and whether any of them can pass while the promise is broken.

## What rev 167 promises

From design/GAME_SPEC.md §2 R19 and R27, and from features CAT-03-AC7, CAT-04-AC1, CAT-04-AC5 and ZON-02-AC4.

The owner said on 2026-12-10 that the dodges and teleports are "not even felt in a chase". Later the same day the owner decided that the blink is far and predictable, and the dig short and unpredictable. Rev 167 changes five things.

**1. Dashes may run over the walk.**
- A dash may run up to `CatchLogic.TRICK_OVER` (8 studs/s) over `CatchLogic.walkOf`.
- The dashes are the sprint, the Heavy's charge, a cut, the Flyer's swoop and a vault's leap.
- Nothing else may beat the zone's walk (`speedCap`).
- `walkOf` reference:
  - The zone's walk for an owner whose Speed (`World.ownerWalk`, from `Movement.walkSpeed`) is at the zone's level.
  - For each Speed level behind, a third of the way down to the pet's top speed (`DASH_BEHIND` = 3). So 3 levels behind gives top + 8.
  - With no `ownerWalk` (most tests): the zone's walk.
- Why the scaling: against the zone's walk for every owner, the full `catch_sim --check` failed CAT-03-AC9. The 3-levels-behind chaser in zone 2 saw 0.66 block orbits a minute (limit 0.5).
  - A smoothed owner pace was tried first. It weakened dashes in zones 4-8 below the felt floor, because a geared owner who trails the pet runs at the pet's pace.
- A cut runs only where its dash ends with `CUT_ROOM` = 6 studs inside the leash and the zone.

**2. Each trick must be felt.**
- When it fires, each trick must open a median gap of at least 5 studs; a blink must open at least 15.
- The pursuer is an owner at the walk who aims where the runner was 0.25 s ago.
- Exceptions:
  - The Zigzagger in zones 1 and 2 is held to 5 studs only against a 0.45 s look.
  - The dig has no gain floor. The owner wants it short and unpredictable, and the player's skill is to follow its mound.

**3. Each trick must move the runner visibly.**
- Blinks jump 18 to 24 studs, and the median is at least 20.
- A zigzag moves at least 12 studs and a leap at least 10 (medians).

**4. The dig is short and unpredictable.**
- It moves 12 studs in two 6-stud legs. The second leg is turned 50-100° to a side it picks at random.
- Each leg is a clear line, and it never surfaces nearer the owner than where it went down.
- Where a pop-up hidden from the owner fits (the line from the pop-up back to the owner is blocked), it takes it.
- Its pop-up is never sent ahead: `state()` returns no mark for `dig`.

**5. The catch must stay fair.**
- Over each trick's own interval, a sprinter, charger, Zigzagger or Flyer covers no more than the walk.
- The ring maths is unchanged.

## The tests

### New: `tests/EscapeFelt.spec.luau`

Run it offline with `lune run tools/sim/run_specs.luau --dom EscapeFelt.spec`. It takes about 40 s.

**The harness, `pursue`:**
- There is no net and no ring.
- The owner moves at `speedCap(zone gear)` straight towards the runner position seen `SEE` = 0.25 s earlier. This is catch_sim's `direct` bot. No `ownerWalk` is set, so it is a geared owner.
- The leash follows the runner, `space` is the zone's chase space, and each pursuit lasts 24 s (under `TIRE_AFTER`).
- A trick's gain is the gap on the tick the trick ends minus the gap on the tick before it starts.
- A trick ends when `r.trick` reaches 0 (burst) or when `r.act` changes (act tricks).
- For the vault, low fences 2-3 studs high cross the flee line every 18-30 studs. The owner walks through them, like a player who jumps a fence that low.

**The tests in it:**
1. Median gain of at least `FELT` = 5 studs per trick and zone, with at least 12 tricks in 16 pursuits.
   - Blinks must reach 15.
   - Covered: runner burst, heavy charge, flyer swoop and vault in zones 1, 4 and 8; trickster zigzag in zones 4 and 8; blink in zones 3, 4 and 8.
2. The trickster zigzag in zones 1 and 2 must reach at least 5 against a 0.45 s look (`HUMAN`).
3. Displacement:
   - Every blink jump is within [BLINK_MIN − 1, blink + 1], and the median is at least 20. This uses its own held chase in zone 4.
   - It asserts `tune.blink == 24` and `BLINK_MIN == 18`.
   - Every dig comes up between 2 × 6 × cos(100°/2) − 0.5 and 2 × 6 × cos(50°/2) + 0.5 studs from where it went down.
   - The median zigzag moves at least 12 studs and the median leap at least 10, in zones 1, 4 and 8.
4. Fairness, with the owner held 5 studs behind:
   - Zones 1, 2, 4, 6 and 8; runner, heavy, trickster and flyer.
   - Over every window of `every / trickRate` seconds, the runner's average speed must be at most `cap`.
   - There must be at least 10 trick starts in 60 s.
5. **The gear-scaled reference** ("rev 167 fair: a dash runs over the zone's walk, less for an owner behind on Speed"):
   - `walkOf` for `ownerWalk` of 0, 3 levels behind, 1 level behind, at the walk and over it. It also checks no `ownerWalk` gives the walk.
   - A sprint reaches `walkOf + burstOver` (± 0.6) for no ownerWalk, a geared owner, 1 level and 3 levels behind.
6. **The dig** ("rev 167 dig: two legs with a turn to a random side; up behind cover where it can"), calling `CatchLogic.tryDig` directly:
   - Open ground, 40 seeds:
     - Each leg is 6 studs.
     - The turn is within 50-100°.
     - It is never nearer the owner.
     - Both sides occur at least 10 times.
   - With a post between the owner and the 50° pop-up to the +X side, every seed comes up hidden from the owner.

### Changed tests

**`tests/Escape.spec.luau`:**
- **Vaulter:** `land / dur <= cap + TRICK_OVER` (was `<= cap`). Also checks `land <= VAULT_LEAP_MAX`.
- **Blinker:** the rev 40 average-speed bound is replaced:
  - The mark is at most `blink + shimmer run + one tick` from where the tell began.
  - The jump itself is within [BLINK_MIN − 1, blink + 1].
- **"rev 167: no style or twist covers more than TRICK_OVER over the zone's walk in any second"** (was the rev 40 walk test):
  - `r.speed` may exceed the walk only in the states burst, cut, vault and dig, and never by more than `TRICK_OVER`. A dig begun mid-sprint keeps the sprint's speed.
  - The 1 s windows skip blinks and dig ticks.
- **ZON-02-AC4** (renamed "... 12 studs in two clear legs with a turn"):
  - `dist == 12`, `turnMin == 50`, `turnMax == 100`.
  - Both legs are 6 studs (float32 tolerance 1e-3) and both are clear by the box probe.
  - The turn is within limits, and `state()` returns no mark.
  - The hidden time equals `hide`, and the pop-up is between the near bound and 12 studs (+ one tick) from where it went down.
  - A wall across its line is never dug through. Beyond 10 studs it never digs.
- **ZON-08-AC2:** the base accel and turn are measured with the owner beyond the Runner's `burstNear`, so a dash does not start during the measurement.

**`tests/CatchLag.spec.luau`:**
- A fourth chase, "sanctum dash zone net", runs at walk + TRICK_OVER (57.6 studs/s) with an owner 1.3 times as fast.
- Every jitter link must have no covered-but-out-of-range tick, the draw lag within its cap and the off-path bound. This is CAT-03-AC8 at dash speed.
- It first failed on the draw-lag cap. Snapshots 0.1 s apart at 57.6 studs/s are 5.8 studs, and on jittery links more than `SnapshotLogic.CUT` (6 studs). That drew them as false jumps.
- Fixed in `SnapshotLogic.push`: a gap is a jump only past `max(CUT, CUT_SPEED x dt)`, with `CUT_SPEED` = 70 studs/s. The server's blink counter still marks every blink.

**`tests/Catch.spec.luau`:**
- **New "rev 167: a dash between poses glides; a blink-length jump in one tick still jumps"** (SnapshotLogic).
- **"CAT-03 rev 167 dashes run at most TRICK_OVER over the zone's walk; nothing else beats the walk"** (was rev 40):
  - Every archetype in every zone.
  - Outside burst, cut and vault, `r.speed <= cap`.
  - The highest speed is at most `cap + TRICK_OVER`.
  - The runner and the heavy reach `cap + burstOver − 0.5` (no `ownerWalk`).
- **"CAT-03 tricks ... blinker never blinks into a wall":** the wall is now 22 studs ahead (was 9), because a blink is 18-24 studs or none. It still checks the blinker never lands past the wall and does blink.
- **"CAT-03 runners are faster further out":** the Heavy step test keeps its owner beyond `burstNear`, so it measures the run rather than a charge.
- **"audit #11 short blink":** it still checks the snapshot jump for a jump shorter than `SnapshotLogic.CUT`. It no longer asserts `>= BLINK_MIN`.

### Sim changes (`tools/sim/catch_sim.luau`)
- `World.ownerWalk` is the bot's own walk, as Systems/Catch does. `--behind 3` gives the slower reference.
- `--marks`: the lead and cut bots run to a blink's mark once they see it.
  - It is off in the gates. An owner who runs past the pet to its mark swings the pet's bearing round them by half a turn, which the paths gate counts as half an orbit of the owner.
  - It is used for the predictable-blink sweep.

## Where I would doubt these tests

- **The owner is a simple model.**
  - In straight flight, the harness's direct bot trails at about the runner's speed × its look, a fixed distance.
  - That is why the zone 8 Flyer swoops only about once per pursuit (zigNear 6 is less than a trail of about 10 studs). The test needs 16 pursuits to reach 12 swoops.
  - catch_sim `--felt`, which has a real leash and obstacles, counts more swoops per chase.
- **Medians, not minimums.** A quarter or more of the tricks can gain less than 5. The sim's p25 is in `C:/Noctivane/Sandbox/thaw-a-pet/escape-tricks/after/*.md`.
- **The fairness margin in zone 1 is thin.** The runner's worst window is 15.93 studs/s against a walk of 16.0.
- **Tired runners are excluded from the felt tests.** Past 25 s a dash is ×0.7. The sim's pooled medians include tired dashes in long chases, so they are lower than the harness's.
- **The vault fences run only along Z.**
  - The fence probe treats each fence as two planes across the line.
  - Diagonal geometry is covered by `Escape.spec` boxes and the CatchEngine spec in Studio (CAT-04-AC3).
- **Everything is deterministic.** Seeds are fixed. A tuning change can move a median across a threshold without any behaviour bug.
  - The offline `Random` is an xorshift whose first draw from a small seed is near 0. The dig test discards one draw, otherwise every seed would pick the same side.
- **The thresholds were set after measuring.** The floors are the owner's (5; 15 for a blink), not the measured values. Margin is thin for the zone 1 vault (median 5.3).
- **The paths gate is a small sample.**
  - It runs 6 chases per style per zone. Its cut zone 4 owner orbits read 1.83 against a limit of 2.
  - At 30 chases per style the same cell read about 1.5.
  - The dig's "behind cover" choice and the gear scaling have no Studio evidence yet.

Measured with `REPORT = true`, direct bot, geared owner (median gain in studs):

| Trick | Zone 1 | Zone 4 | Zone 8 |
|---|---|---|---|
| Runner sprint | 9.1 | 13.7 | 18.5 |
| Heavy charge | 13.6 | 18.6 | 24.2 |
| Zigzagger zigzag | 6.0 with a 0.45 s look (zone 2: 9.0) | 8.4 | 15.4 |
| Flyer swoop | 8.3 | 13.2 | 25.0 |
| Blink | 20.1 (zone 3) | 19.8 | 17.8 |
| Vault | 5.3 | 8.7 | 9.4 |

The fair-window worst cases: runner 15.93 against a walk of 16.0 in zone 1, and 38.6 against 49.6 in zone 8.

## Not covered offline

- **The Studio feel.** Re-measure these in Studio, as in the G4 report:
  - The puff on a sprint start.
  - The square blink mark and post 24 studs out at phone size.
  - The blocky dig mound following the pet round its turn, and surfacing behind props.
  - Vault landings up to 24 studs on in the real world.
- **The server hurdle's `minLand` raycast path** (`Systems/Catch.makeHurdle`). This is the CatchEngine spec in Studio.
- **`Movement.walkSpeed` as `ownerWalk`**: only the sim exercises it, through the bot's walk.
