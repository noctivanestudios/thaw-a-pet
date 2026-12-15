# ZON-06 notes: Overdrive and the Forge warm vents (code and offline tests; Studio pending)

> Spec rev 106 / OVH-02 (2026-12-05): the Overdrive half below is retired (`Systems/Overdrive`,
> `Logic/OverdriveLogic`, `Logic/OverdriveLayout`, `Controllers/OverdriveController`, `EconomyData.overdrive` and
> their tests are gone; see `docs/notes/OVH-02.md`). The Forge vents stay, moved unchanged to `Systems/Vents`
> and `Logic/VentLogic` (`EconomyData.vents`); their tests are `Vents.spec`, `Power.spec` (ZON-06-AC3) and
> `PowerEngine.spec` (ZON-06-AC3 engine).

GAME_SPEC R30 (rev 39, tap mark 25 since rev 44), R14 (speed factor), §8 (button, input map), §12
(`OverdriveUsed`, `OverdriveOverheat`), §13 (one remote, `Overdrive()` <= 2/s). Build round 2026-12-05,
Overdrive agent. No spec revision (95 unused). Plan status unchanged (the coordinator runs
`game-plan.mjs`).

## What was built

- `Logic/OverdriveLogic` (pure): the meter (12.5 per accepted heating second, heater 5+), tap at 25
  (x1.5 for 4 s; a second tap restarts the 4 s, never stacks), overheat at 100 (1.5 s, then 0), reset,
  `warmAt` (14 studs, horizontal), the ring the button draws. Numbers: `EconomyData.overdrive`
  (new keys `ventRadius` 14, `ventMult` 1.2; the existing ones already matched the spec).
- `Systems/Overdrive` (server): one state per player in server time; publishes `OdMeter`, `OdUntil`,
  `OdStallUntil` on the player; `Overdrive()` through `Guard.on` (rate 2, burst 3, no specs, so extra
  arguments are ignored); refusals `od trace` / `od heater` / `od meter` / `od stall` are quiet (no
  toast; the button only fires when ready). The "charge Overdrive" note event at the tap mark,
  `OverdriveUsed` (value = meter, field = zone) and `OverdriveOverheat` (field = zone). Vents are read
  from the built world (tag `WarmVent`, attribute `Biome`); `placed` sets the block attribute `Warm`
  once at spawn; the `warm` catch flag feeds `Notes.catchFlags`. QA: `overdrive(userId, meter?)`,
  `vents()`.
- `Systems/Ice` hooks (speed path only): `Ice.speedFor(player, block)` is the one multiplier hook
  (`Overdrive.flags` adds `overdrive` / `warm` to the perk flags; `Config/Modifiers` entries `overdrive`
  1.5 and `warmVent` 1.2, inside the x40 cap through `StatLogic`); `refreshSpeed` re-times the reserved
  block when a boost starts or ends (new `need`, traceSync); samples are dropped while stalled; the meter
  fills from the replay's `used` seconds (heating time, never the scaled progress); TraceEnd resets it.
- `world/Vents.luau`: six vents (clumps of 3, 2 and 1) on the Forge's open ground, own Random stream
  (seed + 61), after the frost caps, through the zone's decor rule; each a basalt mound with uneven rim
  stones, a neon core under a grate and a soft light (PropKind `WarmVent`). Warm disks cover 3.4 % of
  the Forge floor between the side keeps (the economy model assumes 4 % of blocks; blocks avoid the
  path and gates, so the block share is close).
- Client: `Controllers/OverdriveController` (button 64 px with a 16-segment ring: dim below 25, heat
  colour from 25, red from 80 and while overheated, warm plate during a boost); `Logic/OverdriveLayout`
  (bottom-right above the jump keep box; left of the jump box where the player list reaches down to it;
  above a bottom toast line on narrow desktop windows); `InputController` context "Overdrive" (F and
  ButtonY, priority 300, not sinking: F still thaws while held); the flame mark on a warm block's chip
  (`IceController`, Kit flame icon, 12 px after the rarity line); the beam neither shows nor melts while
  `OdStallUntil` is ahead (`BeamController.step`, one guarded line).
