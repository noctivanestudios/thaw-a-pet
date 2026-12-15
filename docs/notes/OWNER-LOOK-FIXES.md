# Owner look fixes (spec rev 115)

Owner input: `design/owner-input/2026-12-05-studio-look.md` (with follow-ups 2 and 3) and
`design/owner-input/2026-12-06-heat-access-synergy.md` points 2-4. Decisions: `design/DECISIONS.md`
"Spec revision 115". Plan: TRC-04 (new), HDL-02-AC4, WTH-02-AC6. Built offline (no Studio) in branch
`worktree-agent-afabbb7ef4721206b`.

## 1. Seams: thin and in proportion

- **Root cause.** Rev 105 met "hits are not registered" by drawing every line 0.26 units and at least
  22 px so the corridor could stay at drawn + 2 px x zone. The lines then read far too wide.
- **Fix.** `Config/Trace`: `THICK` 0.09 (of a face whose larger side spans 4 units), `MIN_PX` 5,
  `HIT_PX` 16, `TOL_PX` 2. Contact (`TraceLogic.contact`, `serverContact`) = max(drawn half + `TOL_PX` x
  zone / px per unit, `HIT_PX` / (2 x px per unit)), then x the attempt's corridor multiplier (rev 114).
- **Numbers (offline, `tests/FocusFrame.spec` print, 667 x 375 phone, every class, face, yaw and
  side).** Drawn line min 5.00 px, median 5.56 px,
  most 8.00 px (rev 105: at least 22 px, median 24-25 px); the corridor reaches past the drawn edge by
  a median 6.09 px, at most 8.75 px; the corridor is 1.27 x (min) to 1.33 x (median) rev 69's.
  FocusFrame.spec and TracePath.spec: 57 passed, 0 failed.
