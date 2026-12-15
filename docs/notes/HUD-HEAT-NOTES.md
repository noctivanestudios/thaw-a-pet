# HUD owner fixes (spec rev 107, 2026-12-05)

Owner input: `design/owner-input/2026-12-05-hud-heat-notes.md`. Decisions: `design/DECISIONS.md`
"spec revision 107". Offline only (no Studio in this round).

## What changed

- **Heat counter = Coins pill size.** `HudLayout.statSize` returns one size for both stats: 44 px tall,
  26 px number, 30 px flame on compact frames; 52 / 30 / 38 px elsewhere. `HudController` already sizes
  both pills from it (`sizePill`), so the controller needed no size change. Placement rules unchanged.
  Lines now: beside the Coins pill on every landscape phone, the iPad, desktop, TV and the 390x750
  portrait phone; under it on the 320 px portrait phone and the Fire HD 10 (new: 299 px column right of
  its row of five rail buttons, the pair needs 304); hidden in the 560 px desktop window.
  `boostLineBelowFits` measures the boost line under the real (taller) counter. On the 320 and 375 px
  portrait strips the top strip's overflow moves down by up to 8 px (same arrangement).
- **No Notes count badge.** `HudController.setCount`/`count`/`pulseCount`, the HudQA `count`/`setCount`
  commands, `HudLayout.countBadge`/`BADGE*`/`badgeClearance`/`badgedIcon`/`NOTES_INK`/`ICON_INSET` and
  `NoteLogic.openCount` are removed (nothing else used them). `NotesController` no longer polls the
  player's zone. The clipboard keeps `HudLayout.iconBox`. Open path unchanged: rail button `Notes` ->
  `HudController.open("Notes")` -> the panel NotesController registers.
- **Bestiary header.** `AlbumLogic.headerBonus` joins with " | ": "+2% income | Heat +5%".

## Offline evidence

- `lune run tools/sim/run_specs.luau HeatHud.spec Notes.spec Ui.spec Heat.spec Album.spec`: all pass
  (HeatHud pins the counter's sizes equal to the Coins pill's and the line per frame; Notes.spec pins
  that no badge API remains, the icon box, and that the HUD and client rail lists match).
- The open click itself (Activated -> open -> build) runs only in Studio: client controllers are not
  loadable offline (`tools/sim/lune_env` mounts `src/shared`, `src/server`, `tests`, `world`).

## Studio checklist (after the merge; one pass)

1. Desktop, 1365x710 window (no Device Simulator): Play. The Coins pill and the Heat counter have the
   same height and number size (`PlayerGui.Hud.HudQA:Invoke("heat")`: `rect.h` equals `coins.h`, 52;
   line `coins`); 12 px between the two pills; the rail, chat and player list keep 12 px. Give a boost
   (any boost chip): the boost row sits 12 px under the pills; toasts 12 px under the boost row.
2. Device Simulator 667x375 (and iPhone 17 Pro): same checks at 44 px (`rect.h` 44, line `coins`);
   12 px from the top-bar strip buttons and chips, the touch thumbstick and jump keep boxes and the
   bottom toast. Screenshot both frames in a visual-review subagent.
3. Fire HD 10 and the 320 px portrait phone: the counter under the Coins pill (line `boost`), 12 px
   from it; with a boost the boost row goes 12 px under the counter; the top strip's overflow buttons
   keep 12 px from the counter.
4. Notes button on desktop and 667x375: no red count and no pulse anywhere (walk from the pen into
   Birch and back); the clipboard centred in the button (no `Count` child under the Notes button).
   Tap Notes: the Field Notes panel opens (`NotesController.debugState().open` true, zones listed);
   tap again or Close: it closes. Gamepad/keyboard selection of the button opens it too.
5. Bestiary on 667x375 and desktop with a milestone bonus and research level >= 1: the header reads
   "+N% income | Heat +M%" with one space each side of "|", clear of the progress bar (on main the
   narrow bar still runs under the text until the Wishlist branch's `headerParts` lands).
6. Console: no new errors or warnings from HudController, NotesController or BestiaryController.
