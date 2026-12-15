# UI size pass (spec rev 53)

Owner, 2026-12-04 playtest (translated): "[While you were away popup] this little window is quite
small. Try to unify the size of windows, fonts and so on across the game."

Goal: one size system for every player-facing window, popup, card, banner and toast. The same kind of
element gets the same size, text sizes, padding, button height and gaps, scaled the same way on every
device. Tokens: `src/shared/Logic/UiSizes.luau`. Shared chrome: `src/client/UI/Dialog.luau`.
Checks: `tests/UiSizes.spec.luau` (offline: `lune run tools/sim/run_specs.luau UiSizes.spec`).

All sizes are logical px: screen px divided by the HUD UIScale (`HudLayout.scaleFor`: 1 on phones and
small desktops, up to 1.25 on desktop, short side / 450 up to 1.7 on tablets, 1.5 on a console).
"compact" is HudLayout's phone-sized frame (logical height under 500 or width under 600; tablets in
landscape are compact too).

## Audit: screen windows in src/client (before -> after)

Text sizes are regular / compact where they differ. "Scales" means the window sits under a root with
the HUD UIScale.

| Window (ScreenGui) | Size before | Text before (title / body / small) | Buttons, pad, corner before | Scales before | After |
|---|---|---|---|---|---|
| Away card (`Away`, AwayController) | 300 x 108 screen px, fixed | 22 / 20 / 16 | close 44 hanging over the corner (x +8, y -4); pad 16 / 12 / 14; corner 14 | no (default insets, no UIScale) | `popup` tier: 420 wide (366 / 296 on portrait frames), height from the measured text (about 130 on phones, 136 on desktop); 32/28 title, 24/20 amount, 20/18 cap; close 48 at 8 px from the corner; pad 16; corner 16; CoreUISafeInsets + HUD UIScale (UI/Dialog); placed clear of the rail and touch controls; rebuilt on resize. On screen: HD 1080 about 523 x 170 px (was 300 x 108). |
| HUD panel card (`HudPanel`: Pets with the Titles tab, Bestiary, Upgrades, Settings) | 0.45 x 0.72 of the frame (520-760 x 380-640); phones min(w - 24, 600) x (h - 16) | title 28 on every frame; content 18-24 (own layouts) | close 48 at 8 px; body 16 px in, 64 px down; corner 16; content buttons 48 | yes | Same size (now the `panel` tier). Title 32/28 (was 28 everywhere), title row from 16 px (was 20) like the tabs. Tokens for corner, close, body insets. |
| Daily card (`Daily`) | min(720, w - 24) wide, height from the tiles | title 32 / 26, subtitle 18 / 16, day 18 / 16 | close 48 at the padding, centred on a two-line header; Claim 60 / 52 (text 26 / 22); pad 20 / 14; corner 16 | yes | Same width (`wide` tier). Title 32/28 in the title row beside the close (8 px from the corner); subtitle 20/18 under it (was 16 on phones, under the floor); day text up to 20/18; pad 16; Claim unchanged (primary token). Tiles: 94 px tall on Galaxy A06 (was 107), 114 on desktop (was 111). |
| Reveal card (`Reveal`) | 420 one column; landscape phones two columns 572 x 260 | name 34 / 28, rarity and Coins 24 / 20, badge 22 / 18 | no buttons (tap to dismiss); pad 14; gap 12; corner 18 | yes | Same width (`popup` tier). Name 32/28 (title size), lines 24/20 (body size), pad 16, corner 16. Model 4 px smaller in two columns (228 vs 232). |
| Rare-find banner (`RareFind`) | 240-460 wide | header 20 / 18, lines 22-20 / 20-18 | no buttons; pad 16 / 8; corner 14 | yes | Unchanged: already on the HUD scale, at or above the HUD text size, own spec (Jui01). |
| Toasts (`Hud` root) | auto, at most 480 | 20 (badge 26) | pad 8 / 14 / 6 / 6; corner 12 | yes | Unchanged (HUD text token 20, small corner 12). |
| HUD chips, Coins pill (`Hud` root) | chips 36 / 38 tall, Coins 44 / 52 | chips 20, Coins 30 / 26 | pills | yes | Unchanged (HUD tokens). |
| Top strip (`HudTop`, TopbarSafeInsets) | 48 px buttons, status chips 48 | 20, sub 18 | 48 px, 12 px gaps | no, by design (Roblox top bar strip in screen px) | Unchanged. |
| Tooltip (`Hud` root, desktop hover) | 34 tall | 18 | pad 10; corner 8 | yes | Unchanged. |
| FTUE prompt chip (`Ftue`) | 34 tall, auto width | 20 screen px | pad 16; pill | no | HUD chip: height 36 / 38 (HUD layout), text 20, under the HUD UIScale (on HD 1080: 25 px text, was 20). The tutorial hand stays in screen px (it follows a world point). |
| Panel steps and content (confirm step, rename step, Pets detail, Titles cards, Bestiary, Upgrades rows, Settings) | inside the panel body | step titles 24; lines 18-20; Pets name 22 / 18 | buttons 48, 12 px gaps (own layouts and specs) | yes (panel) | Unchanged: step titles already equal the body token (24); every number is pinned by its own layout spec (PetsPanel, Rename, Titles, Album, Cnt02). |
| Beam cursor (`BeamCursor`) | 22 px dot | - | - | no | Not a window; unchanged. |

