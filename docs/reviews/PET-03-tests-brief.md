# PET-03 tests brief (for the independent review)

Feature: PET-03 "Pets panel on phones: row cards, two full rows" (spec rev 171, §8 Quick follow "Pets grid on
phones"), branch `feat/pet-03-phone-cards`. Code under test: `src/shared/Logic/CollectionLayout.luau`
(`rowCardsFor`, `panel`, `rowCard`, `popover`, `toolbar`). The implementer wrote these tests; per the owner rule
they are not to be trusted on the implementer's word.

Run offline: `lune run tools/sim/run_specs.luau --dom PetsPanel.spec QuickFollow.spec`.

## Frames

`tests/PetsPanel.spec` `DEVICES`: the 13 HUD frames of AC1 plus the iPhone 13 (844x390, safe 750x311 as
`tests/Ui.spec`). Bodies come from `HudLayout.card` (`bodyOf`), not from CollectionLayout. Literal expectations
per frame: `rows` (row cards: 320 px portrait, 667x375, A06, A16, iPhone 17 Pro, 16 Pro Max, iPhone 13) and
`open` (full rows on opening: 3 on the 320 px portrait and the 16 Pro Max, else 2).

## PET-03-AC1 test (new)

- Kind: `rowCards` equals the literal `rows`, and equals the rule "two 136 px rows (284 px) do not fit the list"
  computed from the base layout (pinned: the list under the toolbar; else the body under the strip band);
  7 row-card frames and 7 136 px frames (literal "7/7").
- For every frame x 1-5 slots x single / Trades / release x 0, 1, 2 chips x status off / on:
  - the kind and columns never change; cards one 12 px gap apart; row cards 52 px, >= 248 wide, 2 columns
    landscape, 1 on the 320 px portrait;
  - the Filter is on the strip row exactly on landscape row-card frames with single 1-4 slots, Trades 1-3,
    release 1 (literal table from the spec); the count is in the popover exactly then (single mode), never
    also in the toolbar;
  - strip row items (tiles, Filter square, actions) >= 48 px, inside the body, one gap above the list,
    pairwise >= 12 px; toolbar Filter and chips >= 48 px; list and status inside the body, list one gap over
    the status line;
  - rows: the plain case (1-4 slots, single, no Trades, chips or status) shows `open` full rows from the top,
    the 320 px portrait with its toolbar pinned; every case shows >= 2 full rows once the toolbar scrolled
    (>= 1 above a status line). Exception, stated in the test: 136 px frames whose pinned toolbar wraps to
    2+ rows (desktops with two chips, rev 152's flip-free pinning, unchanged by PET-03) check only >= 1;
  - popover: inside the body, never over its Filter button; the count line first (12 px in, >= 18 px tall,
    inside the box, each button one gap under it) exactly where `popCount`.
- Row card geometry at 248, 252, 272 px: icon 44 px 4 px in; name line >= 140 (normal mode); name over income,
  24 px lines (Theme textMin 18); text one gap after the icon; toggle hit 48 x 48 at the right end, centred,
  its 32 px plate inside, clear of the text; stars on the icon's corner, >= 12 px from the text, clear of the
  toggle. Release mode with plates 0 / 22 / 50 px, stars 0 / 36, lock on / off: plate at the right end, tick
  beside it, marks and badges >= 12 px from the text, badges inside, on the icon, apart by >= 4 px.

## Updated tests

- `PetsPanel.spec` "Pets panel layout": toolbar height 0 for 0 rows; the Filter checks branch on
  `filterBeside`; the count is in the popover there; the grid starts one gap under a non-empty toolbar; row
  cards >= 248 x 52 else >= 112 x 136; the 568 x 184 phone now expects 2 columns of 272 px row cards, Filter
  beside, 0 toolbar rows (was 4 cards a row and one toolbar row); the popover checks anchor on the Filter where
  it is and require it clear of the button.
- `QuickFollow.spec` FOL-05-AC1: the strip-row Filter is checked with the actions (inside the body, in the
  strip row, 12 px from every tile); an empty toolbar is not a part; 667x375: toolbar rows 0 with 1-4 slots, 1
  with 5.

## Evidence

- Against the rev 152 `CollectionLayout.luau` (base f508855) PET-03-AC1 and "Pets panel layout" fail.
- Mutations, each caught by PET-03-AC1: ROW_H 60; no row cards; no strip-row Filter; the old popover rule;
  no row-card unpin; ROW_LOCK 24; text to the card's end; ROW_MIN 120; kind measured with 5 slots; count kept
  in the toolbar; toggle hit 44 px.

## Not covered offline

The client (`CollectionController`) wiring: card parts placed per form, the square viewport, the Filter square
(no word, centred mark), the popover's count label, 18 px text at runtime. PET-03-AC2 (Studio, visual review)
covers them; the QA hook (`PlayerScripts.PetsQA`) reports `toolbar.rowCards`, `filterBeside`, `popCount`,
`popCountBox`, `list`, and per card `kind`, `box`, `name`, `income`, `nameSize`, `incomeSize`.
