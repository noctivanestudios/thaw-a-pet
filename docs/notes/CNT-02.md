# CNT-02 Variants: size, Frost / Golden / Crystal, stars (spec rev 48)

Branch `worktree-agent-aa7c5c9cb11dfe2a3` (from main 489615c). Built and verified offline only; the
Studio steps below are still to run. Decisions in `design/DECISIONS.md` (revision 48).

**Spec rev 87 (owner 2026-12-05: "why do you show the pet's evolution number next to its name? I didn't
ask for that."):** no star badge or star count in the world. The follower billboard and the exhibit
plaque badge below are deleted (with `TAG_STARS`, the world badge sizes and the 16-badge budget), the
pen's focus card drops its "N stars" item, and `PetLook.describe` gives `badge = 0` in every world
view. The star badge stays on the Pets cards and detail and in the trade preview. Decisions:
`design/DECISIONS.md` "spec revision 87"; tests: `Cnt02.spec` "rev 87". The bullets and Studio steps
below are marked where rev 87 changed them.

## What was built

- `Config/Variants`: one table for the four looks (palette, sparkle colour and rate, ice tint, Bestiary
  swatch colour), the star badge's look and the world effects caps. PetBuilder reads it.
- `Logic/PetLook` (pure): `describe(record, view)` gives one look per pet for ice, runner, follower,
  exhibit, card, detail, trade, bestiary and reveal (scale, palette, sparkle, star badge); `fxPick`
  (world effects budget), `swatches` / `defaultLook` (Bestiary), star badge sizes.
- `Shared/PetDisplay`: draws a look: `model`, `sparkle` (tagged world emitter), `uiSparkle` (twinkles in
  ViewportFrames, which render no particles), `starBadge` / `setStars` (UI), `viewport`,
  `tradePreview(record, aspect)` (the seam for TRD-01's trade window), `drawStar`. (Until rev 87 also a
  follower billboard badge and an exhibit plaque badge.)
- `Controllers/PetFxController`: turns on at most 24 sparkles (150 studs), nearest first, every 0.25 s;
  Low effects turns the sparkles and UI twinkles off. (Until rev 87 also 16 world star badges.)
- Views on the shared entry point: `IceController` (both LOD tiers), `CatchController` (runner, freeze),
  `FollowerController` (model; no star billboard since rev 87), `ExhibitController` (model; no star
  plaque since rev 87),
  `CollectionController` (cards, detail preview, Stars chip), `BestiaryController` (preview and swatches).
- Ice scale (owner): the pet in its block is its world size; a block grows per axis where its zone shape
  cannot hold it (`IceLogic.blockFor`, all server paths). Fit numbers in DECISIONS rev 48; probe
  `lune run tools/sim/ice_fit_probe.luau`.
- Bestiary (owner): caught look swatches are 44 px buttons that switch the preview; uncaught stay "?";
  rects from `Logic/BestiaryLayout`.
- Offline runner: `tools/sim/run_specs.luau` now exposes Lune's Roblox DOM (Instance, Enum, UDim2, ...)
  so Instance-building specs run offline.

## Not built / open

- The §3 "aura from ★3": not built.
- `RevealController` (JUI-01's file) still builds its model itself; switch it to
  `PetDisplay.model(PetLook.describe(record, "reveal"))` when JUI-01 lands.
- The trade window itself (TRD-01): only `PetDisplay.tradePreview` exists.
- `FocusFrame.spec` reads shape sizes, not grown ones; grown Core blocks vs the 24-stud class gap is
  checked offline only.
- No stamp badge (the stamp is removed, rev 51); size stays visual only.

## Verification (offline)

- `node tools/rbx-check.mjs`: PASS (format, lint/types 0 errors, Rojo build).
- `lune run tools/sim/run_specs.luau Cnt02.spec`: 7 passed, 0 failed, 1 skipped (the trade preview
  viewport needs `Model:GetBoundingBox`, engine only). Planted defects: 11 of 11 caught (block not
  grown, hold box = whole block, ice drawn smaller, ice tint ignoring the variant, 40 px swatch, no wrap,
  no sparkle cap, Low effects ignored, uncaught look shown, pet not side-on, no pixel floor on the badge).
- Touched areas (Cnt02, PetBuilder, Pets01, Pets02, PetsPanel, Album, IceLod, Qlt02, Ui, Reveal, Catch,
  Ice01, IceSpread, FocusFrame): 105 passed, 2 failed to load (Pets01, Pets02: HttpService not emulated
  offline, as before), 11 skipped.
- Every spec: 184 passed, 22 failed to load (services not emulated offline, the same 22 as before),
  17 skipped; before this work 177 / 22 / 16.

## Studio steps (for the coordinator)

Play with one player; `uid` is the player's UserId. QA commands: `ServerStorage.QA:Invoke(name, ...)`.

1. Engine tests: `ServerStorage.QA:Invoke("runTests")`. Expect `Cnt02.spec` 8 passed (the trade
   preview test runs in the engine), and Pets01, Pets02, Exhibit, Ice02, IceSpawn, Seams, Thaw, World
   green.
2. AC1, five views of one pet: `QA:Invoke("grantPet", uid, "birch_fawn", 2.2, "golden", 3)`.
   - Card and detail: open Pets; the card shows the gold star badge "3" and twinkles on the model; the
     detail preview shows the same palette and twinkles; the Stars chip shows a drawn star and "3".
   - Follower: follow the pet; no star badge or number over or beside the name tag (rev 87); golden
     motes around the pet.
   - Exhibit: place it; the pedestal's front face is blank and the focus card shows no star count (rev
     87); motes on the pet.
   - Ice: `QA:Invoke("spawnNear", uid, "birch_fawn")` gives a block of that species (its roll may not be
     Golden; for a Golden ice look compare the tint of a Golden wild block if one appears, or check the
     LOD swap at 90-110 studs on any block).
   - Trade preview: in the command bar on the client,
     `require(game.ReplicatedStorage.Shared.PetDisplay).tradePreview({sp="birch_fawn", sz=2.2, va="golden", stars=3}, 1).Parent = <some ScreenGui Frame>`.
   - Capture on phone (667x375 and a 320 px portrait) and desktop (1920x1080). Same palette and
     sparkle in all five, badge "3" on the card and the trade preview only; follower and ice the same
     model size.
3. Ice scale, side by side: stand in Birch Backwater (or Coral Tide, where plates grow most) and run
   `QA:Invoke("thawBlock", uid, "small", nil, 10)`, `QA:Invoke("thawBlock", uid, "large", nil, 22)` and
   `QA:Invoke("thawBlock", uid, "core", nil, 38)`; screenshot the three blocks from the side, thaw each,
   and screenshot the three runners next to their (now empty) spots. Each runner must be the size it was
   in its block; no pet pokes out of its block. In Coral Tide look for a turtle, manta or orca block:
   the block is deeper than a plain plate, the pet fully inside.
4. Re-freeze: let a runner escape; it freezes into its new block without shrinking.
5. Bestiary: catch (or grant) a Frost or Golden pet of a species, open the Bestiary on that entry on
   the phone frame and on desktop. Caught swatches are coloured circles; tap one: the preview changes
   to that look and keeps turning from the same angle, the ring moves to it. A "?" swatch does nothing.
   With a gamepad, the caught swatches can be selected and pressed; the "?" ones are skipped. 12 px
   between swatches, none under the scroll bar.
6. Low effects on (Settings): no motes anywhere, no twinkles in cards; the card star badges still
   shown.
7. Performance: a full server pen with many Frost/Golden/Crystal pets: `PetFxController.count()` on a
   client stays <= 24 sparkles; §13 frame budget on a low-end phone profile.