- `Config/Notes` `MECHANICS.overdrive` and `warm` are true: "Charge Overdrive" and "Thaw a warm block"
  are live. `tests/Notes.spec` now derives its hidden set from `MECHANICS`.

## Offline evidence (2026-12-05)

- `lune run tools/sim/run_specs.luau Overdrive.spec Charge.spec Notes.spec`: 10 + 3 + 14 pass.
- `lune run tools/sim/run_specs.luau --dom Vents.spec World.spec`: 4 + 23 pass (six vents, Forge only,
  tagged multi-part props, VENT_GAP, warm share 3.4 %; whole-world PlacementLint, ConnectLint,
  CoplanarLint, SpatialAudit, determinism).
- `node tools/rbx-check.mjs`: PASS. Merge gate on 8a6413a (main 523d722 merged): plan validate ok,
  trace_sim, catch_sim, economy_sim `--check` and economy_model (26/26) pass; DOM specs 674 passed, 37
  failed, 102 skipped, no new failure against `dom-baseline-625f26a.txt`. The engine specs
  (OverdriveEngine 5, Qlt03Engine 3) skip offline.

## Studio checklist

1. `QA:Invoke("runTests", nil, "OverdriveEngine")`: 5 cases (AC2 extra args, rate, no trace, restricted
   tap with attributes and analytics, heater 4 refusal and the 100 stall; AC3 vents per zone and x1.2
   within 14 studs). Also `World`, `Vents` and `Thaw` in Play.
2. Playtest, desktop: `QA:Invoke("set", nil, "heater", 5)`, `unlockAll`, walk into the Forge. Look for
   the six vents (two clumps and a single, glowing, nothing floating); a block near one shows the flame
   after the rarity word; `vents()` lists them and the warm blocks. Thaw a Large block: the ring fills
   (dim, then orange from 4 segments), press F: the plate turns warm for 4 s, the lines melt faster, F
   held still thaws. Keep heating past 100: the ring turns red, the beam stops for 1.5 s, then the ring
   is empty. Gamepad: Y taps.
3. Phone 667x375 (Device Simulator): the button sits bottom-right above the jump button, 12 px from it,
   EXIT bottom-left; nothing overlaps the toasts at the bottom centre; the flame mark on a far chip is
   readable. Tablet (Fire HD 10 frame): the button moves left of the jump button.
4. Field Notes: "Charge Overdrive" ticks at the tap mark; "Thaw a warm block" on the catch of a warm
   block's pet (not for a Thaw Charge prize).
5. Console: no `[Guard] Overdrive handler error`; `ActionRejected Overdrive` lines are absent (quiet).

## Evidence lines

- `--evidence "ZON-06-AC1=Overdrive.spec (offline, 2026-12-05): meter 12.5/s from heating seconds only, tap at 25 empties it and gives x1.5 for 4 s (restart, no stack), below 25 and heater 4 refused, 100 stalls 1.5 s then 0, focus end resets; StatLogic cap 40 holds with every thawSpeed flag plus a x100 entry"`
- `--evidence "ZON-06-AC2=OverdriveEngine.spec [Studio]: extra args ignored (od trace both calls), 20 calls at one clock drop 17, no active trace refused, restricted account taps at 30 (OdMeter 0, OdUntil +4 s, OverdriveUsed logged)"`
- `--evidence "ZON-06-AC3=Vents.spec + World.spec (offline --dom, 2026-12-05): 6 WarmVent props in the Forge only, PlacementLint/ConnectLint/CoplanarLint pass; Overdrive.spec warmAt 14 studs, x1.2 within 2 %; OverdriveEngine.spec [Studio] Warm block 12.7 studs from a vent x1.2, a cold one not"`
- `--evidence "ZON-06-AC4=Overdrive.spec layout on 13 device frames (offline): 64 px bottom-right, >= 12 px from EXIT, touch boxes, chat, player list, top band and toast; Notes live [Studio: phone and desktop screenshots pending]"`
