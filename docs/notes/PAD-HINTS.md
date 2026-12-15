# PAD-02 notes: gamepad glyph hints and menu discoverability (spec rev 120; Studio pending)

Gamepad hints agent, 2026-12-05, offline (no Studio); 2026-12-06 merged with main's rev 121 centred mode
selector and rev 123, reviewed and re-gated (section "2026-12-06 merge and review"). Owner session: `design/owner-input/2026-12-05-gamepad-session.md`
("Як переходити в меню?"; D-pad, R1 and L1 tried, Y never). Spec: GAME_SPEC §8 Input map and Gamepad hints,
rev 120; plan feature PAD-02 (status todo, the coordinator runs `game-plan.mjs`).

## Button map (gamepad)

| Where | Button | Does | Glyph |
|---|---|---|---|
| Idle, nothing selected | Y | selection onto the first rail button (Y again: off) | Y in the first rail button's corner |
| Idle, nothing selected | D-pad (any), L1, R1 | selection onto the first rail button (on release) | - |
| Rail selected | D-pad | moves along the rail (selection group), then on to the top strip | - |
| Rail selected | A | opens that panel (Roblox selection) | - |
| Rail selected, no panel | B | selection off the HUD | - |
| Panel open | B | closes it, selection back on its rail button | B on Close (in place of the X) |
| Idle, near a block | R2 | enters Thaw focus and heats while held | - |
| Thaw focus | R2 or A (held) | heats (beam) | R2 + A beside the cursor while neither is held |
| Thaw focus | left stick | moves the cursor | - |
| Thaw focus | B | leaves focus | B at EXIT's left end |
| Thaw focus, 2+ modes | L1 / R1 | power one step down / up, no wrap | L1 / R1 in the outer top corners of the centred selector's end buttons (rev 121) |
| Thaw focus | Y, D-pad | nothing (the rail is hidden) | - |
| Idle, at the base | X | Collect | - |

Glyphs show only while `UserInputService.PreferredInput` is Gamepad. They are the pad's own art
(`GetImageForKeyCode`: Xbox Y/B/RT/A/LB/RB, PlayStation triangle/circle/R2/cross/L1/R1); where no image
comes back the engine's short name ("Y", "RB").

## Code

- `src/shared/Logic/PadHints.luau` (pure): `input`, `shown`, `opensRail`, `backsOut`, `label`, `width`,
  `corner`, `fit`, `exitGlyph`, `pairSize`, `margin`, `thawRect`.
- `src/shared/Config/InputMap.luau`: `MENU_OPEN` (D-pad, L1, R1). Not an input context: the D-pad must reach
  Roblox's selection navigation untouched, so the controller only watches these keys.
