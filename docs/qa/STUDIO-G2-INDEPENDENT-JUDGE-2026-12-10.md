# Studio G2: independent visual judge (2026-12-10)

Independent review of the G2 captures in `docs/qa/img/g2/` (01 to 32). The judge did not capture them and ignored the scores in `STUDIO-G2-PETS-UI-2026-12-10.md`. That report was used only to map images to ACs. Each image was viewed once. No Studio, no code changes.

Rubric: each criterion the AC names, scored 1 to 5. PASS = all scores 4 or higher and no high defect. DEBT = a 3 or low/medium defects. FAIL = a score under 3, a high defect, or the AC cannot be judged from the captures.
Evidence lines follow `parseVisualEvidence` (`tools/lib/features.mjs`): `ref=`, `judge=`, at least 3 numeric scores; any 3 needs `debt`; any score under 3 is rejected by design (FAIL lines are listed so the plan tool refuses them).

## Visual ACs

| AC | Verdict | Main reason |
|---|---|---|
| FOL-05-AC5 | DEBT | Swap mode (04) looks the same as normal mode; at 1365x710 the panel covers the Income Rush chip; no phone or gamepad captures |
| FOL-06-AC5 | DEBT | Builds sheet is clean, but no capture shows Active on top sorting the grid (12 shows the Synergies tab); no 1080p or 1365 builds captures |
| QLT-02-AC1 | DEBT | Plate is neutral, but the detail plates for C, C+, A and S+ look almost the same; the negative views (reveal card, exhibit tag, pen focus card) are missing |
| CNT-02-AC1 | FAIL | Only 2 of the 5 views were captured (card and follower); no Golden sparkle on the follower; the star badge icon reads as a black blob |
| TTL-01-AC4 | DEBT | Clean grid with rarity-coloured names; the "Earned" label and the how-to line add clutter; no Take off state, no phone capture |
| ZON-10-AC3 | DEBT | Count is readable; in 24 the ice behind the count can't be seen; no clamp or toast captures |
| TAL-01-AC5 | FAIL | Image 32 shows the exhibit income row of a Common pet, not the talent line; bright, grey and max states not captured |
| SKL-01-AC7 | FAIL | Arrow can't be found at 150 studs (20); no 50-stud, dark-ground, Hearth ring, outline pulse or phone captures |
| HDL-02-AC1 | FAIL | Base-synergy card (26) has only Close, no "Put on base" action; member icons are dark |
| HUD-01-AC4 | DEBT | Stacking order is right; at 1365x710 the panel half covers the chip; the rail wraps |
| OPS-02-AC2 | PASS | Chip, tip and start toast all present and readable |
| ALB-01-AC7 | PASS (desktop only) | Desktop list and entry side by side, solid silhouette, readable swatches; phone and tablet still owed |
| ALB-01-AC8 | FAIL | No next milestone in the header of any capture |

Not visual (no `visual` verify kind): ALB-01-AC5, CNT-02-AC6, HDL-02-AC4. Findings that touch them are under "Cross-AC findings".

## Per-AC detail

### FOL-05-AC5 (quick-follow strip, swap)
Images: 29 (scored), 02, 04, 07, 32.
Scores: layout 4, readability 4, spacing 4, swap-mode clarity 3.
- Medium, 04: swap mode has no visible cue (no highlighted swappable tiles, no banner). It can't be told apart from 02.
- Medium, 29: at 1365x710 the panel top hides the bottom half of the "Income Rush" chip.
- Low: strip tiles are about 46 px at the 1920x747 viewport, just under the 48 px target (about 68 px at 1080p in 32). Gaps are 12 px or more.
- Missing: 667x375 phone and gamepad captures (the AC requires them; phone deferred by the owner).

`visual ref=docs/qa/img/g2/29-d1365-pets.jpg judge=opus-independent layout=4 readability=4 spacing=4 swap-clarity=3 debt=swap-mode-cue,chip-overlap-1365`

### FOL-06-AC5 (builds, Active on top)
Images: 06 (scored), 05.
Scores: layout 4, readability 4, spacing 4, build-state clarity 3.
- Missing: no capture of the grid sorted by Active on top. Image 12, cited for it, is the Synergies tab "Active" row.
- Missing: no Builds captures at HD 1080 or at the 1365 laptop frame. 05 and 06 use the 1920x747 viewport.
- Low: the panel behind shows through the Builds sheet (faint cards and buttons).
- Low: a purple sliver shows at the bottom-left corner of the sheet.
- Low: slot states (grey, blue, outlined) don't show which build is applied.
- Low: slot and Save buttons are about 46 px tall at 747 px height, borderline for 48 px. Gaps are 12 to 14 px.

`visual ref=docs/qa/img/g2/06-builds-saved.jpg judge=opus-independent layout=4 readability=4 spacing=4 state-clarity=3 debt=active-on-top-uncaptured`

