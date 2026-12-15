# Spec revision 149: overheat on cleared ice, the worn beam look

Owner report 2026-12-08 (`design/owner-input/2026-12-08-overheat-cleared-beam-color.md`): pressing on
a section already cleared never counted towards overheat; the chosen beam colour applied late or not at
all, and turned default on overheat. Branch `fix/overheat-cleared-beam-look` (from `integration-10`),
built offline (no Studio).

## 1. Cleared ice is a miss (R42, R3)

- **Root cause.** `TraceLogic.meltAt` called `OverheatLogic.inside` whenever `nearest()` found any line
  within the contact, closed lines included (its fallback when no open spot was near), and
  `TraceLogic.inCorridor` counted closed lines. A beam on cleared ice therefore never ran an excursion,
  so the meter, the miss disc and the hum all stayed quiet.
- **Fix** (`src/shared/Logic/TraceLogic.luau`, used by the client prediction and the server replay):
  - The corridor is now only an open spot: an open line whose sample under the spot (±SPOT) is still
    open (`inCorridor`; `nearest()` also returns whether its spot is open).
  - On cleared ice, a closed line or a closed stretch of an open line with no open spot nearby, the
    meter runs the excursion (`offLine`) exactly like off every line.
  - One slip grace per miss (`missFor`, `missSlip`), shared by cleared ice and bare ice, kept in
    snapshot and restore.
  - Melt, warm-up and finish are unchanged. Twin Beam spills nothing from cleared ice (`heat(..., spill)`).
  - The press that enters focus still never heats (rev 125). Zone 1 and Core Ice still have no meter.
- **Client.** The meter is the same `TraceLogic.sample`. The miss disc and the strain hum use
  `TraceLogic.inCorridor`, so they show on cleared ice from the first frame.

## 2. A worn look is never tinted (STY-01, §4 Beam looks, §8)

- **Root cause.** `BeamController.applyLook` lerped every beam's colours towards the R42 overheat tint
  #FF4A1C: the edge went all the way while a sweep cost, half way on a free slip, and the tint was held
  0.3 s. Most thaws slip on landing and miss now and then, and the overheat itself is a costly miss, so
  a worn look kept turning into the default-looking orange beam. It came back only after the hold. The
  look attribute itself arrived and was cached correctly; nothing else replaced it.
- **Fix.**
  - `BeamLogic.colors(src, tint)` never tints a worn look (`src.look`). The heater's own colour keeps
    the tint.
  - `BeamLogic.cachedSource` is the pure look-resolution path. It reads the BeamLook attribute every
    frame, rebuilds on a new look, a new character or a cleared cache, and holds the cache otherwise.
  - The hand attachment is recreated if the old character's destroyed attachment cannot be re-parented
    after a respawn (`pcall`; BeamController and OtherBeamsController).
  - BeamQA `beam` reports `look`.

## Checks (offline)

- `tests/Overheat.spec.luau` (31 pass): the rev 149 cases.
  - Cleared-line hold equals a still miss.
  - A closed stretch of an open line.
  - Hold until a spot closes.
  - No melt or spill on cleared ice.
  - Server replay parity.
  - Zone 1 and Core Ice.
- `tests/Beam.spec.luau`: a look is never tinted for any heater, look or tint; the heater's own is.
  `cachedSource` follows BeamLook on the first frame and through swap, take-off, respawn and re-equip.
- `tools/sim/trace_sim.luau --check`: new gate "overheat cleared ice (rev 149)". From the same
  mid-attempt state, a still hold on cleared ice is paired with a still hold off every line, in every
  mode and zones 2-8. The cleared hold must overheat in every pair and never later. The careful hands
  still never overheat. Their target is always an open spot; with `--reacthold` (the beam held still
  through reaction pauses) they still never overheat.
- Measured, base vs this branch:
  - trace_sim: every gate passes (careful hands 0/1680; cleared-ice holds 420/420, mean 2.53 s, the
    same as the paired still miss); novice Overdrive 68.6 % → 72.9 %, Normal unchanged.
  - economy_sim --check passes: novice gated overheats in the Sanctum 22.4 → 27.5 per 100 attempts,
    other zones unchanged, zone 8 8.50 h unchanged (`docs/ECONOMY_SIM.md` regenerated).

## Studio checklist (owner batch)

1. Zones 2-8, Normal: melt a line closed, then hold the beam still on it. The meter rises after the
   short slip grace, the red-orange miss disc shows at the beam point and the strain hum grows. Holding
   long enough overheats, as fast as holding on bare ice.
2. The same on a closed stretch of a line that is still open further along: holding on the melted part
   heats; moving onto the unmelted part melts and stops the cost.
3. Zone 1 (Birch) and Core Ice: holding on cleared ice shows no bar, no disc and no overheat.
4. The press that enters Thaw focus, held on cleared ice: no heat until the next press.
5. Wear a look in Style, then thaw. The beam shows the look from its first frame, through slips and
   costly misses, and at the overheat itself (the heater's own colour still tints orange).
6. After the overheat cooldown, after a respawn (reset character) and after unequipping and
   re-equipping the heater, the beam is in the look from its first frame.
7. Swap looks and take the look off in the wardrobe: the next beam frame shows the change.
8. A second client watches player A: A's beam is in A's look from its first frame, after A respawns and
   at A's overheat.
