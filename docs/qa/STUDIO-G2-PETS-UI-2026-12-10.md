# Studio QA G2: Pets panel, Bestiary, pet-meta UI (2026-12-10)

Scope: batch G2 on branch integration-10, solo Play in Studio, test profile only (dev store `ThawPet_dev_v1`, QA-marked changes dropped at session end). No source edits, no save, no publish.

Method: primary Studio MCP for the native viewport, QA MCP (robloxstudio-qa) only afterwards for the 1365x710 and 1080p device captures. State was set with `ServerStorage.QA` commands and the client `PetsQA` hook at player pace. Images are in `docs/qa/img/g2/`.

Limits of this report (read first):
- Work crossed a context reset. Items marked `PASS*` were checked before the reset (numeric checks plus screenshots); their raw numbers live in the session transcript and were not re-run after the reset.
- The task forbade subagents, so the visual review is a single self-review by the QA agent (judge=qa-self), not an independent reviewer. Only views I re-inspected after the reset are scored.
- Clock minutes were not tracked; the run spanned two contexts.

## Acceptance criteria

| AC | Result | Evidence |
|---|---|---|
| ALB-01-AC5/7/8 (Bestiary count, bar, bonus, research levels) | PASS* | Header "18 / 151 found", bar, "+5% income" (30, 31, 14). Unfound L1 and L4 rows and found L4 row rendered (15, 16, 17). |
| FOL-05-AC5 (quick-follow strip, swap) | PASS* | Strip with 4 slots, swap mode (04); at 1365x710 four "+" slots render without overlap (29). |
| FOL-06-AC5 (builds Follow/Base x3, Active on top) | PASS* | Builds empty and saved (05, 06); Active row on top (12). |
| QLT-02-AC1 (Spark grade plate) | PASS* | Detail chip "Spark C+" / "Spark S+" always shown (32, 09); plate only in release mode (10). |
| TAL-01-AC5 ("On show" line) | PASS* | Detail shows "On show 2.1/s with bonuses (x2.1)" (32). |
| SKL-01-AC7 (Keen nose marker) | PASS* | Marker works only in zones, targets highest tier then nearest; retargets at distance (20a, 20, 21). |
| HDL-01/02 AC3/AC4, card titles | PASS | Card "Synergy unlocked!" with Tide Pool, base text "On while all of them are on your base." (26). Tab named "Synergies", rows "0/2 following", "0/2 on base" (11). Title logic: `HuddlesLayout.cardTitle` returns "Synergy active!" only when active (read, not forced in Studio). |
| TTL-01-AC2 (First Thaw once) | PARTIAL | Fresh profile: titles `[]` -> after a real catch `["firstThaw"]`, console shows `[titles] ... earned firstThaw` once and one `TitleUnlocked` event. `reload` did not re-announce (`announced` unchanged, no new title text in the toast logger). The client "Title unlocked" toast text was NOT captured by my logger; screenshot 23 shows the catch toast and the "2 trophies" chip only. `grantPet` does not grant First Thaw (tooling note). |
| TTL-01-AC4 (titles panel) | PASS* | Titles part lists earned titles with How text (13). |
| CNT-02-AC1/6 (variants visual only) | PASS* | Follower and exhibit variant views (18); income equal across variants. |
| CNT-02-AC7 (pen scale) | NOT TESTED | Needs a pen with several sizes; not reached. |
| ZON-10-AC3 (species gate count) | PASS | Gate sign reads "2 / 4 species" (Birch to Amber) with 2 discovered (24); Coral to Pine gate read "3 / 7", "5 / 7", "7 / 7" after `discover coral` 3, 5, 12 (25). Hold on the prompt with 2/4 shows red toast "Find 2 more Birch Backwater species first." |
| EXH-02-AC3 (active play x1.25) | PASS* | Collector ratio re-measured 1.247 (an early 1.563 was a measurement artifact). |
| HUD-01-AC4 (boost chips and toasts stack) | PASS | Chips "Income Rush" and "Coins x2" side by side, tip pill and event toast stack below, no HUD overlap (27). Hover tooltip "Exhibit income x2" lingers over the sign (cosmetic, see D2). |
| OPS-02-AC2 (live-ops boost) | PASS* | `liveops boost coins 2 120` raised chip "Coins x2 1:58" and toast "Event started: Coins x2 for everyone" (27); `clear` removed it. |

