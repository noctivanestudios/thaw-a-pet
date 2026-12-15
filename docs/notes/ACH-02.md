# ACH-02 / STY-01 notes: Achievements panel, toast and Style wardrobe (part B)

Spec rev 111 (R28, R23, §3 Achievements, secrets and style, §4 Achievements "Remotes", §8 Achievements
panel, Achievement toast, Style wardrobe) and rev 117 (`pine.od` after the Forge, header segments, pips
under the how-to, Pets | Style | Huddles). Built offline on branch `worktree-agent-a173817230a8943f7`;
Studio was not used. Feature status is unchanged (the coordinator runs `game-plan`). Choices:
`design/DECISIONS.md` "spec revision 117 and ACH-02 / STY-01 build". Contract from part A:
`docs/notes/ACH-01.md`.

## Modules

| Module | Side | What |
|---|---|---|
| `Logic/AchievementsLayout` | shared, pure | segments, zone chips, rows (stacked on narrow bodies), secret grid, row and toast texts, start zone |
| `Logic/StyleLayout` | shared, pure | Style segments (Titles, Beams, Decor), 72 px tile cards |
| `Controllers/AchievementsController` | client | the panel (3 segment tabs), the merged toast; replaces `NotesController` |
| `Controllers/StyleController` | client | the Collection card's Style tab; Titles part replaces TitleController's tab |
| `Systems/Style` | server | `StyleEquip` (Guard 2/s, burst 4, argument specs), `BeamLook` attribute, `onDecor` hook, QA |
| `Logic/StyleLogic` | shared, pure | + `equip` (every refusal reasoned, nothing changed), `wardrobe`, `MAX_KIND` 8, `MAX_ID` 32 |
| `Logic/BeamLogic` | shared, pure | + `withLook` (core and edge colours only) |
| `Logic/AchievementLogic` | shared, pure | + `after` gating (`afterOpen`, `RowView.locked`); `legacyNotes` removed |

Removed: `Config/Notes`, `Logic/NoteLogic`, `Logic/NotesLayout`, `Controllers/NotesController`,
`UiText.notes`, `state.notes` / `state.noteCounts`. Rail key `Notes` -> `Achievements` (caption
Trophies, trophy icon, no badge). `UiText.panel.Titles` -> `Style`.

## Not done here (open)

- Pen decor models and their placement (`world/PenDecor`, STY-01-AC1): this branch may not edit
  `world/`. `Systems/Style.onDecor(callback)` hears every change of the shown items (equip, a grant that
  showed one, a load) for that builder. The Decor tiles draw a mound icon until the models exist.
- Pulse and sparkle beam styles (STY-01-AC3): looks recolour the beam; the style animation is not built.
- Zone emblems: chips show the zone's number (DECISIONS rev 117).
- The Secrets segment appears only once SEC-01 flips `MECHANICS.secrets` and a secret is `built`.

## Evidence (offline)

Merge gate (`build/ach02/merge-gate.sh ach02`, worktree state before the commits, base 959a88a):

| Check | Result |
|---|---|
| `node tools/rbx-check.mjs` | lint/types 0 errors, 0 warnings; StyLua, Rojo build ok: PASS |
| `node tools/game-plan.mjs validate` / `guard` | ok: 98 features, 0 warnings; spec revision 114 -> 117 |
| `trace_sim --check` | PASS: every gate |
| `catch_sim --runs 30 --check` | FAILED on the 10 known CAT-03-AC9 loop cells only (zones 7-8, zone 4 edge), the same lines as Integration 4's `catch-int4-final.txt` (fixed by another agent) |
| `economy_sim --check` | check PASSED (no Coins change: `pine.od` pays a beam look) |
| `economy_model.test.mjs` | pass 32, fail 0 |
| DOM specs (`--dom`, every spec) | passed 816, failed 38, skipped 128 |

DOM baseline: the same specs on a `git archive` copy of 959a88a (`build/ach02/base-tree`) gave passed
806, failed 38, skipped 127; the 38 failing cases are the same list (`diff` identical), i.e. the
reference list `dom-baseline-625f26a.txt` plus the two known PetBuilder.spec edge-contact cases. New:
10 passing cases (AchievementsUi.spec 6, Style.spec 4) and 1 skipped engine case (Style.spec
STY-01-AC2, needs Play).

Offline acceptance evidence:

- ACH-02-AC1: `tests/AchievementsUi.spec` "rail" and "layout" (13 HUD frames; none / some / all done,
  1 and 8 zones; tabs 48 px, 12 px apart, clear of Close, text >= 18 px; chips 48 px; rows >= 64 px,
  12 px apart; secret tiles 72 px; every text fits its block; two full rows under the chips on
  667 x 375) and `tests/Ui.spec` "ACH-02-AC1 Achievements button" (the rail gap, no overlap, clear of
  the touch controls, icon inside the button).
