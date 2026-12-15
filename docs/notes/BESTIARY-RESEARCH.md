# Bestiary research reveals the unfound (spec rev 81, ALB-01)

Owner decision: `design/owner-input/2026-12-04-bestiary-research.md`. Rule: GAME_SPEC §4 Bestiary
(rev 81). Choices: `design/DECISIONS.md` "spec revision 81". Built offline on branch
`worktree-agent-a9897afb07d5b8727`; feature status unchanged (the coordinator runs `game-plan`).

## What changed

| Level | Found species | Unfound species |
|---|---|---|
| L0 | everything at once: number, name, rarity, preview, owned, dex, look detail, zones, when it appears, chance per zone, abilities | number only, "???", dark "?" tile |
| L1 | (same) | + dark silhouette (row tile and turning preview, light zone-tinted panel) + zone |
| L2 | (same) | + when it appears ("Any time", "Night only", "Aurora Night only") |
| L3 | (same) | + chance per zone |
| L4 | + each variant's chance under its swatch | + abilities line + four "?" swatches with each variant's chance |

- `Logic/AlbumLogic`: `REVEAL` / `reveals(level, found)` (the table above), `entry` (one view entry),
  `chanceTable(zone)` (the zone's full table, every species, 100.00 %), `variantChances()` (87.10 /
  10.00 / 2.50 / 0.40 %), `variantsOf(album, id)` (a look id only once caught), `whenText(cond)`.
- Payload: an unfound entry carries `sil = true` and only the revealed keys; never id, name, rarity,
  dex, look detail, owned, looks or best. The client draws the silhouette from `Pets.NUMBERED[n]`.
- `Logic/BestiaryLayout`: `silhouetteLook(id)` (normal shape, PetBuilder tint path, no variant
  parameter), `SILHOUETTE` (colour `Theme.world.silhouette`, ViewportFrame `LightColor` black,
  `Ambient` white: every face renders the flat colour), `silhouetteBackdrop(zone)` (frost tinted 25 %
  toward the zone ground, >= 4.5:1), `contrast`, `swatches(width, n, labelled)` (72 px cells with the
  chance in 18 px text under the ring, cells 12 px apart).
- `Controllers/BestiaryController`: silhouette row icons (same 11-viewport budget, side view),
  silhouette preview (turns, drags, no sparkle), unfound lines, swatch chance labels; `debugState()`
  adds `silhouetteRows`, `previewSilhouette`, `variantChances`.
- `Config/UiText`: "Any time", "Night only", "Day only", "%s only"; Upgrades notes "Unfound pets: shape
  and zone", "Unfound pets: when they appear", "Unfound pets: chance per zone", "Abilities and variant
  chances". Prices, sink, `BuyUpgrade("bestiary", level)` and `GetBestiary()` unchanged; no new remote.

## Evidence (offline, ready to paste)

- ALB-01-AC4 (unit): `lune run tools/sim/run_specs.luau Album.spec BestiaryResearch.spec`: L0 unfound
  entry keys are exactly `n`; at L0-L4 no unfound entry carries id, name, rarity, dex, desc, owned,
  looks or best, and no payload string is an unfound species' id, name, dex or feature, nor an
  uncaught look id.
- ALB-01-AC5 (unit): BestiaryResearch.spec "reveal table" and "the view follows the table" (Pine Bat
  night, Aurora Reindeer Aurora Night, each found and unfound at L0-L4: keys exactly as the table,
  "Night only" / "Aurora Night only", chance = the zone's full table, variants 4 items adding to
  10000, ids only for caught looks); Album.spec AC5 (a found species shows every line at L0-L4,
  within 0.01 % of its folded AC1 row; variants only at L4, "normal,?,golden,?"); "every species
  has a chance in its zone" (8 zones x 100.00 %, all 120 species present); "variant chances"
  ("87.10% 10.00% 2.50% 0.40%"); "the silhouette never leaks colour or variant" (all 120 species
  built in the DOM: every descendant a BasePart in the silhouette colour, SmoothPlastic, opaque, no
  reflectance, variant attribute normal; golden look fails the same check; contrast >= 4.5 on every
  zone backdrop, the old dark tile < 4.5).
- ALB-01-AC6 (unit): Album.spec AC6 and Upgrades.spec row texts; BestiaryResearch.spec "player text"
  (each note <= 32 characters, <= 5 words, plain).
- ALB-01-AC7 (unit part): BestiaryResearch.spec "entry layout on the 13 HUD frames" (preview >= 120 px,
  lines area inside the entry, 4 labelled swatches 48 px, >= 12 px apart, chances inside the row,
  under the ring and >= 12 px apart; the check bites on squeezed cells and a chance under the ring);
  Cnt02.spec unlabelled swatches unchanged.