Device views: 1365x710 (QA MCP, preset Average Windows with resolution override) and 1920x1080 (preset HD 1080) captured for Pets panel and Bestiary: no overlap, no clipped text, gaps between buttons present (28 to 32). Synergies tab was not captured at those two sizes (tab switching needs a real click and QA MCP mouse input did not reach the UI). Phone testing is deferred by owner decision.

## Visual evidence (single pass, self-review)

visual ref=docs/qa/img/g2/29-d1365-pets.jpg judge=qa-self layout=4 readability=4 spacing=4
visual ref=docs/qa/img/g2/30-d1365-bestiary.jpg judge=qa-self layout=4 readability=4 spacing=4
visual ref=docs/qa/img/g2/31-d1080-bestiary.jpg judge=qa-self layout=5 readability=4 spacing=5
visual ref=docs/qa/img/g2/32-d1080-pets.jpg judge=qa-self layout=5 readability=4 spacing=4
visual ref=docs/qa/img/g2/26-synergy-unlocked-base.jpg judge=qa-self layout=5 readability=5 spacing=5
visual ref=docs/qa/img/g2/11-synergies-tab.jpg judge=qa-self layout=5 readability=5 spacing=4
visual ref=docs/qa/img/g2/09-detail-Splus.jpg judge=qa-self layout=5 readability=4 spacing=4
visual ref=docs/qa/img/g2/27-hud-stack.jpg judge=qa-self layout=3 readability=4 spacing=3 debt=none

Per-view notes (defect, location, severity):
- 29: Pets grid is cut by the panel bottom (scrolls, intended); rail reflows to two columns with Trophies alone in a third row. Low, cosmetic.
- 30: first list row partly cut at the top of the viewport on open. Low.
- 31/32: none blocking; detail labels sit flush to the grid scrollbar (Spark, Income rows). Low.
- 26, 11, 09: none.
- 27: world gate sign "2 / 4 species" sits behind the tip pill and the lingering hover tooltip, so the HUD reads over world text. Low; debt (score under 4).

Images 01 to 08, 10, 12 to 25 are attached as evidence only and are not scored here (viewed once before the context reset).

## Defects

| ID | Severity | Location | Repro | Expected / actual |
|---|---|---|---|---|
| D1 | Low | Rail at 1365x710 | Set device to 1365x710, look at left rail | Actual: rail wraps to two columns with Trophies orphaned (28). No overlap, but the owner asked for centred, tidy UI. |
| D2 | Low | HUD hover tooltip vs gate sign | Stand at the Birch barrier, hover a boost chip | Tooltip "Exhibit income x2" stays on screen over the sign after the pointer leaves the chip area in a simulated session (27). Needs a real-mouse check. |
| D3 | Info | `HudController.open` | `HudController.open("Bestiary")` | Creates an empty stub panel; the rail key is "Album". Not reachable from the UI, API misuse only. |
| D4 | Info | QA tooling | `QA grantPet` | Does not award the First Thaw title; only a real catch does. |
| D5 | Open question | TTL-01-AC2 | Real catch on a fresh profile | Client title toast not observed by the logger; confirm by eye with a real run. |

## Untested

CNT-02-AC7 pen scale; Synergies tab at 1365x710 and 1080p; phones and tablets (deferred); gamepad; fresh-profile FTUE stacking beyond the chip/toast stack in 27; multi-client behaviour.

Cleanup: device simulator reset, camera back to Custom, live-ops boost cleared. Play is stopped by the QA agent at the end of the run.