- `src/client/UI/PadGlyph.luau`: a glyph plate with the pad's art or the short text.
- `src/client/Controllers/PadHintsController.luau` (order 60, after the reveal card's Exit claim): draws the glyphs, re-reads the art on
  `PreferredInput` / `GamepadConnected`, opens the rail on D-pad / L1 / R1 release, claims B to back out.
  The R2 + A pair is parented to `PlayerGui.BeamCursor.Cursor` (BeamController's dot), so it shows only with
  the gamepad cursor. Studio hook: `PlayerGui.Hud.PadQA:Invoke("state")`.
- `HudController`: `selectRail(onlyOpen?)` (top strip counts as HUD, hidden rail never selected), `onHud`,
  `cardClose`, rail `SelectionGroup`, `tvSafe` into `HudLayout.compute`.
- `HudLayout`: `TV_SAFE` 0.05, `marginFor(w, h, tvSafe)`; `compute` places the rail, EXIT and the toast
  limits from it (PowerLayout and RareFindLogic already use `layout.margin`).
- `PowerController`: gamepad L1 / R1 glyphs through `PadGlyph`, placed with `PadHints.fit` in
  `PowerLayout.glyphs`' slots (R1 right-aligned); input kind from `PadHints.input`; none while a charge card
  covers the hidden buttons; redraw on `PreferredInput` and `GamepadConnected`.

## Offline evidence

- `tests/PadHints.spec.luau`: 15 cases pass, `Power.spec` 17 pass (`lune run tools/sim/run_specs.luau
  PadHints.spec Power.spec`, 2026-12-06 after the merge). The new case checks L1 / R1 on the rev 121
  selector on all 13 HUD frames, 2 and 3 modes, with and without the Charge button, for an image (24 px) and
  a text (30 px) glyph: inside the end buttons at their outer corners (2 px inset), never over each other,
  the bar or the Charge button, buttons 12 px apart and under the bar, inside the frame margin and on the
  console frame inside the middle 90 %; the cluster centred on the 667 phone, HD 1080 and console frames;
  no power glyph for keyboard, touch or none.
- `--evidence "PAD-02-AC1=PadHints.spec (offline): glyphs only for Gamepad (touch / keyboard / remote none in every state); Y idle with rail, no panel, nothing selected; B on Close with a panel; B on EXIT and R2 + A while Thaw is not held in focus [Studio pending: look, Xbox / PlayStation art]"`
- `--evidence "PAD-02-AC2=PadHints.spec (offline): D-pad / L1 / R1 open the rail only in idle with nothing selected, no panel, no text box, no Roblox or emotes menu, rail shown; never in focus; D-pad in no input context, L1 / R1 Power steps, Y Menu; B backs out only idle + no panel + HUD selection [Studio pending: real presses]"`
- `--evidence "PAD-02-AC3=PadHints.spec (offline): console 1919 x 1021 Large: rail, EXIT, cluster (2 / 3 modes, charge) >= 5 % from the edges; 12 other frames identical with tvSafe off; EXIT word fits beside B on all 13 frames; cursor pair never over the dot and inside the margin; L1 / R1 inside the rev 121 centred selector's end buttons on all 13 frames [Studio pending: TV view]"`

## 2026-12-06 merge and review

- Merge of main (rev 121 selector `0c95670`, rev 123): only PowerController's header comment conflicted
  (kept main's rev 121 text plus the rev 120 PadGlyph note); GAME_SPEC, DECISIONS, PROGRESS keep both
  revisions in number order (120 before 123); `features.json` keeps main's counter 123 and the GAME_SPEC
  header follows it (main's header still said 114).
- APIs checked against the Creator Docs (2026-12-06): `UserInputService.PreferredInput` (KeyboardAndMouse,
  Gamepad, Touch, MicroGamepad; follows the last interaction, the right signal for "the pad was the last
  input"; `GamepadEnabled` is only a capability), `GetImageForKeyCode` (Xbox, PlayStation and Windows art for
  the connected pad), `GetStringForKeyCode(keyCode, format?)`, `GuiService.SelectedObject`, `MenuIsOpen`,
  `GetEmotesMenuOpen`. The docs suggest `InputActionLabel` for Input Action System actions; kept the
  GetImageForKeyCode plates because the menu-open keys are deliberately not actions.
- Fixes from the review: the L1 / R1 glyphs no longer draw over a charge card that covers the (hidden)
  selector on short phones; an open emotes menu counts as a Roblox menu for the D-pad / L1 / R1 rail open;
  PowerController's dead keyboard-label path removed (rev 121 has no keyboard glyphs).
- Gate on the merge (`build/pad/merge-gate.sh`, 2026-12-06): rbx-check PASS; `game-plan validate` ok (99
  features); trace_sim PASS; economy_sim PASSED; economy_model 32 pass / 0 fail; catch_sim FAILED only on
  the known CAT-03-AC9 cells (zones 7 and 8, zone 4 edge; identical to Integration 4's list); DOM specs 821
  passed / 39 failed / 127 skipped, new against `dom-baseline-625f26a` only the two known PetBuilder.spec
  edge-contact cases and CAT-01-AC2's 1 ms timing case (1.03 ms under parallel load; Catch.spec alone 38 / 0).
  `game-plan guard --base main`: "PAD-02 was added without a spec_revision bump" (rev 120 below main's 123,
  expected); `--base aac9d7c` (main before its counter passed 120): only UPG-01, changed on main by rev 123
  (f9f1484), not by this branch.
- Checked and left as is: glyphs hide on touch and keyboard (both controllers redraw on `PreferredInput`);
  L1 / R1 are never taken in Thaw focus (`opensRail` needs idle on press and on release; the Power context
  owns them there); `selectRail(true)` never clears a selection and never selects a hidden rail.

## Studio checklist (one batch, Controller Emulator first, then the owner's real pad)

Emulator: Studio > Test > Controller Emulator (connects Gamepad1; Xbox and PlayStation layouts). The
`PadQA` hook: `game.Players.LocalPlayer.PlayerGui.Hud.PadQA:Invoke("state")` from the client (command bar in
Play, client view) returns `input`, `shown`, `drawn`, `selected`.

1. Keyboard first (WASD, mouse): no glyph anywhere (`drawn` all false). Touch (Device Simulator, phone): none.
2. Press any emulator button: `input = gamepad`; Y glyph in the first rail button's top-left corner, the
   icon still readable, the badge dot (Daily) clear. Mouse move: the glyph goes away.
3. Idle, nothing selected: press D-pad Down (and separately Up, Left, Right, L1, R1): on release the selection
   ring is on the first rail button (Collection), not the second; the Y glyph hides. D-pad Down walks the
   rail; at its end it goes on to the top strip or stops (note which).
4. A on a rail button opens the panel; the Close shows the B art instead of the X; B closes it, the selection
   is back on that rail button; B again takes it off (no ring), the Y glyph comes back.
5. Y toggles the selection on and off the rail. With the Daily card open (an overlay, not a panel), B still
   closes the card (the B claim must not swallow it).
6. Walk to a block, press R2: focus opens, beam heats while R2 is held; R2 + A pair hidden while held, shown
   6 px right of the cursor after release; move the cursor to the right edge: the pair flips left. Hold A:
   the pair hides, the beam heats. B glyph at EXIT's left end, "EXIT" readable beside it.
7. In focus with 2+ power modes (QA Amber unlocked): the selector sits at the bottom centre (rev 121); L1 /
   R1 glyphs in the pad's art in the outer top corners of its end buttons (LB / RB on the Xbox layout, L1 /
   R1 on PlayStation), the flame icons still readable, nothing in the 12 px gaps; L1 / R1 step the mode; the
   rail does NOT get selected when focus ends after an L1 / R1 press (armed only when pressed in idle). With
   3 modes and the Charge button: no glyph over the Charge button or the overheat bar.
7b. Phone 667 x 375 (Device Simulator, landscape) with the emulator connected: the selector centred between
   the thumbstick and jump keep boxes, L1 / R1 inside its buttons, the lifted toasts above it; open the Thaw
   Charge card where it covers the selector: the L1 / R1 glyphs go away with the buttons and come back when
   the card closes. Then touch the screen: every glyph goes.
8. In focus, D-pad and Y: nothing happens to the menu (no selection ring appears after Exit).
9. Console / TV view: Device Simulator "Xbox One" (1920 x 1080, Large): the rail's left edge, EXIT's left and
   bottom edges and the centred selector's bottom edge are at least 96 px from the screen edges (screenshot
   with a 5 % frame overlay); text and glyphs readable at x1.5; no glyph in a gap.
9b. Desktop 1920 x 1080 window with the emulator: the same glyphs at the 12 px margin; mouse move hides them.
9c. The emotes menu open (gamepad): a D-pad press does not put the selection on the rail.
10. Owner session with the real controller (after the batch): the owner finds the menu without being told
    (watch which button they press first), and PAD-01-AC1 (R2 heats, B exits) in the same session.

## Open questions

- The R2 trigger's two `InputEnded` without `InputBegan` (owner log) are not addressed here: whether the Thaw
  action needs an `InputBinding.PressedThreshold` for the analog trigger is for the owner session (PAD-01).
- ButtonSelect (View / Share) keeps Roblox's auto-select, which may pick another button than the rail's first;
  left as is (not reported by the owner).
- GetImageForKeyCode's return without a connected pad is not documented; the text fallback covers an empty
  string.
- Should L1 / R1 switch the tabs of an open panel (Pets | Style, Achievements segments)? Not built; an owner
  call.
- The R2 + A pair follows the cursor and can pass over the centred selector when the cursor is aimed at the
  bottom centre (transient, the cursor moves); not prevented.
- D-pad presses a CoreGui consumes outside the Roblox and emotes menus (none known) are not filtered with
  `gameProcessedEvent`: unknown whether the engine marks an unbound D-pad press as processed; watch it in
  the batch.
