# Wider cracks, hit registration, instant weak layers, gamepad cursor (spec rev 105)

Owner, 2026-12-05 (`design/owner-input/2026-12-05-overheat.md`): "it's hard to hit the cracks, and the game
sometimes does not register hits; first, make every crack wider", then "turn the progress bar off when at
that depth it would last under 1 s for a segment". Feature **TRC-03** (todo). Decisions:
`design/DECISIONS.md` "spec revision 105". Overheat is rev 106 and is not built here.

The hard rule stays (owner P0 2026-12-04): heat only under the beam. A cursor held beside a line, or held
still ahead of the melt, never advances (trace_sim beside and ahead: 0 melted).

## What changed

| Area | Before | Now | Where |
|---|---|---|---|
| Drawn line | 0.07-0.26 units by width, at least 8 px, per sample no wider than at the face centre | 0.26 units for every line, at least 22 px at the thinnest drawn line, one width per layer, never wider than the contact | `Config/Trace` THICK, MIN_PX; `FocusFrame.lineUnits`; `BeamController.drawnThick` |
| Contact | drawn half-thickness + 2 px x zone | unchanged rule, so it grows with the drawn line; past the drawn edge only 2 px x zone | `TraceLogic.contact` |
| Slip | drain at 1.5 s per second from the first off-line frame | the first seconds off every line drain nothing, as many as the warm-up gathered, at most 0.25 s | `Config/Trace` SLIP_GRACE; `TraceLogic` meltAt |
| Weak ice | warm-up and dwell bar on every line | a layer with a dwell under 1 s: no warm-up, no dwell bar, the spot under the beam opens at once (strokes over 40 units/s melt by time) | INSTANT_SECONDS, INSTANT_SPEED; `TraceLogic.layerDwell`, `instant` |
| Server bank | at most 1 s | at most 3 s | BANK_MAX |
| Rate limit | 15 a second, 20 at once | 15 a second, 35 at once | REPORT_RATE, REPORT_BURST; `Systems/Ice` |
| Gamepad cursor | screen centre; drawn at `cursor.Y - 36` in a top-bar-inset GUI; linear stick | starts on the first open line, follows it while the camera settles; drawn at the cursor in a DeviceSafeInsets GUI; held stick latched; quadratic past 0.15 dead zone | `BeamLogic.padEnter`, `padMove`, `homePoint`, `toViewport`; `BeamController` |
| Touch | `input.Position + GetGuiInset()` | + the offset between the CoreUISafeInsets and DeviceSafeInsets frames | `BeamController.touchAt` |
| Wide Beam text | "Thinner thaw lines: every line melts 40% faster." | "Every thaw line melts 40% faster." (not on sale) | `Products.luau` |

The line's width (R14: Thaw Speed, Wide Beam, pet synergies) is still its dwell number. It is shown by the
dwell bar, not by the drawn thickness. This replaces rev 69's "line width = dwell time" on screen.

## Measured px (tools/sim/crack_probe.luau)

The probe uses the game's own FocusFrame camera. It covers every biome shape at each class's smallest and
largest size, faces 1 and 2, both sides, and every rarity at P = 1. Corridor = 2 x the contact half-width at
each segment's middle. Before = main 5e9eb72 (`Sandbox/thaw-a-pet/cracks/probe-before.txt`); after =
this branch (`probe-after.txt`).

Phone 667 x 375 (touch margins):

| Class | Drawn px median before -> after | Corridor px min / median before | Corridor px min / median after | Past edge px median / max before | Past edge px median / max after |
|---|---|---|---|---|---|
| Small | 8.0 -> 24.2 | 11.7 / 13.3 | 25.6 / 28.7 | 2.6 / 4.1 | 2.2 / 3.0 |
| Medium | 8.0 -> 24.6 | 11.7 / 13.5 | 25.7 / 29.2 | 2.7 / 4.9 | 2.3 / 3.3 |
| Large | 8.0 -> 24.9 | 11.7 / 13.7 | 25.7 / 29.5 | 2.8 / 5.1 | 2.3 / 3.3 |
| Titan | 8.3 -> 25.2 | 11.7 / 14.1 | 25.7 / 29.9 | 2.6 / 5.5 | 2.3 / 3.8 |
| Core | 10.1 -> 25.4 | 11.7 / 15.2 | 25.7 / 30.1 | 2.5 / 5.4 | 2.3 / 3.5 |
| All | 8.0 -> 25.1 | 11.7 / 14.2 (max 27.4) | 25.6 / 29.7 (max 44.5) | | |