- **Hit registration.** The corridor is never under 16 px (rev 69's was 8 px + 2 x 2 px = 12 px), so a
  hand that hit rev 69's lines hits these. It is narrower than rev 105's (22 px drawn + 2 x 2 px = about
  26 px on the thinnest view): open question for the Studio check; `Trace.HIT_PX` alone widens it
  without touching the drawn width. With rev 121's instant warm-up (0.15 s) a narrower corridor also
  means a crossing spends less time in it, so fewer accidental opens; `TracePath.spec`'s slow crossing
  now sets its pace from the corridor. `tools/sim/trace_sim.luau` beside and offset gates (5 px)
  are now measured from the corridor's edge: a still or tracing beam 5 px outside the corridor melts
  nothing (it is intentionally inside the corridor 5 px off a thin drawn edge).

## 2. Seams: clean bends, no crossings, fewer and longer lines

- **Root causes.** (a) Layout: rev 69/105 grew segments with no clearance against other seams or the
  seam itself, so lines crossed, touched or ran onto each other. (b) Drawing: one rectangle per melt
  sample, extended by a quarter width at both ends, so a bend showed stacked overlapping corners and a
  wedge notch on its outer side.
- **Layout fix.** `Logic/SeamLayout` grows each layer's seams under rules checked in the zone's layout
  metric (`Trace.SEAM_METRIC`, literal per zone, at most the trace-face scale of every block the zone
  spawns, proven by `tests/SeamLayout.spec`): `SEAM_GAP` 0.45 between seams, half of it between a seam's
  own parts (all of it beyond 0.6 units of arc), no bend sharper than about 100 degrees, inside the
  face. `ThawAssist` straightening keeps the same rules. Deterministic per block seed.
- **Fewer, longer lines (owner follow-up 2).** The rev 69 x2 is removed from the count, not from the
  line: the same total line length (the rarity's seam x 2) is laid out in class range + rarity + zone
  seams, at least the line / `SEAM_MAX` 4. Over every zone, class and rarity at 6 seeds: 6598 seams,
  mean 2.28 units (rev 69: 1.2), at most 0.6 x as many (`TRC-04-AC3`). Per class: small 2.87, medium
  2.36, large 2.31, titan 2.27, core 2.16 units. A seam on a crowded face may end short of its plan
  (at least `SEAM_FILL` 0.85; at most 0.1 % do, none under 0.7). ZON-02 rings can loop (rarely).
- **Drawing fix.** `SeamGeom.pieces`: straight pieces cut at melt-sample bounds and bends, end to end,
  one per sample run (melt state per sample unchanged); a round joint (cylinder) at both ends and at
  every bend over about 10 degrees (`JOINT_COS` 0.985), hidden while the sample is see-through
  (`JOINT_SHOW` 0.3). The wedge notches at bends were a drawing-side gap in fresh seams and are gone;
  gaps from melt progress, the beam flicker and the beam width belong to the other agent (Studio check
  below tells which is which).
- **Class times (`trace_sim --only ice07`, full-speed heat, 96 blocks per class; gate: active median
  within 15 % of R14).** All PASS, closer to target than main; the mouse hand (with its moves between
  lines, info only) is faster because there are fewer lines to move between.

  | Class (target) | Active rev 115 | Active main | Mouse rev 115 | Mouse main |
  |---|---|---|---|---|
  | Small (3 s) | 3.20 s (+7 %) | 3.35 s (+12 %) | 3.70 s | 4.47 s |
  | Medium (5 s) | 5.10 s (+2 %) | 5.18 s (+4 %) | 6.18 s | 7.00 s |
  | Large (7 s) | 7.15 s (+2 %) | 7.48 s (+7 %) | 8.78 s | 10.10 s |
  | Titan (9 s) | 9.35 s (+4 %) | 9.48 s (+5 %) | 11.63 s | 12.85 s |
  | Core (12 s) | 12.00 s (+0 %) | 12.15 s (+1 %) | 14.79 s | 15.40 s |
- **Interaction with the instant-segment rule (rev 105, a layer's dwell under 1 s).** The rule is
  unchanged and still decided per layer: dwell = seconds per spot x the layer's line length / 0.24.
  The total line length is the same, but R14 charges its 0.25 s hand move per line, so with about half
  as many lines the dwell budget, and with it each layer's dwell, is a little longer, and a few layers
  near 1 s are no longer instant. An instant layer now opens along fewer, longer strokes. Measured
  (offline: `IceLogic.thaw` and `TraceLogic.layerDwell` over every zone, class and rarity, 12 blocks per cell, this branch
  vs main):

  | Player | Instant layers rev 115 | Main (rev 105/114) |
  |---|---|---|
  | Needed heat, plain | 2.9 % | 3.8 % |
  | Top heater, Beam max | 81.3 % | 82.8 % |
  | Top heater, Beam max, kit | 85.4 % | 86.8 % |

  Layers per block 2.10 (was 2.12; fewer seams trigger the 8-seams-per-layer split less often).
- **Top case.** With half as many lines the R14 per-line overhead fell and the fully kitted top player
  cracked a Divine Core in 37.4 s (gate 45 s +- 15 %, floor 38.25 s). Divine rarity factor 8.5 -> 9.2:
  39.8 s (rev 114: 39.9 s). Economy sim and model checks pass. Separate commit; the owner may prefer
  another lever.
- **Open: endgame thaw is faster below Divine.** At top melt speeds a thaw is mostly hand moves and
  instant layers, so half as many lines cut the top player's times by 20-35 % (`trace_sim --only
  times`, Sanctum, top heater, Beam 20, mouse, median seconds, with the synergy kit / without):

  | Block | Rev 115 | Main |
  |---|---|---|
  | Common small | 1.5 / 1.5 | 2.3 / 2.3 |
  | Rare titan | 3.7 / 5.4 | 5.6 / 5.6 |
  | Epic core | 9.7 / 11.4 | 11.5 / 15.5 |
  | Legendary core | 13.1 / 15.9 | 17.9 / 20.7 |
  | Mythic core | 18.6 / 23.9 | 23.0 / 27.3 |
  | Transcendent core | 29.9 / 38.9 | 33.7 / 41.7 |
  | Divine core | 39.8 / 53.0 | 39.9 / 51.3 |

  Every case is inside the owner's targets ("Common a few s, Epic <= ~15 s, top ~45 s") and the
  ICE-07 class times; only Divine was retuned. If the endgame pace should stay as it was, raise the
  Legendary to Transcendent rarity factors in a separate economy change.

## 3. Head in Thaw focus

- **Root cause.** The focus fade (rev 05c) judged every part on its own: the head faded where it
  covered the face while hair, hats and glasses (separate accessory handles) stayed solid or faded at a
  different time, so the head read as broken.
- **Fix.** `FocusFrame.groupCover(over, groupOf)`: a group (a body part and the accessories worn on
  it) fades if any of its parts covers the face. `BeamController` groups each accessory handle with the
  part its `AccessoryWeld` (or `WeldConstraint`/`RigidConstraint`) holds it to, else by the matching
  attachment name; an accessory on the heater arm stays with the arm (never faded).

## 4. Blizzard window flashing

- **Root cause.** `WeatherController` set the chip and a toast on every `Weather` attribute change. Set
  back to back (QA `weather` runs, Wth02 flips), a Blizzard toast came up and the next change replaced
  it at once; the toast also read the previous weather's end time.
- **Fix.** `WeatherLogic.hudStep(id, shown, heldFor, left)`: the HUD follows a weather once it has held
  `SETTLE` 1.5 s; the toast only with at least `TOAST_LEFT` 5 s left; a flip and back shows nothing; the
  weather in place on joining shows its chip, no toast (`tests/WeatherHud.spec`).

## 5. Synergy card ("?" member, name, state, timing)

- **"?" root cause.** `HuddlesController.buildCard` replaced the completion payload with the synced
  huddle view, which can lag the Notify (or is a Studio test's quiet view with a member still unknown),
  so a complete card showed one pet and a "?". **Fix.** `HuddlesLayout.cardView(payload, synced)`:
  members from the payload, only the follow state from the sync.
- **Name.** Player-facing "Huddle(s)" -> "Synergy": tab "Synergies" (fits three tabs
  on the 320 px phone), refusals (`UiText.huddleReason`), the achievement line ("Unlock a synergy").
  Ids, saves, remotes and analytics keep "huddle".
- **State.** Title "Synergy unlocked!" when every member is owned; "Synergy active!" only while all of
  them follow (no Follow them button then). One plain line on the card: "On while all of them follow
  you."; atop the tab: "A synergy's bonus is on while all its pets follow you."
- **Timing root cause.** The card waited for the reveal, Thaw focus, a chase and any open HUD panel,
  then `SETTLE` 0.6 s, so it came long after the catch. **Fix.** `SETTLE` 0.25 s after the reveal card
  has slid away (`RevealController.drawn()`), over an open panel too; still never over Thaw focus or a
  chase (it waits for their end).
- **Layout.** The short card form puts the name beside the title where both fit, so the extra line
  does not make it taller on 280 px phones (`HDL-02-AC1` layout on every HUD frame).

## Studio checklist (coordinator)

Studio was not used on this branch. Play solo, QA allowlist; `QA:Invoke(...)` as in other notes. Save a
recoverable version first. Device Simulator: phone 667 x 375 (landscape) and desktop 1920 x 1080; take
each view from the same fixed camera before and after (Thaw focus frames the trace face, so the
focus camera is the fixed camera: stand at the default thaw distance, face square to the block).

1. **Thin seams.** `thawBlock(uid, "small", "common")` and `thawBlock(uid, "large", "epic")`, then
   `thawBlock(uid, "core", "legendary")` (two layers). In focus on both devices: lines thin and in scale
   with the block (about 5-8 px on the phone), one width per layer, nothing near the old 22 px.
2. **Bends and joints.** On the same blocks and a Coral and a Pine block (`teleport` into the zone,
   `thawBlock`): every bend one rounded outline, no stacked corners, no wedge notch on the outer side;
   line ends round. A ring (ZON-02) closes cleanly where it loops.
3. **No crossings.** Several layers and seeds (5 or more blocks per class): no line crosses or touches
   another or itself; a clear gap of at least a line's width between lines.
4. **Hit registration.** Trace each line by hand with mouse and touch at normal speed: no missed
   contact compared with before; holding about a finger-width beside a line still melts it, clearly
   off it does not.
5. **Gaps while melting.** Trace a fresh seam once: no gaps at bends from the drawing. If gaps remain
   mid-line after a pass, that is melt progress (the other agent's work), not the drawing.
6. **Head in focus.** Avatar with hair, a hat and glasses (and one with a face accessory): enter focus
   from both sides; the head and its accessories fade together, never a see-through head with solid
   hair or glasses; the heater arm and its accessories stay solid.
7. **Blizzard window.** `weather blizzard 60`: chip and toast once after about 1.5 s, chip stays until
   the weather ends; `weather clear` then `weather blizzard` within a second: no flash; `weather
   blizzard 4`: chip only, no toast; rejoin during Blizzard: chip, no toast.
8. **Synergy card.** `grantPet(uid, "puddlehop")`, then `catchNear(uid, "lilynewt")` and catch it:
   the card says "Synergy unlocked!", "Pond Pals", both pet icons (no "?"), the effect, "On while all of
   them follow you.", Follow them and Close; it shows about a quarter second after the reveal card
   slides away, also with the Pets panel open. Press Follow them, open the Synergy tab: "Active", the
   tab line on top, the tab label "Synergies" (also on the 320 px portrait phone). Start a thaw before
   the reveal ends (`thawBlock` nearby): the card waits for the focus to end.
9. **Text.** No "Huddle" anywhere a player can see it (tab, card, refusal toasts, Trophies).
10. Console: no new errors or warnings during the steps above.