- ACH-02-AC2: `tests/AchievementsUi.spec` "the view" (zones 4-8 send `count, open, zone` only; the open
  secret row sends `hidden` only; 12 unfound secrets send `found` only; done ones name and reward;
  unbuilt mechanics absent) and "rev 117 pine.od" (a `locked` place in Pine until the Forge; no count
  before; lists and completes after).
- STY-01-AC2 (rules part): `tests/Style.spec` "rules" (owned look worn, "" and on = false; unowned,
  unknown, bad kind, 33-character id, a number, a wrong `on`: reason and no change; slot-mate rule; the
  remote's argument specs refuse oversize, wrong types and extra arguments) and "a look only
  recolours" (`BeamLogic.withLook`: width, tier unchanged). The engine case is in the checklist.
- STY-01-AC4 (unit part): `tests/Style.spec` "wardrobe" (owned only, heater first, worn and shown
  flags) and "layout" (Pets | Style (| Huddles) tabs, segments, 72 px tiles 12 px apart, names in two
  lines, text >= 18 px) plus `tests/Huddles.spec` and `tests/Titles.spec` with the Style tab.

## Studio checklist (not run; one owner session per batch)

Play solo, QA allowlist. Screenshots go to a visual-review subagent (opus, high): 12 px gaps, text at
least 18 px on phones, nothing clipped or overlapping, gaps between buttons.

1. Console clean on join: no errors from AchievementsController, StyleController, Systems/Style.
2. Rail: the fifth button reads "Trophies" with a trophy icon, no badge, the same gap as its neighbours.
3. Fresh profile (`achReset(uid)`): press Trophies. Zones opens on Birch; Birch rows show tile, name,
   how-to and progress; chips 2-8 are dimmed with a lock; choosing chip 4 shows seven "??????" rows with
   frosted tiles and nothing else. Nothing opens by itself on entering a zone.
4. `pine.od` (rev 117) is absent while `MECHANICS.modes` is false (OVH-02's `mode` reader). Once it is
   true: with zones 1-4 unlocked Pine shows six rows and one "??????" row; after `unlockAll(uid)`
   "Full Power" lists with its how-to and the Moonbeam tile.
5. Toasts: catch 5 pets in Birch -> one toast "Five Friends: +26 Coins" (rev 122 price; was +30); `achGrant(uid, id)` three ids in
   one frame -> one "3 achievements" toast; a title tier (`achGrant(uid, "gen.freed", 1)`) -> one toast
   "Pet Rescuer: title First Thaw" and no second "Title unlocked".
6. Segments: General shows pips under each tiered row's how-to and a tick on finished rows; secret rows
   read "??????". The rail button reopens the segment last used.
7. Secret "?" tiles (after SEC-01, `MECHANICS.secrets` true): Secrets tab appears; unfound secrets are
   frosted "?" tiles with no name or count; `secret(uid, "sec.owlHollow")` turns one into its reward
   tile with "Owl's Hollow" under it (the Hollow Log was removed, owner 2026-12-09).
8. Screenshots of Zones, General and Secrets on: Device Simulator 667 x 375 (two full rows visible under
   the chips), iPhone 17 Pro, Galaxy A06, iPad; desktop 1365 x 710.
9. Gamepad (desktop, controller): select the rail button, then the header tabs, the zone chips and the
   rows in order; B closes. Screenshot with the selection ring on a chip and on a row.
10. Style tab: Collection shows "Pets | Style" (with a huddle: "Pets | Style | Huddles"). Titles part
    lists earned titles only with Wear / Take off. `styleGrant(uid, "beam", "lagoon")` and
    `styleGrant(uid, "decor", "shellPile")`: Beams lists Heater + Lagoon (Lagoon ringed: worn on grant);
    Decor lists Shell Pile marked "In your pen".
11. Equip flow: tap Heater -> `BeamLook` attribute clears, the beam is the heater's colour; tap Lagoon ->
    `BeamLook = "lagoon"`, the own beam and a second client's view of it are teal; a costly sweep still
    tints red-orange; Heat, thaw speed and the line width are unchanged (compare `heat`, trace dwell).
12. `styleEquip(uid, "beam", "starlight")` (unowned), `("hat", "lagoon")`, `("beam", <33 a's>)`,
    `("beam", 5)` and ten quick `("beam", "lagoon")`: `style(uid).rejections` lists unowned, kind, args,
    args and rate; nothing changed. Or `QA:Invoke("runTests", uid, "Style")` (engine case).
13. Screenshots of the Style tab (Titles, Beams, Decor) on 667 x 375 and desktop; check 72 px tiles,
    12 px gaps, the worn ring and the shown mark.