Desktop 1920 x 1080:

| Class | Drawn px median before -> after | Corridor px min / median before | Corridor px min / median after |
|---|---|---|---|
| Small | 9.6 -> 30.4 | 11.7 / 14.5 | 26.4 / 34.9 |
| Medium | 13.1 -> 31.5 | 12.0 / 17.9 | 26.4 / 36.1 |
| Large | 18.0 -> 33.2 | 13.5 / 23.0 | 26.4 / 37.8 |
| Titan | 25.8 -> 39.7 | 15.8 / 31.2 | 27.7 / 44.3 |
| Core | 35.9 -> 47.0 | 20.9 / 41.4 | 31.6 / 51.8 |
| All | 25.0 -> 39.9 | 11.7 / 30.4 (max 89.0) | 26.4 / 44.5 (max 98.4) |

**Why about 2x.** The common lines (Small and Medium) were 12-15 px corridors on both screens; a hand's
2-3 px jitter and a 2-4 px aim error left about 3 px of slack each side. MIN_PX 22 doubles the phone corridor
(2.1-2.2 x, FocusFrame.spec prints the per-sample ratio) and gives Small desktop lines 2.4 x. Thick lines on
desktop grow less: they were already wide, and the owner's complaint was about the thin ones. THICK 0.26 is
rev 69's widest line, so no line is drawn thinner than before. The server's widest accepted contact goes
from 0.272 to 0.552 units half-width.

**Gamepad aim.** Under the 58 px top bar the drawn cursor was 22 px below its hit point (58 - 36). That is
more than the whole old corridor's half-width (6-7 px).

## Causes of "it does not register hits"

1. **Narrow corridor** (measured above). Fixed by the wider lines.
2. **Slips dropped the warm-up.** Off the line the drain started at once, so a slip early in the 0.4 s
   warm-up threw away the contact gathered. trace_sim's slip hand slips every 0.35 s for 0.12 s, 12 px past
   the edge. Its median was 10.0 s against the steady mouse's 4.0 s; with the grace it is 5.3 s. Gate:
   slip median at most 1.5 x the mouse's; it fails with `--slip 0`. A flat 0.25 s grace let fast crossings
   (4 a second) add up to the warm-up, so the grace is the warm-up gathered (at most 0.25 s). TracePath
   checks crossings at 0.5-4 Hz.
3. **Gamepad cursor drawn 22 px off its hit point** (above). This explains the owner's gamepad log with flat
   progress for 3-4 s. The stick held forward from the walk to the block also sent the centred cursor to the
   top edge at 700 px/s.
4. **Reliable-ordered stalls.** A stall holds later reports back and they arrive together. The 1 s bank cut
   the burst (Beam.spec: a 1.5 s stall). Past 2 s the rate limit's burst of 20 also dropped reports. The
   re-sync then rolled the client's melt back. Now the bank is 3 s and the burst is 35. Stalls up to 2.5 s
   cut and drop nothing (tested).
5. **Touch on phones with a side cutout.** GetGuiInset is measured from the full screen (Creator Docs), but
   viewport px start at the device safe area, so the aim was off by the cutout's width. Now the offset comes
   from the dwell cue's CoreUISafe and DeviceSafe frames. On a device without a side inset it is the same as
   before. **Not verified on a real notched phone.**

Not causes:

- **Client vs server replay.** They agree: TracePath replay tests, and trace_sim flow had 0 refused reports
  and 0 timeouts.
- **Steady report rate.** The client sends 10 a second against 15 allowed.
- **A layer switch mid-contact.** The burst grace handles it (flow gate).
- **The camera blend.** toFace uses the settled camera (camBase) by design. The gamepad cursor now
  projects with the same camera.

Minor, not changed:

- The server refuses `too far`, `face` and `moved` without an immediate sync.
- A slip onto a neighbouring open line starts that line's warm-up, because the warm-up belongs to one line.

## Instant layers

The owner's "segment at that depth" is read as the **layer** (the ice at one depth). Other readings:

- **Per spot** (`need` under 1 s): nearly all ice would be instant (need is 0.01-1.2 s).
- **Per line:** most fair fights would be instant (rev 69 doubled the lines, each under 1 s at P = 1). That
  cut the ICE-07 class times by 33-48 %.

Per layer, `crack_probe --needs` shows 0-31 % of layers instant at P = 1 and all of them from about P = 30
in zone 1. The class times stay within 12 %, and the top Divine Core takes 39.9 s (target 45 s +- 15 %).
`TraceLogic.layerDwell` / `instant` is the one place to change the unit if the owner wants it per line.

