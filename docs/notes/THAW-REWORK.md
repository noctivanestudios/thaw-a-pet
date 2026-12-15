# Thaw rework (2026-12-04, spec revision 24)

Owner playtest of the crack-tracing mechanic, plus a Codex review finding. Decision record: `design/DECISIONS.md` (revision 24). Evidence: `C:/Noctivane/Sandbox/thaw-a-pet/thaw-fix-2026-12-04/`.

## Root causes

| Report | Cause (before) | Fix |
|---|---|---|
| Indicator runs ahead | `TraceLogic.advance` ran the head to `s + LEAD` (0.25) past the beam (TraceLogic.luau:97 at 8c9dde0); the overlay drew `fill + w` (BeamController.luau:495); the glow was centred on the head and pulsed ±18 % in size (:601) | head stops at the beam's nearest point; overlay ends at the head; glow one radius behind, brightness pulse |
| Starts from the opposite end | the end was chosen by the half of the seam the beam was on at the first moving frame (`bestS > L/2`, TraceLogic.luau:139); on re-entry the client reset every seam to "from the first end" (BeamController.luau:793) while the server kept direction-less heads | end fixed at landing (`touching`), stored by the server (`block.dirs`), refused from the other end, re-synced (`traceSync`) |
| Heats beside the line | contact window ran from the head to the seam's end, in anisotropic face units | window [head − 0.25, head + 0.6], screen-consistent units (`faceScale`), server checks the beam point |
| Focus closes by itself | 8 s no-progress reservation timeout while the beam rested (Ice.luau sweep, `RESERVE_TIMEOUT`); a W/A/S/D/Space tap (`NV_ThawSink`, BeamController.luau:839); 1.5 s reservation wait (:1002) | idle reports every 2 s renew the reservation (≤ 120 s without progress); exit on a walk key held 0.4 s; 5 s wait |
| Progress through walls (Codex, Medium) | `canTrace` / `onUpdate` checked only the range sphere | `canSee` raycast from the head to the block's top or centre, solid world geometry only, cached 0.5 s per block |

## Rules now (`Logic/TraceLogic`)

- `contact(seam, head, p, tol, scale)`: nearest point within [head − BEHIND 0.25, head + AHEAD 0.6]; on the line if within the tolerance.
- `advance`: moves at the rate up to that point, never past it.
- `ends` / `pick`: an untouched seam is touched within AHEAD of either end; the end the beam lands on is fixed once the seam has progress.
- Server (`Systems/Ice.onUpdate`): budget, rate, end (`dirs`), beam point ("off"), line of sight ("sight"); refusals re-sync the client.

## Studio measurements (real mouse input, probe in BeamController)

| Block | Heater | Contact frames | Head past beam (max) | Overlay past beam | Glow past beam | Re-syncs |
|---|---|---|---|---|---|---|
| Small Common, before (LEAD) | 1 | 937 | 0.250 | 0.305 | 0.470 | n/a |
| Small Common | 1 | 306 | 0.000009 | 0.000004 | 0.0008 | 0 |
| Medium Uncommon, 2 seams | 4 | 444 | 0.000008 | 0.000004 | 0.0035 | 0 |
| Large Rare, 3 seams + spot | 7 | 1132 | 0.000009 | 0.000004 | 0.0017 | 0 |

Units are face units (the face spans 4). All three blocks cracked. Local progress led the server's by at most 0.05-0.12, which is prediction lag (send interval plus round trip), never refused.

- Beside the line by 0.85 (tolerance 0.55) for 2.5 s, each side: head 0.8506 → 0.8506, server 0.28 → 0.28. At 0.3 beside: the head ran to 0.993 (the beam at 1.0) and stopped.
- Idle in focus for 14 s without heating: focus open, reservation kept, progress 0.33 kept (the old timeout dropped it at 8 s).
- Start end: seams started from the last end ran reversed, from the first end forward, in every block; heat grows from the landing end (contact sheet).
- Shake intensity: 0.94 at 0.15 s; after release 0.99 (one frame), 0.50 at 0.18 s, 0.06 at 0.5 s, 0.03 at 0.6 s; settled offset 0.0001 studs; at full intensity about 0.03 studs and 0.07° on a Small block.

## Tests

`tests/Seams.spec` (off the line never advances, head never past the beam, start end grows from the landing end and never flips, engine: end mismatch "speed", off point "off", missing point "off", hold renewal and its cap, wall "sight"), `tests/Ice02.spec`, `tests/Thaw.spec`, `tests/Shake.spec` (ramp, ease-out, range, amplitude, smoothness, centring, tier scaling). Full suite in Play: 203 passed, 0 failed, 1 skipped.

## Open

- The tolerance grows with Beam level (0.55 + 0.04 per level, × 1.5 Wide Beam): owner to confirm that 0.65+ units at level 3+ is intended.
- A seam shorter than 2 × (AHEAD + tolerance) ≈ 2.3 units can be started from its middle (it is within reach of an end); the nearer end is used.
- `canSee` ignores non-colliding parts; a decorative wall with `CanCollide = false` would not block heat.

## 2026-12-04: reach and the visible character (spec rev 27, 30)

- Reach from the block's surface, not its centre: a Core block (16 studs wide) could be thawed from about 50 studs before. Begin within 8 studs of the surface, keep tracing within 16, the server allows 2 more (begin 10, update 18). Play engine specs spawn their blocks 7 studs ahead.
- Focus framing: the character walks to a thaw spot beside the face and a calm third-person camera frames the face nearly square on (12°) with the whole character, about 0.36 of the view's height, beside it (`Logic/FocusFrame`; the first over-the-shoulder version was replaced after a Studio check). The rev 24 calibration is unchanged (face units); the beam ray still goes through `camBase`, so the shake never moves the beam point. Face height on screen: Small 0.18 of the view (rev 24: about 0.38), Medium 0.24, Large 0.40, Titan about 0.53, Core 0.55–0.73. Second amendment (phone check): the face's shorter side at least 0.30 of the view for every block (`FACE_MIN` 0.37 where room allows), the character larger and cropped at the knees or waist when the face needs it, world billboards under the HUD band hidden in focus (`UI/BandClear`).
- Rev 31 (owner: "it isn't always there, but it looks weird that you also have to aim at it"): no hot spots. The trace lines are the only target; the client draws no ring, the server takes no hold reports (`TraceUpdate(blockId, seam, head, fromEnd, u, v)`), and each rarity's seam length grew by its old hold work (0.6 units per spot), so work and thaw time are unchanged.
- Open: a spot blocked by a rock or a neighbouring block leaves the character where the 2 s leg timed out; if that is in front of the face the camera turns square-on as far as it can and the character may cover part of the face. A spot over a ledge would walk the character off it (no ledge check).
