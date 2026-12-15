# Beam and power modes (spec rev 121)

Owner input: `design/owner-input/2026-12-05-beam-and-modes.md` (seam gaps, a blinking beam, a thin beam off
the lines, the mode selector). Built offline on branch `worktree-agent-a47f1312df4a9c0ce`, with no Studio
session. The Studio checks are listed below for the coordinator's batch.

## 1. Seam gaps ("as if the laser had already gone over them")

**Root cause (logic, not drawing).** Rev 105 gave instant layers (layer dwell under 1 s) no warm-up: every
contact closed the spot it touched at once. That contact came from:

- the click or tap that entered focus;
- lines crossed while the pointer moved with the button held;
- a drag carried on past the burst grace.

So a fresh layer showed bits melted where the beam had only passed, which reads as gaps.

**Fix.** `Trace.INSTANT_WARMUP = 0.15` s in `TraceLogic` (`warmupOf`). An instant spot must first gather
0.15 s of contact. The back-fill (`math.max(d, s.need)`) still closes whole spots, so one honest pass opens
the layer. The server's replay uses the same rule.

**Probe results** (zones 1-2, heat ratio P 1-60):

| What touched the layer | Opened part of layer 1, before | After |
|---|---|---|
| A click under 0.2 s | 13.6 % of blocks | 0 % |
| 8 crossings at 800 px/s | 98 % | 15 % |
| 8 crossings at 300 px/s | 98 % | 80 % (mean arc opened 1.86 -> 1.17) |

**Cost** (trace_sim, all gates PASS):

- Honest mouse median on instant ice: 2.2 -> 2.8 s.
- Chaos desktop, melted out at 30 s: 22.3 % -> 3.3 %.
- Beam held 5 px off the line, instant melts: 17.9 % -> 1.3 %.

**No seam-drawing patch is needed.** `buildLayer` and `paintLine` in BeamController were not edited.

If Studio still shows a gap on a fresh block, look again. A gap counts only if it shows before anything
touched the face: entered by F or the nearest block, no click on the face. Such a gap is a drawing defect.
Check `paintLine` with the line's melt all 0 (BeamQA "seams" reports each line's melted share). Hand it to
the seam-drawing owner.

**Spec.** `tests/TracePath.spec.luau`, "rev 121 instant ice: a click, crossings and a carried drag open
nothing; a trace still opens".

## 2. The beam blinks while the mouse is held

**Root cause.** BeamController switched two beam styles from per-frame flags:

- **HOT style:** full width, a glow ball and a light. Used on frames where a sample melted.
- **AIM style:** a 0.015-stud hairline guide. Used on every other frame.

The ember, its light, its sparks and the overheat tint switched the same way.

On instant layers and at the traced edge, melting and not-melting frames alternate. They also alternate
when the mouse reports moves less often than the screen draws (frames with no move melt nothing). So the
whole beam blinked.

**Fix (BeamLogic, BeamController).**

- One style per power mode (`BeamLogic.style`). It no longer depends on what the beam hits.
- The glow ball and its light are removed.
- The ember is held `EMBER_HOLD` 0.15 s after the last melting frame (`holdEmber`). It moves only on fresh
  frames.
- The overheat tint is held `TINT_HOLD` 0.3 s (`holdTint`).

**Spec.** `tests/Beam.spec.luau`, "a held beam that melts on some frames and not on the next does not
blink":

- The raw melt flag flips 29 times; the held ember flips 0 times; one style throughout.
- Mutation `EMBER_HOLD = 0` fails it with 27 flips.

**Not checked offline.** Studio may also log `[input] Thaw` again and again while the button is held, if
the Input Action System re-fires it. That would be a second cause, and the checklist covers it.

## 3. The beam is thin off a line

**Root cause.** It was the AIM style above, whose end was a 0.015-stud hairline.

**Now.** One look everywhere:

| Setting | Value |
|---|---|
| Width at the nozzle | 0.25 |
| Width at the end | 0.2 |
| Transparency | 0.15 to 0.4 |
| LightEmission | 0.8 |
| Widths × the heater's width | yes |
| Widths × the mode | Low 0.75, Normal 1, Overdrive 1.3 |

Hit feedback is the ember only (colour and sparks, never width). The overheat tint changes only the colour.
Other players' beams use the Normal look.

## 4. Mode selector

`Logic/PowerLayout`. The tool cluster is the overheat bar over the mode buttons, 12 px apart.

**Position.**

- Centred at the bottom of the safe frame on every landscape frame.
- Its bottom sits at the frame margin, or 12 px over the touch keep boxes.
- Measured with the layout probe: 667 x 375 phone, the cluster is 192 x 84 at (237, 220), bottom 304 of
  316. Average Windows: (587, 614) of 1365 x 710.

**Buttons.**