Still only under the beam:

- A still beam closes its spot.
- A pass beside the line melts nothing.
- A jump along the line leaves the gap.
- A stroke faster than 40 units/s melts by time, so a forged sweep opens nothing.

## trace_sim gates changed (`--check`, all PASS)

- **chaos.** Rev 69's "< 1 % melted out in 30 s" no longer holds with twice the corridor: 46-71 % at the
  server's bound, and 43-60 % even with instant layers off. The gate is now that scribbling's median time to
  melt a block out (120 s cap) is at least 5 x the honest hand's. It is checked at the server's bound, at a
  desktop view (105 px per unit) and at a phone view (34).

  | Level | Bound | Desktop | Phone | Honest median (mouse / touch) |
  |---|---|---|---|---|
  | Plain | 31.4 s | 120 s | 42.3 s | 4.0 s / 2.9 s |
  | Boosts | 22.8 s | 41.6 s | 25.1 s | 2.2 s / 1.6 s |
  | Cap | 21.8 s | 38.6 s | 24.0 s | 2.2 s / 1.6 s |

  Overheat (rev 106) is the owner's answer to scribbling.
- **offset 5 px.** Gated on blocks without an instant layer (0 %). On instant ice the hand's 2 px jitter
  dips into the corridor (2-3 px past the drawn edge), and on an instant layer the spot it touches opens.
  18-27 % of those blocks melted out in 30 s; this is shown as information. 10, 20 and 40 px stay under 1 %
  everywhere. Beside (5 and 10 px) and ahead melt nothing.
- **slip (new).** Every block melts out; median at most 1.5 x the mouse's (1.34, 1.10, 1.05).
- **flow.** The carried-drag window on an instant layer is the burst grace (0.5 s), since it has no warm-up.
- **ICE-07.** Small 3.35 s (+12 %), Medium 5.18 (+4 %), Large 7.48 (+7 %), Titan 9.48 (+5 %), Core 12.15
  (+1 %).
- **times.** Divine Core with the kit: 39.9 s.

New options: `--slip S --instant S --instantspeed U --minpx P --thick T` (Config/Trace for one run).

## Tests

- `TracePath.spec` (33):
  - slip grace;
  - crossings at 0.5-4 Hz;
  - instant layer (one pass, half pass, beside, jump, too fast, deep layer, server replay);
  - still beam on an instant layer;
  - contact with THICK;
  - warm-up tests run with instant layers off.
- `FocusFrame.spec`, "rev 105 wider cracks":
  - at least 22 px everywhere;
  - corridor past the edge at most 2 px x zone x the local px ratio;
  - at least 1.9 x rev 69's corridor (min 2.11 x, median 2.17 x).
- `Beam.spec`:
  - "lag spike" (bank and rate limit);
  - "gamepad cursor" (home point, viewport mapping, latch, curve).

## Studio checklist (not run: no Studio in this round)

Desktop, real mouse:

1. Small, Medium and Core faces. Lines look about twice as wide and equally wide on a layer. Honest traces
   crack the block, and the server agrees (QA traceState: no scaled reports, no drift beyond re-syncs).
2. Cursor held still 5, 10, 20 and 40 px beside a line, 10 s each, on non-instant ice (P = 1, Common Small,
   zone 2+): nothing melts. Held still on a line ahead of the melt: only its spot closes.
3. Slip: trace, flick 15-20 px off the line for under 0.25 s, come back. The ember resumes without a new
   warm-up.
4. Zone 1 ice with a strong heater (P of 30 or more): no dwell bar; lines open as the beam passes; a pass
   beside the line opens nothing.

Phone, Device Simulator (667 x 375 landscape, and a notched preset):

5. Lines at least 22 px. The beam point sits 70 px above the finger, and on the notched preset it is level
   with the finger horizontally (check `touchAt`).
6. Repeat 2 and 3 with touch.

Gamepad (PAD-01, a physical controller):

7. Walk to a block with the stick held and press R2. The cursor appears on the middle of the first open line
   and does not move until the stick is released.
8. The cursor dot is drawn over the ember and the beam point, not 22 px below. Progress rises while the dot
   is on a line. A small tilt moves slowly; a full tilt reaches 700 px/s.

All: no runtime errors in the console.

Screenshots for TRC-03-AC6 go to a visual-review subagent (opus, high).
