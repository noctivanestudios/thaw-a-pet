# OVH-01 notes: overheat meter, part A (with OVH-04 and OVH-05; code and offline tests; Studio pending)

GAME_SPEC R42, R43, R45, §3 Overheat and tool power, §8 Overheat and power, §12 ThawOverheat / ThawHeat;
spec rev 106, rev 109, rev 114 (this branch: R42–R45 folded into R3, R4, R14 and §4; OVH-01..04 depend on
TRC-03). Build round 2026-12-05, overheat agent, branch `worktree-agent-a43186dcc4a33786e`, offline, no
Studio. Plan status unchanged (the coordinator runs `game-plan.mjs`). Part B (power modes, OVH-02) is on
main; part C (OVH-03: tool rows, talents, huddles, Frost aura) comes next.

## What was built

- **Numbers:** `EconomyData.json` `overheat` (slip 0.25, rates 1 / 2 per s from 0.75 s, trace 0.35 a unit,
  moving 0.4 units/s, capacities birch 0 .. sanctum 3, cooldown 4, recovery memory 60, brittle 100,
  shatter 1000, brittle contact 0.1, pet and total stat caps, Frost aura cap 0.2, sync gap 2 %, wire max
  1.5).
- **Pure:** `Logic/OverheatLogic`: `stats`, `none`, `zoneCapacity`, `band`, `tool`, `fromWire`, `mode`,
  `meter`, `cost`, `excursion` (Emergency Cooling vents once), `inside`, `trace`, `clearFeedback`,
  `fraction`, `drifted`, `snapshot` / `restore`, `keep` / `mapLine` (Thermal Recovery), `wireOk`.
- **TraceLogic:** `setTool(s, tool, speed)`, `setMode(s, mode)` (seconds per spot from the Normal `base`,
  corridor and overheat factors, burst share), `band`, `inCorridor`, `corridor`, `serverCorridor`,
  `drawnHalf`. The meter steps in `sample` / `replay` only: an excursion off every drawn line's corridor
  while moving (rev 105's slip grace counts as on the line, then R42's free 0.25 s), tracing credit while
  moving, nothing while still, lifted or on a closed line; no melt or cost after the overheat. R45: brittle
  lines close after 0.1 s of gathered contact, shatter cracks on the first face sample, Core Ice is never
  brittle. R43: a layer melted only in Overdrive bursts at 75 % closed (`odLast` for the Forge
  achievement); a shared tool never bursts early. Snapshots carry tool, speed, base, mode, meter, purity.
- **BeamLogic:** the report queue keeps each sample's mode; `take` splits reports by contact and mode.
- **Server:** `Systems/Overheat` (cooldowns per player and block, Thermal Recovery memory, `fail`,
  `cracked`, QA). `Systems/Ice`: `TraceBegin(…, power?)` / `TraceUpdate(…, power?, heat?)` validated (int
  1..3 via Validate, `Power.allowed` → `power`, `OverheatLogic.wireOk` → `args`); `startAttempt` fixes the
  tool (zone, kind, `thaw.ratio`, stats, shared) at the reservation, a helper's join and Core Ice; each
  report replays in its mode with the contact ≤ `serverCorridor`; `Power.beamTime(…, mode)`; at 100 %
  `overheated` (reserver: `setReservation(nil)` + `resetProgress`; helper: `dropHelper`); meter drift →
  `countReject("meter")` + `traceSync`; `cooldown` refusals on TraceBegin and `Ice.canCharge`; crack →
  `ThawHeat` and `Power.burst` when `odLast`. Guard QUIET `cooldown`; Analytics `ThawOverheat`, `ThawHeat`.
- **Client:** `BeamController` melts each sample in `PowerController.mode()` (hooks set by
  PowerController: `setPowerHooks`), sends mode and the predicted meter share, replays re-syncs per report
  mode, feeds `PowerController.setMeter` each frame (nil with no meter), tints the beam orange on a slip and
  red-orange while a sweep costs, stops the beam on Notify "overheat" and leaves focus after 0.4 s, and
  refuses to enter a cooling block (ring pulse). `Controllers/OverheatController` (placeholders): the grey
  draining ring round the chip, steam burst on `Overheated`, frost burst + refreeze crackle on `Restored`.