### QLT-02-AC1 (Spark grade plate)
Images: 09 (scored), 02, 08, 10, 32; negative views 14 to 18, 20, 21.
Scores: neutral plate 4, readability 4, spacing 4, tier marks 3.
- Medium: the detail plates "◆ Spark C" (02), "C+" (32), "A" (08) and "S+" (09) are almost identical. The S+ shimmer can't be checked in a still. Only the release-mode card plates (10) show a clear outlined vs filled difference.
- Low: on the card the grade shows only in release mode (10). Confirm this is the intended reading of "Pets card".
- Missing: the reveal card, exhibit tag, pen focus card and block chip negative views (the Bestiary, follower tags and block tags show no grade, OK), and the phone frame.

`visual ref=docs/qa/img/g2/09-detail-Splus.jpg judge=opus-independent plate-neutral=4 readability=4 spacing=4 tier-marks=3 debt=tier-marks-indistinct`

### CNT-02-AC1 (variant views)
Images: 18 (scored), 08, 29.
Scores: palette 4, star rule 4, view coverage 2, readability 3.
- Missing: the ice, exhibit (pedestal, tag, focus card) and trade preview views. Scale (size 2.2) can't be checked.
- Medium, 18: the Golden follower shows no sparkle.
- Medium, 08, 29, 32: the star badge icon reads as a black cog or blob, not a star.
- Low, 18: the follower name tag "Silverbirch Stag" floats into the top-left HUD zone next to the gift button.
- OK: the follower has no star badge, and the card has the Golden chip and star count.

`visual ref=docs/qa/img/g2/18-cnt-follower.jpg judge=opus-independent palette=4 star-rule=4 coverage=2 readability=3`

### TTL-01-AC4 (titles wardrobe)
Image: 13.
Scores: layout 4, readability 4, spacing 4, text economy 3.
- Low: the "Earned" label on every row is redundant because only earned titles are listed.
- Low: the how-to line repeats the achievement rows (rev 111) and adds clutter against the minimal-text rule.
- Low: "Epic Eye" uses blue while Epic pets are purple elsewhere. If title rarity colours are meant to differ from pet rarity colours, OK.
- Missing: the "Take off" state (the worn title Stargazer is not in view) and the phone frame.

`visual ref=docs/qa/img/g2/13-titles.jpg judge=opus-independent layout=4 readability=4 spacing=4 text-economy=3 debt=redundant-labels`

### ZON-10-AC3 (species gate count)
Images: 25 (scored), 24.
Scores: readability 4, placement 4, ice backing 3.
- Medium, 24: the barrier ice behind "2 / 4 species" can't be seen. The count seems to float in the open gateway; on the ice wall in 25 it reads well.
- Low, 26 and 27: HUD toasts and the tip cover the gate count (world text).
- Missing: the "4 / 4" clamp, the short-prompt toast, the count disappearing on open, and the second-player view.

`visual ref=docs/qa/img/g2/25-barrier-3of7.jpg judge=opus-independent readability=4 placement=4 ice-backing=3 debt=ice-not-visible-24`

### TAL-01-AC5 ("On show" talent line)
Images: 32 (scored by QA), 02, 07.
Scores: layout 4, readability 4, state contrast 2, coverage 2.
- High (evidence): 32 shows "On show 2.1/s with bonuses (x2.1)" on a Common pet. That is the exhibit income row, not the talent line. The real talent lines are in 02 (Mythic, "On show: Catch Coins +24%", pet following) and 07 (Epic, "On show: Cooling +5%"). Both are 40 characters or fewer, and Common pets correctly show no Bonus row.
- Missing: a side-by-side of bright (counts) and grey (off show), the "(max)" state, the 13 HUD frames, and the Bestiary L4 abilities line.
- Low: the income row reuses the "On show" label right below the talent line and adds "with bonuses (x2.1)" clutter.

`visual ref=docs/qa/img/g2/32-d1080-pets.jpg judge=opus-independent layout=4 readability=4 state-contrast=2 coverage=2`

### SKL-01-AC7 (Keen nose marker)
Images: 21 (scored), 20a, 20, 08, 09.
Scores: arrow readability 4, no GUI marker 5, coverage 2.
- Medium, 20: no arrow can be found at 150 studs.
- OK: at 90 studs (20a) and 20 studs (21) the magenta arrow is about 40 to 60 px tall and clear. No screen pin.
- Missing: 50 studs, dark ground, the bob/pulse and Thaw-focus hide, the Hearth ring, the Keen outline pulse, and the phone frame (the AC is set on a phone).
- OK: the Pets detail skill line fits (08 "Following: Sure-foot, walk +4.5%", 09).

`visual ref=docs/qa/img/g2/21-keen-20.jpg judge=opus-independent arrow-readability=4 no-gui-marker=5 coverage=2`

### HDL-02-AC1 (synergy reveal card)
Images: 26 (scored), 03.
Scores: layout 4, readability 3, completeness 2.
- High, 26: the base-synergy card (Tide Pool, "Synergy unlocked!") has only Close. The AC requires "Put on base", which sends HuddleBase. The follow card in 03 correctly shows "Follow them".
- Medium, 26: the member icons are dark and low-contrast on the card.
- Low, 03: the card sits over the open Pets panel with no scrim. The panel's Follow and Base buttons show clipped under its bottom edge.
- OK: title, name, place icon beside the effect line, and the plain line.

