# Studio QA batch B68-1 (UI, phone, desktop, tablet) - 2026-12-10

Tester: qa-engineer (Sonnet 5.5), sole Studio driver. Build: `integration-10` at `b92188d` (merge of `fix/g4-crater-slick`), World.BUILD_VERSION 68.
All images: `docs/qa/img/b68-1/<name>.jpg` (73 files). Evidence lines below are `judge=qa-self` drafts; an independent judge re-scores. Nothing is marked done here.

## Commands and results

| Step | Result |
|---|---|
| `git log -1` | `b92188d Merge branch 'fix/g4-crater-slick' into integration-10` (merge present) |
| `tools/studio/rebuild-edit-world.luau` (edit world) | BuildVersion 68, LintFails 0 (the call timed out once, "Target is not reachable"; re-query confirmed 68 / 0, Shared restored to 1 copy) |
| Static checks (stylua, selene, luau-lsp, rojo build) and unit tests | NOT run: this batch was Studio UI/phone evidence only, no source changed |
| Play started by me, stopped at the end | stopped ("Game Stopped") |

Setup (test place only, QA-marked profile, dropped at session end): test player NoctivaneDev; QA `grantPet`, `followSlots`, `exhibit`, `liveops boost`, `bestiary`, `set zones/album`, `heartwood open/move`, `teleport`; synthetic `Notify huddle` and `KeenNose` events from the server; HudQA / PetsQA / ZonesQA hooks on the client. Devices through StudioDeviceSimulatorService with ActualResolution: HD 1920x1080 (`hd_1080`), 1365x710 (`average_windows` + `SetResolutionAsync`), entry phone Samsung Galaxy A06 800x360, mid phone iPhone 13 844x390, tablet iPad 10th gen 1180x820. A runtime audit module (not saved) listed buttons under 48 px, text under 18 px, clipped text, overlaps, gaps under 12 px per view; its false positives are noted per view. Clicks on buttons only worked through the QA MCP `simulate_mouse_input` (used one call at a time, never together with the primary MCP's input); primary MCP clicks and keys did not activate GUI buttons.

Spec note: the task said 667x375 for QLT-02 and "an Entry-level phone landscape"; I used the A06 (800x360) as the entry phone and iPhone 13 (844x390) as the mid phone. 667x375 was NOT captured (see Not tested).

## Per-AC results

PASS = every named view captured on the named devices and the AC text holds. PARTIAL = some views or devices missing, what was captured holds. MISSING = could not be captured. FAIL = a captured view contradicts the AC.

| AC | Verdict | Evidence (images) | Notes |
|---|---|---|---|
| HDL-02-AC1 | PARTIAL (layout PASS, action press MISSING, tablet MISSING) | `iph13-huddle-card-base`, `iph13-huddle-card-follow`, `a06-huddle-card-base`, `a06-real-huddle-card-3members`, `d1080-huddle-card-follow`, `d1365-huddle-card-base`, `real-huddle-card-reef-watch-3members-1365` | Title "Synergy unlocked!", name, member icons at full colour, place icon beside the effect line, plain line, action ("Put on base" / "Follow them") + Close; text 18-20 px; no overlap; 12 px between the two buttons. Real (non-forced) cards with 3 members seen on A06 and 1365. Pressing the action button (HuddleBase/HuddleFollow) not tested. Synergies tab list at 1080: `d1080-synergies-tab` (rows show 0/2 following / on base, icons, one action). |
| ALB-01-AC5 | PASS | `iph13-bestiary-list`, `iph13-bestiary-found-L4`, `a06-bestiary-list-L1`, `tablet-bestiary-L1-side-by-side`, `d1080-bestiary-found-L4`, `d1365-bestiary-unfound-L4` | Header "40 / 151 found", progress bar, "+17% income | Heat +20%", "Next: Birch Backwater 11 / 15, +5% income" on every device; the Heat part drops at level 0 and is "+5%" at level 1. |
| ALB-01-AC7 | PARTIAL | `iph13-bestiary-unfound-L4`, `a06-bestiary-unfound-L1`, `d1080-bestiary-unfound-L4`, `d1080-bestiary-unfound-L0`, `d1365-bestiary-unfound-L4` | L0 entry: "???" and number only, "?" tile, nothing else. L1: flat silhouette + zone line. L4: flat dark silhouette on a zone-tinted panel, 6 swatches (48 px) with chances (87.10 / 10.00 / 2.50 / 0.40 and "Comets", "Great Ice" labels; no chance shown for those two, confirm intended). Found entry shows coloured swatches. Tablet shows list and entry side by side. |
| ALB-01-AC8 | PARTIAL | `iph13-bestiary-list` (phone list, then entry page + Back), `tablet-bestiary-L1-side-by-side` | Phone: list then entry with Back; tablet side by side; text 18 px. MISSING: scroll smoothness, turning preview, abilities line at L4 of a found entry. |
| FOL-05-AC5 | PARTIAL (visuals PASS) | `iph13-swap-mode`, `a06-swap-mode`, `tablet-swap-mode`, `d1080-swap-mode`, `d1365-swap-mode`, `iph13-pets-panel`, `a06-pets-panel`, `tablet-pets-panel`, `d1365-pets-panel-chips` | Follow with full slots enters swap mode: gold pulsing rim on every strip tile (distinct from normal). Tile tap swapped in 0.11 s, server followers confirmed; tapping elsewhere cancels with no change. Strip tiles 48x48 phone/1365, 81 tablet, 79 desktop. Gaps are 8 px (phones, 1365) and 9 px (desktop): below 12 (defect D4). MISSING: gamepad, traded-pet refusal, 1-slot direct swap. |
| FOL-06-AC5 | PARTIAL | `iph13-builds-active-on-top`, `a06-builds-active-on-top`, `tablet-builds-active-on-top`, `d1080-builds-active-on-top`, `d1365-builds-active-on-top` | Builds sheet: Follow 1-3 / Base 1-3 with Save buttons and "Active on top" toggle (ON); buttons 80x48 (iPhone 13), 57x48 (A06), 135x81 (tablet), 12 px gaps. Pin ON puts followers then exhibit pets first, pin OFF changes the order (numeric). Defects D5 (sheet translucent, ghost buttons behind, purple sliver bottom-left). MISSING: persistence across rejoin, save/apply a build. |
| HUD-01-AC4 | PARTIAL | `iph13-hud-stack-chips-tip-banner-toast`, `a06-hud-chips-tip`, `tablet-hud-chips-tip-banner-toast`, `d1080-hud-stack-banner-toast-tip`, `d1365-hud-stack-banner-toast-tip` | Boost chips, chip hover tip, rare-find banner, then toast stack in order with gaps; panel no longer covers the chips at 1080 (22 px above the panel) or 1365 (chips end y=110, panel top y=121). Rail is icon-only at 1365 and on phones; captions only at 1080 (16 px "Pets/Bestiary/Upgrades/Shop/Trophies", all fit). MISSING: 667x375, gamepad select, FTUE prompt in the stack. |
| TTL-01-AC4 | PASS | `iph13-titles`, `iph13-titles-takeoff`, `a06-titles-takeoff`, `d1080-titles-takeoff`, `d1365-titles-takeoff` | 15 cards = exactly the earned set; rarity-coloured names; Wear / "Take off" with "Wearing"; no "Earned" or how-to line; buttons 104x48, text 18, no overlap. Tablet checked numerically only (no image). Low note D10: Epic title blue vs Epic pet purple. |
| QLT-02-AC1 | PARTIAL | `iph13-detail-Splus`, `iph13-release-plates`, `tablet-detail-Splus`, `d1080-pets-detail-Splus`, `d1080-detail-A`, `d1080-release-plates`, `cnt02-card-golden3-1365`, `cnt02-exhibit-focus-card`, `iph13-bestiary-found-L4`, `iph13-hud-stack-chips-tip-banner-toast` | Plate is neutral (dark chip + diamond): F/C+ small dim, A bright rim and filled diamond, S+ large white diamond with sheen; detail line "S+, +25% income", "A, +13% income", "C+, +3% income"; text 18 px. No grade on: block chip (seen "Common / Acorn Squeak / Medium: Thawable"), exhibit tag and pen focus card ("Epic Golden +1,355 Coins/s"), Bestiary entry and row. Follower tag: no grade seen but the tag is clipped (D7). MISSING: reveal card (cannot drive a real thaw through the MCP; a fresh module copy has no GUI), phone at 667x375 (used 844x390 and 800x360), wild-block "no Spark attribute" check. |
| CNT-02-AC1 | PARTIAL | card `cnt02-card-golden3-1365`, exhibit `cnt02-exhibit-focus-card`, follower `cnt02-follower-day` (+ `cnt02-follower-night-name-tag-clipped`), trade preview `cnt02-trade-preview-substitute` | Golden size 2.2 star 3 silverbirch_stag. Card: gold palette, sparkle, star badge (3). Exhibit: pedestal fit, gold palette, tag and focus card without star badge or count. Follower: gold at day (olive at night/fog), no badge on the tag, scale ~1.7x the player; sparkles faint (two dots). Trade preview rendered with `PetDisplay.tradePreview` in a test ScreenGui (the real trade window needs two players): gold, sparkle, badge 3. MISSING: ice view (no QA path forces a Golden star-3 block). |
| ZON-10-AC3 | PASS on 1365 + A06; two sub-checks MISSING | `zon10-count-1of4-nametag-overlap`, `zon10-count-2of4-ice-backing`, `zon10-count-clamp-4of4-found6`, `zon10-short-toast-2more`, `zon10-opened-count-gone`, `a06-zon10-count-2of4` | Amber barrier, player side: "2 / 4 species" on the pale ice plate; count rises (1 -> 2 -> 4); with 6 species found it clamps at "4 / 4 species"; the unlock path short toasts "Find 2 more Birch Backwater species first."; the count and plate are gone once the zone is open. Defect D6 (low contrast). MISSING: a count of exactly 3, "plus the Coins need when short too", "another player sees only their own count" (single player), phone toast frame. |
| OPS-02-AC2 | PASS | `d1080-hud-stack-banner-toast-tip`, `d1365-hud-stack-banner-toast-tip`, `iph13-hud-stack-chips-tip-banner-toast` | Boost chip "Coins x2 mm:ss" and hover tip "Event: Coins x2 for everyone" stay readable through timer ticks (10 s on hover); toast "Event started: Coins x2 for everyone"; the chip is gone after the window ended (chip list shows only Income Rush); server `state` income x2.00 while the boost runs (1.93e9 -> 3.86e9/s). Catch-coin doubling not measured. |
| TAL-01-AC5 | PARTIAL | `iph13-detail-talent-max`, `a06-detail-talent-max`, `d1080-detail-A` | Epic talent pets: "On show: Cooling +5%" bright (242,247,255) when on show, same text grey (174,184,201) when off show; Precision "+8% (max)" / "+16% (max)" bright; Common-Rare pets show no talent line; 18 px. MISSING: Bestiary L4 abilities line on a found entry. |
| SKL-01-AC7 | PARTIAL | `keen-20studs-snow`, `keen-50studs-snow`, `keen-90studs-snow`, `keen-150studs-snow`, `keen-90studs-dark-ground`, `hearth-glow-pen`, `hearth-reach-ring-20studs`, `iph13-detail-talent-max` | Keen arrow (pink, over the rarity chip, camera-facing) at 20/50/90/150 studs on snow with the camera exactly that far (20.2/50.1/90.0/150.0 studs); 90 studs on dark cobble also read. The arrow is forced through the KeenNose remote (the wolf's server range is 100 studs, so the 150 view tests the client size band only). Hearth: warm glow under flare_fennec and an orange ground ring at the 20 studs reach, on cobblestone (desktop only). Pets detail "Following: Keen nose, 100 studs" bright, "Following: Sure-foot, walk +4.5%" grey; both fit. Defects D2, D3. MISSING: 150 studs on dark ground, Hearth on snow/phone, outline pulse as seen on screen, hide during Thaw focus. |

## Defects

| ID | Sev | Where / device | Repro | Expected vs actual |
|---|---|---|---|---|
| D1 | Medium | Pets panel, A06 800x360 and iPhone 13 | Open Pets with follower strip, Builds, Filter on a phone | The pet grid is ~60 px (A06) / ~78 px (iPhone 13) tall, about one row; on A06 the detail Spark/Income/Zone rows sit under the button row and need scrolling. Tablet and desktop fine. |
| D2 | Medium (unconfirmed) | Keen nose outline, desktop snow | Fire KeenNose with a block id, look at the block (20-150 studs) | The Highlight exists (Enabled, Adornee = the block, depth Occluded, outline transparency 0.32, fill 0.86) but no pink outline or tint is visible on the block in any of the 5 captures; the arrow is. May be a capture limit of Studio; verify on a device. Images `keen-*`. |
| D3 | Low | Keen arrow, 150 studs | As D2 at 150 studs | The small arrow lands on the "Common" word of the rarity chip (`keen-150studs-snow`). |
| D4 | Low | FOL-05 / Pets panel, all phones, 1365, desktop | Open Pets | Gaps 8 px (phones, 1365) and 9 px (desktop) between strip tiles, Builds, Close, Show best and the tabs; spec says 12 px. |
| D5 | Low | Builds sheet, all devices (strongest tablet/desktop) | Pets > Builds | Sheet is translucent, the panel buttons ghost through it; a small purple sliver at the bottom-left of the sheet. |
| D6 | Low | ZON-10 count plate, 1365 and A06 | Walk to the Amber barrier | Grey-white outlined text on a pale cream plate is low contrast; at 1/4 the player name tag overlaps the count (`zon10-count-1of4-nametag-overlap`). |
| D7 | Low | Follower name tag of a 2.2 Golden pet, desktop 1365 | Follow the golden stag next to the pen | The tag rides above the very tall model and ends under the top HUD ("YOUR PEN" plate, Clear Skies chip); only "Silver..." shows (`cnt02-follower-day`). |
| D8 | Low | Pen focus card, 1365 | Stand close to a pedestal, look up | The focus card sits behind the HUD coin/boost chips at some camera angles (`cnt02-exhibit-focus-card-behind-hud`). |
| D9 | Low | Boost chip, iPhone 13 and A06 | Chip "Income Rush 13:53" | Text bounds exceed the box by 4 px (audit); looked fine on screen. |
| D10 | Low | Titles | Style > Titles | Epic title colour is blue; Epic pet colour is purple. Confirm intended. |
| D11 | Low | Release mode, phones | Pets > Release | The status plate overlays the bottom of the grid. |
| D12 | Info | Bestiary L4 entry | Open an unfound entry | "Comets" and "Great Ice" swatches show a label, no chance; confirm intended. |
| D13 | Info | Huddle cards | Give a profile 151 species at once | Dozens of real cards queue back to back (about one per 3 s); only a QA artifact unless a migration can do this. |

Defects found by the audit that I judged false positives: HudTop strip at y=-53 "offscreen", SwapCancel full-body catcher overlap, rail "under thumbstick" on desktop, detail rows scrolling under the button row on desktop.

## Performance Simulator

Not found. What I looked for: Studio toggle actions (`list_plugin_actions`: only "Show simulation bar", Performance Diagnostics, Player Emulator, Controller Emulator), StudioDeviceSimulatorService members (no graphics-quality or memory-cap methods), a PerformanceSimulatorService (absent), RobloxPluginGuiService (nil), the DeviceSimulatorToolbar GUI (not visible). Substitute on A06 in the hub: set `settings().Rendering.QualityLevel` from Level21 to Level01 and sampled 30 RenderStepped frames and Stats; both samples returned identical numbers (66.6 ms avg, 5613 MB, 94,631 instances, 13,234 primitives), so the sample is inconclusive and the setting was restored. These are the PC's Studio numbers, never phone FPS. A chase run on the entry phone was not done.

## Heartwood at player eye (owner, no judging)

Reached with QA `heartwood open` + `move` (Heartwood re-closed after), player on the court at (0, 3.6, -3990), camera at eye height ~5 studs, scriptable, huddle cards hidden.
1. Trunk foot and root flare from the court: `docs/qa/img/b68-1/heartwood-1-trunk-foot-from-court.jpg` (trunk face is 33 studs from the camera; strong gold bloom washes the bark edges).
2. One root close-up (Buttress1 side): `docs/qa/img/b68-1/heartwood-2-root-close-up.jpg`.
3. The view up the trunk: `docs/qa/img/b68-1/heartwood-3-view-up-trunk.jpg`.
Note: with the player elsewhere the roots, court and ground do not stream to the client at all (only the trunk); an earlier camera-only attempt showed the trunk on bare sand.

## Draft visual evidence lines (judge=qa-self; scores 1-5; below 4 needs debt)

```
HDL-02-AC1: visual ref=docs/qa/img/b68-1/a06-real-huddle-card-3members.jpg judge=qa-self layout=4 legibility=4 spacing=4
HDL-02-AC1: visual ref=docs/qa/img/b68-1/d1365-huddle-card-base.jpg judge=qa-self layout=4 legibility=4 spacing=4
ALB-01-AC5: visual ref=docs/qa/img/b68-1/d1365-bestiary-unfound-L4.jpg judge=qa-self layout=4 legibility=4 hierarchy=4
ALB-01-AC7: visual ref=docs/qa/img/b68-1/iph13-bestiary-unfound-L4.jpg judge=qa-self silhouette=4 legibility=4 minimal-text=3 debt=comet_and_great_ice_chance_missing_confirm
ALB-01-AC8: visual ref=docs/qa/img/b68-1/tablet-bestiary-L1-side-by-side.jpg judge=qa-self layout=4 legibility=4 completeness=3 debt=scroll_smoothness_and_turning_preview_not_captured
FOL-05-AC5: visual ref=docs/qa/img/b68-1/iph13-swap-mode.jpg judge=qa-self swap-cue=4 legibility=4 spacing=3 debt=8px_gaps_below_12_spec
FOL-06-AC5: visual ref=docs/qa/img/b68-1/d1365-builds-active-on-top.jpg judge=qa-self layout=4 legibility=4 polish=3 debt=translucent_sheet_ghost_buttons_and_purple_sliver
HUD-01-AC4: visual ref=docs/qa/img/b68-1/d1365-hud-stack-banner-toast-tip.jpg judge=qa-self stack-order=4 legibility=4 spacing=4
TTL-01-AC4: visual ref=docs/qa/img/b68-1/d1365-titles-takeoff.jpg judge=qa-self layout=4 legibility=4 minimal-text=4
QLT-02-AC1: visual ref=docs/qa/img/b68-1/d1080-pets-detail-Splus.jpg judge=qa-self plate=4 legibility=4 negative-views=3 debt=reveal_card_and_667x375_not_captured
CNT-02-AC1: visual ref=docs/qa/img/b68-1/cnt02-follower-day.jpg judge=qa-self palette=4 sparkle=3 badge-rule=3 debt=ice_view_missing_sparkle_faint_name_tag_clipped
ZON-10-AC3: visual ref=docs/qa/img/b68-1/zon10-count-2of4-ice-backing.jpg judge=qa-self count=4 contrast=3 toast=4 debt=low_contrast_text_on_cream_plate
OPS-02-AC2: visual ref=docs/qa/img/b68-1/d1080-hud-stack-banner-toast-tip.jpg judge=qa-self chip=4 tip=4 stack=4
TAL-01-AC5: visual ref=docs/qa/img/b68-1/iph13-detail-talent-max.jpg judge=qa-self bright-grey=4 legibility=4 completeness=3 debt=bestiary_L4_abilities_line_not_captured
SKL-01-AC7: visual ref=docs/qa/img/b68-1/keen-90studs-dark-ground.jpg judge=qa-self arrow=4 readability=4 outline=2 debt=outline_not_visible_150_dark_and_thaw_focus_not_captured
```

(The SKL-01 outline score of 2 would be rejected by the floor of 3; it is stated honestly because no outline was visible.)

## Not tested, and why

- 667x375 (QLT-02, HUD-01): not captured; time ran out, 844x390 and 800x360 stood in.
- Gamepad (FOL-05, HUD-01): no gamepad path through the MCP.
- Tablet: huddle card, titles image, release, QLT-02 negatives; tablet and desktop numerics only where noted.
- HDL-02 action press, FOL-06 rejoin persistence and build save/apply, FOL-05 traded-pet refusal and 1-slot swap, FTUE prompt in the HUD stack: not driven.
- QLT-02 reveal card and wild-block attribute, CNT-02 ice view: a real thaw/catch cannot be driven through the MCP and no QA path forces a Golden star-3 block; the trade preview is a substitute, not the trade window.
- ZON-10 count of exactly 3, Coins-short toast, other-player isolation.
- SKL-01 Thaw-focus hide, Hearth on snow/phone, 150 studs on dark ground, a real server-sent Keen target.
- Performance Simulator and chase performance: see above.
- QA state left: album and bestiary level of the test profile were replaced (QA-marked, dropped at session end); zones restored with `unlockAll`; liveops cleared; Heartwood re-closed; device simulation stopped; Play stopped.