- **Notes.MECHANICS.overdrive = true** (the achievements agent owns the note's text).

## Hooks for part C (OVH-03): inputs with neutral defaults

- `Systems/Overheat.setStatsSource(fn(player) -> { cooling, limit, precision, recovery, emergency, mastery })`:
  the Upgrades rows plus pets; the result passes through `OverheatLogic.stats({ rows = … })` (caps). For the
  full R44 combination call `OverheatLogic.stats({ pets, rows, aura })` inside the source and return it.
  Neutral until set (`OverheatLogic.none()`: every stat 0).
- Stats are fixed per attempt (`Overheat.toolFor` at `startAttempt`); they reach the client in the tool
  snapshot of every `traceSync` (the client predicts with neutral stats until the first sync, and no report
  goes out before it).
- Effects already wired: Cooling (cost × (1 − cooling)), Overheat Limit (capacity × (1 + limit)), Precision
  (corridor via `PowerLogic.corridor`, ≤ ×1.8), Thermal Recovery (kept share), Emergency Cooling (one vent),
  Overdrive Mastery (Overdrive penalties). The merged save skill is Emergency Cooling (rev 109).
- The bar's Emergency Cooling "blue burst" and the cost hiss / smoke puffs are not drawn yet (§8).

## Verification (offline)

- `lune run tools/sim/run_specs.luau Overheat.spec`: 22 passed (AC1 sweeps, still pause, corridor of open /
  closed / dim / held lines, slip grace, tracing, mode × Cooling, capacities, worked example 1.85 s,
  Emergency Cooling, overheat stop, AC2 replay parity and bank, AC4 keep / map, AC5 wire, OVH-02-AC1
  burst / mixed / shared, OVH-02-AC7 `odLast`, OVH-04-AC1 bands / brittle / shatter, re-sync).
- `OverheatEngine.spec`: 5 tests, skip offline (need Play; two need 2+ players).
- `lune run tools/sim/trace_sim.luau --only overheat --check`: PASS (numbers in DECISIONS rev 114; rates in
  `tools/sim/out/overheat_rates.json`, not committed).
- `node tools/rbx-check.mjs`: PASS. Merge gate: see the handoff report.

## Studio checklist (not run: no Studio in this round)

1. Overheat per zone and mode with a real mouse and a phone (Device Simulator 667x375): Amber..Sanctuary,
   Low / Normal / Overdrive; the bar fills on sweeps off the lines, eases down while tracing, stays still
   when holding or releasing; no bar in Birch, on Core Ice, brittle and shatter blocks.
2. `QA heat(nil, 95)` on an Amber Medium, sweep 1 s: Notify overheat, toast "Overheated", steam, frost,
   focus ends after the flash; block whole and free; ring drains 4 s; pressing it pulses; another block
   opens at once. 2 clients: B takes it at once; A's TraceBegin within 4 s is refused `cooldown`.
3. Thaw Charge on a cooling block: refused `cooldown`, no token spent.
4. `QA toolStats(nil, { recovery = 0.4 })`, overheat at ~50 %, re-begin after 20 s: starts at ~20 %; after
   61 s: whole; another player's crack drops it.
5. Co-thaw (3 clients, Grotto Titan): B's overheat ends only B; A's resets the block; A in Overdrive: no
   early burst while helped. Core Ice: no meter, no overheat, modes change each tracer's speed only.
6. Brittle (zone 7 heater in Birch / Amber): one stroke closes the lines it touches; shatter: a press
   cracks; no bar; reveal and catch unchanged.
7. Run `OverheatEngine.spec` (QA `runTests`) solo and with 2–3 clients.

## Evidence lines (paste after the Studio run; fill the bracketed parts)

- `OVH-01-AC1 --evidence "Overheat.spec 22/22 offline (lune run tools/sim/run_specs.luau Overheat.spec)"`
- `OVH-01-AC2 --evidence "trace_sim --only overheat --check PASS: parity 0/3360 off, steady 0/140, chaos desktop >=95 %, phone >=70 %"`
- `OVH-01-AC3 --evidence "OverheatEngine.spec AC3 [pass] + Studio 2-client run [date, screenshots]"`
- `OVH-01-AC4 --evidence "Overheat.spec AC4 unit + OverheatEngine.spec AC4 [pass]"`
- `OVH-01-AC5 --evidence "Overheat.spec AC5 unit + OverheatEngine.spec AC5 [pass]"`
- `OVH-01-AC6 --evidence "OverheatEngine.spec AC6 (ThawOverheat once) [pass]; ThawHeat zone 4 crack [Studio]"`
- `OVH-04-AC1 --evidence "Overheat.spec OVH-04-AC1 bands, brittle, shatter 3/3"`
- `OVH-04-AC2 --evidence "OverheatEngine.spec band test [pass]"`
- `OVH-05-AC1 --evidence "OverheatEngine.spec OVH-05-AC1 (3 clients) [pass]"`
- `OVH-05-AC2 --evidence "OverheatEngine.spec OVH-05-AC2 [pass]"`

## Open

- R42's slip reading gives up to 0.5 s free after leaving a held line (DECISIONS rev 114): owner playtest.
- AC6's ThawHeat for a zone 4 crack and the brittle no-event case are code-checked, not engine-tested.
- Placeholder visuals (ring, steam, frost); no hiss or smoke sounds yet (no verified sound ids).