- 56 px, at least 48 screen px on the 667 phone.
- Bigger flames: Low 0.52, Normal 0.72, Overdrive 0.66 of the button.
- 12 px gaps.

**Glyphs.** No `1`/`2`/`3` glyphs; the keys still work. L1/R1 stay for the gamepad, and the instance names
of the mode buttons are unchanged.

**Around it.**

- The jump button stays.
- On phones the toast line stacks up from above the cluster (`HudController.setToastFloor`).
- The Thaw Charge button keeps its own corner.
- A charge card that only fits over the cluster hides the cluster while it is open.
- The focus camera keeps only the bottom edge clear for it (`keep`). The keep box is 0.52-0.64 of the
  half-viewport on phones and 0.25-0.30 on desktop and console.

**Portrait fallback.** On a portrait frame with no centred room (320 x 548, 390 x 750 with three modes),
the cluster keeps the rev 106 corner with 48 px buttons.

**Spec.** `tests/Power.spec.luau`, the rev 121 cluster test on the 13 HUD frames, and the glyph test.

## 5. Small blocks: does anything block hit registration? (coordinator point 4)

Nothing blocks it. Checked in code:

- **The aim in focus is not a raycast.** `toFace` meets the face plane by arithmetic, so no part, prop,
  pet, heater or character can catch it.
- **Entering focus.** `blockAt` raycasts with an Include filter on `Workspace.World.Ice`. That folder holds
  only the server's `IceBlock` hitbox parts (`Systems/Ice`, CanQuery true). The client ice visuals live in
  `Workspace.IceVisuals` with CanQuery false, and runners live in `Runners`. The mouse also falls back to
  `nearestBlock`. Touch has no fallback: the tap must land on the hitbox, which is the block's real size.
- **Refusals of `BeamController.enter`**, all by design:
  - Toasted:
    - the own runner is still out;
    - too far;
    - not yours;
    - reserved by another player;
    - Heat below the block's need (R18).
  - The overheat cooldown on that block: `cooldownPressed`, OverheatController. Per the coordinator's
    Studio diagnosis this was the owner's case.
  - Silent, only for malformed block attributes, a missing layout or a cracked block.
- **Gates that remain by design:**
  - `TIP_MIN`: no beam while the nozzle is within 0.1 studs in front of the face; `settle` steps out.
  - Off the face past `MAX_COORD`.
  - The early outbox cap before the reservation is confirmed.
  - The new 0.15 s warm-up on instant layers: a flick across a line under 0.15 s opens nothing.
- **Pure test.** `tests/TracePath.spec.luau`, "rev 121 hit test: on every zone's Small blocks a beam held
  on a drawn line registers":
  - Covers every zone, P 1/4/30, 25/80/200 px per unit, Normal and Overdrive corridors.
  - Aims at the middle and at the drawn edge of every first-layer line.
  - Result: 3480 aims, 0 missed; the server's replay agrees.
  - Mutation (aim 3 drawn half-widths off the line) fails it with 1587 misses.

Overheat items 1-3 of the 2026-12-06 kick-out input were cancelled by the coordinator. `Systems/Overheat`
and `OverheatLogic` were not touched.

## Studio checklist (coordinator, batch)

Sync this branch, then Play in a solo test place.

1. **Blink, per mode** (zone 1 with a strong heater for instant ice, zone 2 for normal ice; Low, Normal and
   Overdrive where open):
   - Hold the left mouse button 10 s on a seam, then 10 s off it on bare ice.
   - Pass: the beam never blinks or changes width; only a mode switch changes it.
   - Record BeamQA `beam` (`width1`, `mode`, `tint`) on and off the seam: `width0` = 0.25 × tier width ×
     mode factor in both.
   - Read the console: `[input] Thaw` must log once per press, not repeatedly while held.
2. **Gaps:**
   - Enter fresh Small, Medium, Large and Titan blocks (zone 1 strong heater and zone 2) with F, not a
     click on the face.
   - Screenshot the face before any trace: every line whole, BeamQA `seams` melted 0.
   - Then click once on a line for under 0.2 s and sweep across three lines quickly. Pass: nothing opens.
   - Trace a line. Pass: it opens behind the beam.
3. **Selector screenshots:**
   - 667 x 375 Device Simulator phone, and desktop (Average Windows), with 2 and 3 modes open.
   - Pass: centred at the bottom; 56 px buttons, 12 px gaps, no number tags; clear of the thumbstick,
     jump button, EXIT and toasts; a toast while it shows stacks above it.
   - Gamepad: L1/R1 glyphs only.
4. **Small blocks:** in zones 1, 2 and 5, tap (phone) and click (desktop) Small blocks to enter. Hold the
   beam on a line. Pass: progress rises within 0.2 s. Note any block a tap does not enter.
5. No runtime errors in the console.
