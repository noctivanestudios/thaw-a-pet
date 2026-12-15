# OVH-02 notes: power modes, part B (code and offline tests; Studio pending)

GAME_SPEC R43, §3 Overheat and tool power (Power modes), §5 `settings.power`, §8 Overheat and power,
§12 ThawModes, §13; spec rev 106 and rev 109 (owner answers: Overdrive opens with the Forge, "Overheat
Limit", switching any time, Emergency Cooling stays merged). Build round 2026-12-05, power modes agent,
offline, no Studio. Plan status unchanged (the coordinator runs `game-plan.mjs`). Part A (TraceLogic, the
replay, the trace remotes' `power`) and part C (tool rows, talents, sims) are other agents' work.

## What was built

- **Overdrive retired (OVH-02-AC3).** Deleted `Systems/Overdrive`, `Logic/OverdriveLogic`,
  `Logic/OverdriveLayout`, `Controllers/OverdriveController`, the `Overdrive()` remote, `OdMeter`,
  `OdUntil`, `OdStallUntil`, `EconomyData.overdrive`, the `overdrive` thaw speed modifier, the Guard
  `od ...` reasons, `OverdriveUsed` / `OverdriveOverheat`, the F / ButtonY Overdrive action, the beam's
  stall check and the Ice refresh hook (nothing changes speed mid-thaw any more). F only thaws.
- **Forge warm vents kept (ZON-06).** Moved unchanged to `Systems/Vents` (`loadVents`, `vents(zone)`,
  `placed`, `flags`, the Notes `warm` catch flag, QA `vents`) and `Logic/VentLogic` (`warmAt`, TAG,
  RADIUS 14, MULT 1.2 from `EconomyData.vents`). `Ice.speedFor` and `Ice.chargeAllowed` unchanged in effect.
- **Modes, pure:** `Logic/PowerLogic` (numbers in `EconomyData.power`): `isMode`, `toWire`, `fromWire`,
  `opens` (low "amber", overdrive "forge"), `unlocked`, `available`, `showsControl`, `sanitize`, `check`,
  `step`, `forKey`, `multipliers(mode, mastery)`, `corridor(mode, mastery, precision)`, `meltSpeed`,
  `scaleNeed`, `bar(heat, capacity, reducedMotion)`, `tally` / `addTime` / `rows`.
- **Server:** `Systems/Power`: `get`, `allowed`, `use`, `set` (PowerSet handler), `onChanged`,
  `beamTime`, `flush` (ThawModes at leave), `tallyOf`, `burst`; QA `power(userId?, mode?)`. Remote
  `PowerSet(power: int 1..3)` through Guard (4/s, burst 6, "args" / quiet "power"; no attempt-state check:
  switching mid-attempt is allowed). Ice adds `Power.beamTime(player, used)` per accepted report.
- **Data:** `settings.power` (Template "normal"; `Migrate.sanitize` repairs unknown or locked to "normal",
  `settings.power` in the repaired list). It is in every state snapshot (`Sync.snapshot` copies
  `settings`), so Logic/StateMirror keeps it.
- **Client:** `Controllers/PowerController` (order 45, host `FocusActions`): mode buttons (48 px, 12 px
  apart, rim on the current one), the overheat bar (thermometer, cuts, pale yellow -> orange -> red, pulse
  from 75 % or deeper colour with Reduced Motion), corner glyphs by `PreferredInput`, the Thaw Charge
  button and card (moved from OverdriveController), optimistic choice + throttled PowerSet (0.25 s,
  trailing), jump hidden on touch in focus, `UI/FocusKeep`. `Logic/PowerLayout`: `place`, `keep`,
  `glyphs`, `card` (narrows 360 -> 300 px when needed). `Config/InputMap` (Play / Focus / Power contexts),
  `InputController.setPower(on)`; mode keys ignored while a text box has focus. `FocusFrame.margin(band,
  touch, right?, bottom?)`, `KEEP_MAX` 0.7. `UiText.power`.
- **Notes:** `forge.overdrive` reads "Thaw a block in Overdrive" (id kept), `MECHANICS.overdrive = false`.
  Analytics allowlist: `ThawModes`.

## Part A: what to wire (exact names)

1. TraceBegin / TraceUpdate `power`: Guard spec `{ kind = "int", min = 1, max = PowerLogic.MAX_WIRE }`;
   `local mode = PowerLogic.fromWire(power)`; `local ok, why = Power.allowed(player, mode)` -> refuse
   with `why` ("power" is quiet in Guard and counts as ThawRejected 'power').
2. Replay in the report's mode: `PowerLogic.meltSpeed(Ice.speedFor(player, block), mode)` (x40 cap),
   `PowerLogic.scaleNeed(need, speed, mode)` for seconds per spot, `PowerLogic.corridor(mode, mastery,
   precision)` (cap 1.8; keep it no narrower than the drawn line), `PowerLogic.multipliers(mode,
   mastery).overheat` and `.burst` (0.75 for a pure Overdrive layer, 1 otherwise and on shared melts).
3. Replace Ice's `Power.beamTime(player, used)` with `Power.beamTime(player, used, mode)`; optionally
   `Power.use(player, mode)` to save the report's mode.
4. A crack whose last layer burst in Overdrive: `Power.burst(player, zoneId)`, and set
   `Config/Notes.MECHANICS.overdrive = true` in the same change.
5. Client: send `PowerLogic.toWire(PowerController.mode())` in the trace reports; call
   `PowerController.setMeter(heat, capacity)` from the trace sync / prediction and `setMeter(nil)` where
   there is no meter. On an overheat send `Notify("overheat", ...)`: PowerController shows the single toast
   "Overheated" and flashes the bar; do not add a second toast. The beam feedback (orange ember, smoke,
   hiss, frost shimmer) belongs in BeamController.

## Edits outside this agent's files (minimal, for review)

- `Controllers/BeamController`: focus margin through `FocusKeep.shares` (2 lines); the OdStallUntil block
  removed.
- `Systems/Ice`: Overdrive hooks out, Vents / Power in, the dead `cursorFor` removed, `onEnd(_player, ...)`.
- `tools/sim/economy_sim.mjs`, `tools/sim/economy_model.test.mjs`: `D.overdrive || OVERDRIVE` (the
  model's own constant) until OVH-03 moves the sims to the modes.
- `design/features.json` OVH-03-AC6: "from zone 5, rev 109".
- In focus ButtonY reaches the Menu action, which does nothing outside idle (`HudController.selectRail`).

## Open after merging main at rev 111

- Rev 111 (achievements replace Field Notes) names the Forge entry "Burst a layer in Overdrive" (same id
  `forge.overdrive`); `Config/Notes` still reads "Thaw a block in Overdrive" until the achievements build
  (ACH-01) moves it; `Power.burst` stays the event source.
- Counter: rev 109 landed after rev 111, so the header and `spec_revision` stay 111. `game-plan guard
  --base main` reports OVH-01/02/03 criteria changed without a bump; `guard --base 7e5a584~1` (main
  before rev 111) passes (LESSONS 2026-12-04 process rule).

## Offline evidence (2026-12-05)

- `--evidence "OVH-02-AC1=Power.spec (offline): mode factors 0.7/1.4/0.4, 1/1/1, 1.5/0.8/2.0 burst 0.75; Mastery 50 % -> 0.9 / 1.5; corridor x (1 + Precision) capped 1.8; meltSpeed inside x40 with vent, weather and every boost (TraceLogic part: part A)"`
- `--evidence "OVH-02-AC2=Power.spec (offline): wire 1..3 only; Low opens with Amber, Overdrive with the Forge (rev 109); check -> args / power; Template normal, Migrate.sanitize repairs locked/unknown; PowerEngine.spec [Studio pending]"`
- `--evidence "OVH-02-AC3=static search + Economy.spec (offline): no Overdrive modules, remote, attributes, EconomyData.overdrive; F only thaws"`
- `--evidence "OVH-02-AC4=Power.spec (offline): InputMap 1/2/3 and L1/R1 only in Power, no key twice in a context, step without wrap; [Studio pending: focus only, text box]"`
- `--evidence "OVH-02-AC5=Power.spec (offline): 13 frames x 3 option sets, bar over 48 px buttons 12 px apart, >= 12 px from EXIT, keep boxes, chat, player list, top band, toast; jump corner on touch; focus keep <= 0.7; Charge card clear"`
- `--evidence "OVH-02-AC7=Power.spec (offline): forge.overdrive text, 5 Forge notes, hidden before the Forge, counts an overdrive event only; ThawModes rows; PowerEngine.spec flush [Studio pending]"`

## Studio checklist

1. `ServerStorage.QA:Invoke("runTests", nil, "PowerEngine")` and `"Power"`: all pass (7 engine cases).
2. Phone 667 x 375 (Device Simulator), Forge unlocked (QA): in focus the cluster sits bottom right with
   three 48 px buttons 12 px apart, the bar above; the jump button is hidden in focus and back after Exit
   and after a respawn; tap each mode, the rim moves, `QA power` shows the saved mode.
3. Same with a Thaw Charge held: the Charge button sits under the cluster in the corner, the card opens
   clear of everything; the trace face and character stay clear of the cluster (FocusKeep).
4. Amber only: two buttons; Pine only: still two (Overdrive opens in the Forge); Birch only: no cluster.
5. Keyboard: 1 / 2 / 3 in focus switch, nothing outside focus or while chat has focus; `1 2 3` glyphs.
   Gamepad: L1 / R1 step without wrap, `L1` / `R1` glyphs; ButtonY does nothing in focus.
6. Switch mid-trace: no refusal in the output, the choice survives Exit and a rejoin.
7. `setMeter` is not wired until part A: the bar stays hidden; check it with part A.
