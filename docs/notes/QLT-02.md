# QLT-02 notes: Spark at a glance (code and unit tests; Studio checks pending)

Spec rev 39 (R26, R7, R23, §8 Spark, §11, §13). No spec revision: the owner's text rules (no middle
dot, short lines) override the spec's middle-dot wording ("income x1.07"); see DECISIONS 2026-12-04
"QLT-02". Feature status in `design/features.json` is unchanged (the lead runs `game-plan`).

## What exists now

- `Config/SparkDisplay` (the one place for display choices): `SHOW_ON_BLOCK` (recommended default
  `true`, not confirmed by the owner; `false` stops the server from setting the block attribute
  `Spark`), tier per grade, neutral plate colours, glint grades and budget, the release warning
  grades, the S+ rare-find grade, the Keep best choices.
- `Logic/SparkView` (pure): texts ("B, +7% income", "Spark B, +7% income", "Spark B", "Best Spark: B",
  "Name  B"), tier and style, plate and mark sizes, the glint pick, `rareFind`, `warns`.
- `UI/SparkBadge`: the plate every screen view uses (measured width, diamond mark from a frame, S+
  gradient sweep on one Heartbeat loop, still with Low effects) and `world` / `fadeWorld` for
  billboards sized in studs.
- Views: block chip (plate 12 px right of the rarity word, chip 240 px wide), reveal card (Spark line
  on its plate, Best yet! top left, the one-line intro on the first graded catch), Pets cards (plate
  top right via `CollectionLayout.cardCorners`; badges flow from the top left, a second row starts
  12 px under the plate; the release tick moved to the art's bottom right), Pets detail ("Spark S+"
  chip measured with its mark through `PetInfo.reference().chipExtra`; "Spark" stat line), Bestiary
  (row plate in the caught tick's place; "Best Spark: B" line at every research level;
  `AlbumLogic.view` entry `best`), pen tags (plate right of the name; fades with the tag; the focus
  card shows the plate right of the rate), follower tag (new: one row "Name [B]" within 30 studs).
  `SparkBadge.fit` centres and clips a plate a layout widens or narrows (the detail chip); the S+
  sweep loop stops with Low effects.
- `GlintController`: S / S+ pen pets and followers register; every 0.25 s the 20 nearest within 120
  studs of the camera glint (a slow white star flash on the head), none with Low effects.
- Release: `PetLogic.keepBest` (per species and variant over every owned pet, ranked by income; picks
  only among the shown cards, never protected, never above the chosen rarity, never S / S+ unless
  ticked; lowest income first, capped at 100), the Keep best step in release mode
  (`CollectionLayout.keep`: one column, or two on landscape phones), `PetLogic.warnCounts` for the
  confirm line ("Includes 2 Spark S or S+!"). The server re-checks every uid in `Pets.release`.
- Server: `Rewards.grant` returns `best` / `intro`; `BlockCracked` carries `Rewards.reveal(outcome)` as
  its 5th argument; the rare-find `WorldFx` fires once per granted Mythic+ pet (rev 45 amendment: an
  S+ grade alone no longer triggers it; the payload carries no grade; QLT-02-AC2 text fixed in spec rev
  103): `Ice` only when the crack grants, `Catch` at a chase catch.
- The Keep best step scrolls (`CollectionLayout.keep().canvas`) on a body too short for one column
  and too narrow for two.
- Titles: `Config/Titles` + `Logic/TitleLogic` (Bright Eye, Spark Scholar, Pristine Finder; rules on
  never-decreasing counters). TTL-01 owns awarding, the profile set and the UI.

## Evidence (offline, Lune)

- `tests/Qlt02.spec`: 10 unit tests pass (texts for all grades, size/Spark separation, contrast and
  neutral colours, card corners for 4 card widths x 10 grades x 5 badge sets, Keep best step on all 13
  frames, Keep best fixtures, warn counts, titles, glints, rare find, glyph rule). 2 engine tests skip
  offline (AC2 reveal flags / SparkBest / PetCaught; AC3 PetRelease re-check).
- `tests/PetsPanel.spec`: all 13 frames pass with the "Spark S+" chip, the "S+, +25% income" line and
  four release actions.
- `node tools/rbx-check.mjs`: PASS (StyLua, selene, luau-lsp, Rojo build).

## Needs Studio

1. AC1 captures on the phone (667x375) and desktop frames: block chip, reveal card (with and without
   the intro), Pets card and detail, Bestiary row and entry, pen tag, follower tag; grades F, C, B, A,
   S, S+ (`QA.run("grantPet", ..., grade)`; blocks via QA spawn). Check 18 px text, 12 px gaps, no
   overlap with the rarity chip or HUD, the S+ sweep, the Keep best step on a phone.
2. Engine tests: `Qlt02.spec` AC2 and AC3 (`TestRunner.run` in Play).
3. AC5: 10 players with S / S+ pets on pens and as followers on a low-end phone profile; count
   `GlintController.count()` (<= 20, 0 with Low effects) and the §13 frame budget.

## Open

- The client rare-find banner is JUI-01 (Mythic+ only since the rev 45 amendment; rev 103 fixed AC2).
- The trade window must show the grade on every card (no trade UI yet; use `SparkBadge`).
- `SHOW_ON_BLOCK` and the title rarities await the owner.