World-space UI (BillboardGui / SurfaceGui) is outside this pass: the pen's focus card (250 x 100 px,
name 24, info 18, rate 20; its size also feeds the tag declutter in screen px), ice block chips,
catch ring hints, pen tags, the base sign, follower and title tags. Candidate follow-up: scale the
pen's focus card with the HUD scale (and its declutter rect) so it matches the windows on 1080p and TV.

Known floor gap (not changed here): the Daily tiles' day label ("Tomorrow") is a TextScaled label
with a 12 px minimum; on a 77-83 px phone tile it draws at about 15 px. Fixing it needs a wider tile or
a shorter word (a text change); left for an owner call.

## Tokens (`Logic/UiSizes`)

| Token | Value | From |
|---|---|---|
| Window margin / edge | 12 from the safe frame's sides, 8 from top and bottom | Daily, reveal |
| Gap | 12 | HudLayout gap rule at 48 px |
| Padding | 16 | panel body inset |
| Corner | 16 windows, 12 buttons / tiles / toasts | panel and Daily cards; Theme.size.corner |
| Button | 48 (touch floor) | everywhere |
| Primary button | 60 / 52 tall, text 26 / 22 | Daily Claim |
| Close button | 48, 8 px from the top and right edges | panel card |
| Header | the title row (8 + 48) and 8 px: the body starts 64 px down | panel card |
| Text: title | 32 / 28 (display font) | Daily title (desktop), reveal and panel title (phone) |
| Text: body | 24 / 20 | reveal lines |
| Text: caption | 20 / 18 (phone floor) | new floor-safe caption (Daily subtitle and Away cap were 18 / 16) |
| Text: button, HUD | 20 | Kit.textButton, HUD chips and toasts |

Window tiers (width = clamp(share x frame width, min, max), never wider than the frame minus 2 x 12):

| Tier | Min | Max | Share | Windows |
|---|---|---|---|---|
| popup | 280 | 420 | 1 | Away card, reveal card (one column) |
| wide | 280 | 720 | 1 | Daily card |
| panel | 520 | 760 (phones: up to 600) | 0.45 | HUD panel card |

The tiers reproduce the approved widths exactly (UiSizes.spec pins the old formulas), so the only
window whose size changes is the Away card.

## Placement of a popup

`UiSizes.place` (through `HudLayout.popupRect`) centres the popup in the safe frame, then moves it as
little as possible, sideways or up and down, to keep 12 px from every rail button and the touch keep
boxes. The 667 x 375 phone moves the Away card 9 px right of centre (the 2 x 2 rail ends 3 px short of
it). On the 320 px portrait frame no spot clears the rail column, so the card stays centred and draws
over the rail (as the Daily and reveal cards do there); the spec pins that this is the only such frame.

## Spec numbers that changed (all other specs unchanged and passing)

- Reveal card: name 34 -> 32 (desktop), padding 14 -> 16, corner 18 -> 16. Reveal.spec checks fit,
  size against the old card and the 18 px floor; all still pass without edits.
- Daily card: title 26 -> 28 and subtitle 16 -> 18 on phones, subtitle 18 -> 20 on desktop, padding
  20 / 14 -> 16, close button moved to 8 px from the corner. Daily.spec passes without edits.
- Panel card: title 28 -> 32 on larger frames; size and body insets unchanged, so PetsPanel, Rename,
  Titles, Qlt02 and Cnt02 (body = card - 32 x card - 80) are unchanged. The Console 1080 pane rule
  stays `page`: the pane's room did not change.

## Studio checks for the coordinator

Screenshots at ActualResolution (LESSONS: Device Simulator scaling) on HD 1080, Console 1080 (Large),
iPad, Galaxy A06, the 667 x 375 phone and iPhone 17 Pro:

1. Away card (set AwayAt / AwayStored / AwayCap / AwaySeconds on the player, or rejoin after 10 min):
   clearly bigger than before, title on one line on desktop, close 48 px in the corner, no overlap
   with the rail, thumbstick or jump button; resize the window with it open.
2. Daily card: title row beside the close, subtitle under it, tiles and Claim with 12 px gaps.
3. Reveal card (catch a pet): same look, corner 16, name 32 on desktop.
4. Pets panel and Bestiary: title 32 on desktop, aligned with the body; tabs unchanged.
5. FTUE prompt chip (new profile): same height and text size as the Coins row chips on HD 1080 and a
   phone, under the Coins pill, toasts below it.
