> Historical design only. The owner removed wishes, badges and the remote. See [current trading behavior](TRD-01.md).

# Wishlist star (spec rev 101) and Studio-round fixes (main 14678a3)

Wishlist agent, branch `worktree-agent-a5fbde770bd1c418b`, built on the Hooks branch (rev 96), offline,
no Studio. Owner input: `design/owner-input/2026-12-05-speed-and-wishlist.md`. Decisions:
`design/DECISIONS.md` "spec revision 101". Plan status unchanged (the coordinator runs `game-plan`).

## What was built

- **Star on any Bestiary entry.** A round 48 px button with a drawn star (`PetDisplay.drawStar`, no
  text, no glyph) at the preview's top right, 8 px in (`BestiaryLayout.star`), on found and unfound
  entries; gold when on, grey when off. Rev 96's "Wishlist" button and its two strings are gone. Taps
  draw at once and go out 0.6 s after the last; a sixth star toasts "Up to 5 pets on a wishlist.".
- **No leak.** `SetWishlist(numbers)`: up to 5 Bestiary numbers, whole, 1-120, no repeats
  (`TradeLogic.parseWishlist`, Guard 1/s burst 3); the profile still saves species ids. StateSync
  sends the owner numbers (`TradeLogic.wishNumbers`); `GetBestiary` is unchanged by stars. So a star on
  an unfound pet puts no id, name, rarity, dex or look in the owner's payload or UI.
- **Partner sees by their own knowledge.** The trade session view's `them.wishlist` is built per viewer
  (`AlbumLogic.wishTiles`): `{ n, id, name, rarity }` where the viewer has caught the species, else
  `{ n }` at L0 and `{ n, sil, zone }` from L1. The picker shows them first under "Wanted"
  (`TradeLayout.picker`): a model card, the silhouette on the zone tint, or a dark "?"; a tap reads
  "Name, Rarity" or "#014 ???, Zone". "Wanted" also marks the partner's offered card of a species the
  viewer starred and has caught (rev 96 AC4 asked for it; the old code never drew it).
- **Fixes from the Studio round.** Night eyes glow on every eye part (`SpeciesConditions.isEyePart`:
  "Eye", "Eye2", ...). Trade star badge drawn beside the ViewportFrame (it rendered as an empty gold
  plate: nested GuiObjects in a ViewportFrame are not drawn), clear of the Spark plate
  (`TradeLayout.marks`). Bestiary header: the bar sits between the count and the measured bonus text,
  or on its own line (`BestiaryLayout.headerParts`). Chance line: "... at night" / "by day" /
  "during <weather>" (`UiText.bestiary.chanceWhen`, `AlbumLogic.chanceLine`).

## Offline evidence (2026-12-05, this branch after merging main 14e2d3b)