- ZON-04-AC3 (Bestiary part, unit): BestiaryResearch.spec `whenText` "Night only", "Aurora Night only".
- `node tools/rbx-check.mjs`: PASS. `node tools/sim/economy_sim.mjs --check`: PASSED.
  `node tools/game-plan.mjs validate`: ok. `guard`: see Issues.

## Studio checklist (coordinator; one agent in Studio)

Server: `local QA = game.ServerStorage.QA; local uid = game.Players:GetPlayers()[1].UserId`.
Client state: `require(game.Players.LocalPlayer.PlayerScripts.Client.Controllers.BestiaryController).debugState()`.

1. Play (one player). `QA:Invoke("runTests")`. Expected: BestiaryResearch.spec 8 passed (the
   silhouette test builds 120 models in the engine), Album.spec, Upgrades.spec, Cnt02.spec pass.
2. `QA:Invoke("bestiary", uid, 0)`, `QA:Invoke("discover", uid, "birch", 3)`. Open the Bestiary
   (desktop 1080p). Expected: unfound rows "???" on a dark "?" tile; an unfound entry shows "#n ???",
   the dark "?" panel and "Not found yet..."; a found entry shows dex, look detail, "Lives in Birch
   Backwater", "Any time", "x.xx% of new blocks in Birch Backwater", "Abilities: none known", swatches
   without chances. Screenshot: list + found entry.
3. `QA:Invoke("bestiary", uid, 1)`. Expected: unfound rows show a flat dark silhouette on a light tile
   tinted by its zone (no eyes, pattern, shading or colour); `debugState().silhouetteRows` = 117,
   `liveViewports` <= 11 while scrolling the whole list. Select an unfound Pine row: the preview turns
   a flat dark shape on a light panel, can be dragged; lines: "Lives in Pine Gorge" only; no rarity
   chip, owned, dex or swatches; `previewSilhouette = true`. Screenshot: silhouette entry + list.
4. `QA:Invoke("bestiary", uid, 2)`, select Pine Bat (#number of `pine_bat`): + "Night only";
   Aurora Reindeer: "Aurora Night only"; an unconditioned one: "Any time".
5. `QA:Invoke("bestiary", uid, 3)`: + "x.xx% of new blocks in <zone>".
6. `QA:Invoke("bestiary", uid, 4)`: unfound entry + "Abilities: none known" and four "?" swatches
   with "87.10% 10.00% 2.50% 0.40%" under them (`debugState().variantChances`); "?" takes no input.
   A found entry with a caught Frost: Normal and Frost in colour, "?" for the others, chances under all
   four; tapping Frost still switches the preview. Screenshot: L4 unfound and found entries.
7. Devices (Device Simulator; screenshots of the list, the L1 silhouette entry page and the L4 entry
   page with its chances): iPhone 17 Pro, Galaxy A06, Fire HD 10, iPad 10th gen, 1080p desktop.
   Expected: text >= 18 px, swatches 48 px with >= 12 px between them and their chances readable under
   them (wrapping to more rows where narrow), the entry lines scroll inside the entry (fades show),
   Back 12 px under Close on phone pages, nothing in the reserved zones, no buttons besides Close/Back.
8. Upgrades: `QA:Invoke("bestiary", uid, 0)`, `QA:Invoke("setCoins", uid, 500)`. Row "Bestiary
   Research", "Heat +0% -> +5%" (rev 90; was "Research level 0 -> 1"), "Unfound pets: shape and zone", 400 Coins. Buy: one level,
   Bestiary rows turn into silhouettes on the next open; a double tap buys one level only.
9. Visual judge (silhouette): from step 3 and 7 screenshots, every silhouette reads as a solid dark
   shape; no colour or variant hint; the light tile/panel contrasts in Pine (dark ground) and Polar.

## Issues and hooks for other owners

- `game-plan guard` against HEAD reports ALB-01 / ZON-04 "changed without a spec_revision bump": the
  counter is already 82 (rule: never lower it, 81 is this branch's reserved number). Against the plan
  before rev 82, `node tools/game-plan.mjs guard --base f56a069^` prints "ok: spec revision 80 -> 82".
- Stale comments outside my files (one line each, for their owners): `Config/Pets.luau` line 8 ("shown
  in the album (Bestiary research level 1)") and above `Pets.CONDITIONS` ("Shown in the Bestiary at
  research level 3"); `docs/notes/ZON-04.md` "Bestiary" section (strings now "Night only" / "Aurora
  Night only").
- Not built (other features): the rest line on Legendary-or-rarer chance lines (RAR-01) and the rev 55
  talent/skill names on the abilities line (TAL-01, R38). Both attach to the same lines for found and
  unfound species (`AlbumLogic.entry`).