`visual ref=docs/qa/img/g2/26-synergy-unlocked-base.jpg judge=opus-independent layout=4 readability=3 completeness=2`

### HUD-01-AC4 (chip tips and stacking, rail captions)
Images: 27 (scored), 22, 20a, 28, 19, 29.
Scores: stacking 4, readability 4, spacing 3, captions 4.
- Medium, 29 and 30: at 1365x710 the open panel covers about half of the "Income Rush" chip. At 1920x747 (02 to 17) the panel border clips the chip by a few px.
- Low, 28: at 1365 the rail wraps to two columns, leaving Trophies alone in a third row.
- Low, 22 and 27: tips and toasts sit over world text (the gate count, pet name tags).
- OK: the tip sits under its own chip, and the FTUE prompt and event toast stack below it with gaps (27, 28). "Upgrades" and "Trophies" fit their buttons.
- Missing: the rare-find banner in the stack, the gamepad select, and the 667x375 frame (deferred). The lingering tip (QA D2) needs a real-mouse check.

`visual ref=docs/qa/img/g2/27-hud-stack.jpg judge=opus-independent stacking=4 readability=4 spacing=3 captions=4 debt=panel-covers-chip,rail-wrap-1365`

### OPS-02-AC2 (live-ops boost)
Images: 19 (scored), 22, 27.
Scores: layout 4, readability 5, spacing 4.
- OK: the chip "Coins x2 4:58", the start toast "Event started: Coins x2 for everyone" and the tip "Event: Coins x2 for everyone" are centred and readable, with gaps.
- Low, 19: the "YOUR PEN" banner is cut by the top screen edge (not part of this AC).
- Missing (non-blocking): no capture of the chip gone after the window ends.

`visual ref=docs/qa/img/g2/19-hud-chips.jpg judge=opus-independent layout=4 readability=5 spacing=4`

### ALB-01-AC7 (Bestiary screen)
Images: 31 (scored), 14, 15, 16, 17, 30.
Scores: layout 4, readability 4, spacing 4, silhouette 5.
- OK: on desktop the list and entry sit side by side with no tabs. The L1 and L4 silhouette is a flat dark shape with no eyes or pattern (15, 16). Swatches are about 48 px with readable chances underneath (15, 17). Entry lines scroll inside the entry area.
- Low, 15: the second swatch row shows "Comets" and "Great Ice" under '?' swatches, cut by the panel bottom. Confirm this is the source label, and that the chance still shows for uncaught variants.
- Low, 31: the first list row is cut at the top. Low, 14 to 17 and 30 to 31: the octagon button in the preview corner has no clear meaning.
- Missing: phone and tablet presets, the phone entry page and Back, and turning of the preview (can't be checked in a still).

`visual ref=docs/qa/img/g2/31-d1080-bestiary.jpg judge=opus-independent layout=4 readability=4 spacing=4 silhouette=5`

### ALB-01-AC8 (Bestiary header, no Embers)
Images: 30 (scored), 14, 31, 24, 28.
Scores: header content 2, readability 4, no Ember 5.
- High: no header capture (14 to 17, 30, 31) shows the next milestone. They show only "N / 151 found", the bar and the bonus.
- OK: no Ember text or chips, and no ember pit at the entrances seen (24, 25, 28).
- Missing: the phone header.

`visual ref=docs/qa/img/g2/30-d1365-bestiary.jpg judge=opus-independent header-content=2 readability=4 no-ember=5`

## Cross-AC findings

- ALB-01-AC5 (not visual): the L0 entry shows "Not found yet. Thaw blocks to discover it." (30, 31). The AC says L0 shows the number only and no hints; this also breaks the minimal-text rule. Medium.
- HDL-02-AC4 (not visual): the tab sentence "A synergy works when all its pets follow you or are on base." is a single short line, and no "huddle" text appears in 03, 11, 12 or 26. OK.
- QA report mapping errors: image 12 is not FOL-06 "Active on top"; image 32 is not the TAL-01 talent line.
- Release mode (10) shows the explainer "Tap pets to pick them for release. Locked, shown and following pets stay.". Low, minimal-text rule.

## Captures still needed

FOL-05 swap mode with a visible cue, phone and gamepad. FOL-06 Active-on-top grid, and Builds at HD 1080 and 1365. QLT-02 reveal card, exhibit tag, pen focus card and phone. CNT-02-AC1 ice, exhibit and trade preview for a size 2.2 Golden ★3 pet. TTL-01 Take off state and phone. ZON-10 "4 / 4" clamp and the toast. TAL-01 bright, grey and max lines and the Bestiary L4 abilities line. SKL-01 50 and 150 studs on snow and dark ground, the Hearth ring, the outline pulse and phone. HUD-01 rare-find banner stack and gamepad. ALB-01-AC7 and AC8 phone and tablet.