- `Wishlist.spec` 5 pass: payload leak checks at L0-L4 (StateSync numbers only; Bestiary view identical
  with and without stars; no id, name, dex or feature string anywhere), partner tiles by the viewer's
  knowledge at L0-L4 (caught: full card; not caught: only n / sil / zone, each also shown by the
  viewer's own entry), server source checks (Sync, Trade view, SetWishlist parse and rate), the star on
  the 13 HUD frames (48 px, inside the preview, >= 12 px from Back and Close), the picker on the 13
  frames (48 px tiles 12 px apart, label clear, height covers all).
- `Trade.spec` 14, `TradeHooks.spec` 2, `TradeLayout.spec` 4 (cell marks), `Cnt02.spec` 11 + 1 engine
  skip (badge beside the viewport, 7:1 contrast; Bestiary header on 13 frames), `Conditions.spec` 7
  (every eye part, versus 1 per runner under the old rule), `BestiaryResearch.spec` 9 (chance line),
  `Album.spec` 13 + 4 engine skips, `Ui.spec` 15, `PetsPanel.spec` 7, `Data.spec` 11.
- `node tools/rbx-check.mjs` PASS; `game-plan validate` ok (86 features), `guard` ok.

## Studio checklist (coordinator slot; Rojo on this branch)

Engine specs first (server command bar): `game.ServerStorage.QA:Invoke("runTests", nil, "Cnt02")`
(the trade preview test: holder Frame, no GuiObject inside the viewport, star and count above it) and
`"TradeEngine"` (regression, 12 pass).

Two clients plus a third, Mock data. P1 has caught species A (say #003) and not species B (#014);
P2 has caught B; P3 has caught neither. Run on the 667 x 375 phone (Device Simulator) and on desktop
1080p.

1. P1 Bestiary: the star sits at the preview's top right on found A and on unfound B, 12 px or more from
   Back (phone page) and Close; 48 px. Star A and B: gold at once; B's entry shows nothing new (no name,
   no model, same lines as before the star). Star 3 more, then a 6th: toast, stays grey. Take one off
   and on.
2. P1 client after 3 s: `ProfileController.state.wishlist` holds 5 numbers (no strings). Search the
   client's received Bestiary for B's id or name: absent.
3. P1 and P2 trade. P2 taps "+": the first row under "Wanted" shows A and B as full cards with names
   (P2 caught both) or as P2's own Bestiary tiles for those P2 has not caught. P2 offers A: in P1's window
   that card shows "Wanted"; P2's own cell of A shows "Wanted". Nothing in P1's window names B.
4. P1 and P3 trade. P3's picker shows B as P3's own tile ("?" at L0, silhouette on Pine Woods' tint
   from L1); a tap reads "#014 ???" (and the zone from L1).
5. Trade preview cells of a starred (evolved) pet: gold plate with a dark star and count, readable, not
   under the Spark plate (phone cells 57-62 px).
6. Bestiary header on the phone with a bonus ("+2% income"): the bar does not touch the text.
7. A night species (Moon Owl) at L3: the chance line ends "at night". At night in its zone: both eyes
   of a night runner glow.
8. Screens of steps 1, 3, 4, 5 and 6 on both devices; Output without errors.

## Evidence lines (paste after the Studio run; fill the bracketed parts)

- `--evidence "TRD-01-AC4=TradeHooks.spec 2 + Wishlist.spec 5 pass (payload leak checks for an unfound starred species at L0-L4, partner tiles by own knowledge, star and picker on 13 frames); Studio [date]: star on found and unfound, unfound shows nothing new, 5 numbers synced, 6th toast, P2 picker by P2's knowledge, P3 by P3's, Wanted both ways, Trades opened the history [screens]"`
- `--evidence "ZON-04-AC3=Conditions.spec 'every eye part' pass (2 eyes per conditioned runner); Studio [date]: both eyes glow at night [screen]"`
- `--evidence "CNT-02-AC1=Cnt02.spec badge test (beside the viewport, 7:1) + TradeLayout.spec marks pass; Studio [date]: Cnt02 engine trade preview pass, star and count readable on 667x375 cells [screens]"`
- `--evidence "ALB-01-AC7=Cnt02.spec 'Bestiary header on the 13 HUD frames' pass; Studio [date]: 667x375 bar clear of '+2% income' [screen]"`
- `--evidence "ALB-01-AC4=BestiaryResearch.spec chance line pass; Studio [date]: Moon Owl at L3 reads '... at night' [screen]"`

## Open issues

- The Collection cards (`PetDisplay.viewport`, `CollectionController`) and the Bestiary preview still
  parent the twinkle overlay inside a ViewportFrame, the same unsupported nesting that blanked the
  trade badge, so those twinkles probably do not draw. Not changed here (outside this task); verify in
  Studio and move them beside the viewport with `PetDisplay.dress` if confirmed.
- `Config/Pets` is replicated (ALB-01 open item), so a datamining client can still map a number to a
  species; the rule covers what the server sends and the UI shows.
