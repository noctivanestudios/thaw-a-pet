# Pet nicknames (spec rev 50)

Owner playtest request (2026-12-04): "add the ability to rename pets". Decisions and reasons:
`design/DECISIONS.md` "spec revision 50"; rules in `design/GAME_SPEC.md` (§4 Pets, §4 Trade, R9, §5,
§8). Built offline; nothing below has run in Studio yet.

## What exists now

- `src/shared/Logic/PetNameLogic.luau`: the one validator (`sanitize`: 20 code points, 200 bytes,
  valid UTF-8, no control or invisible characters, spaces collapsed and trimmed, "" clears, spaces
  only refused), `repair` (load), `title` / `heading` (display), `evolvedName`, `forTransfer`
  (TRD-01 ledger copy without `nk`), `encodeShow` / `decodeShow` (the `ExhibitNames` attribute).
- `src/server/Systems/PetNames.luau`: remote `PetRename(uid, name)` through Guard (specs, 2/s burst
  4), then 1/s burst 3, ownership, sanitize, trade lock, one request in flight, re-check after the
  filter. TextService `FilterStringAsync` (PublicChat) + `GetNonChatStringForBroadcastAsync`, on every
  rename and once per session for stored names (follower and pets on show first). Only filtered text
  is sent: PetsSync `names` to the owner, player attributes `ExhibitNames` / `FollowerName` (written
  by `Systems/Exhibit` through `Exhibit.setNameLookup`). Fail closed.
- Data: `PetRecord.nk` (Template comment), `Migrate.sanitize` repairs or drops bad values.
- Evolution (`Systems/Pets.evolve`): the chosen pet's nickname, else the first other input's.
- Client: `UI/RenameStep.luau` (the step and the pencil icon), `Logic/RenameLayout.luau` (rects,
  keyboard aware), `CollectionController` (pencil at `CollectionLayout.detail().rename`, species chip,
  names on cards and title, Notify `petRename` / reject handling, `debugState().rename`),
  `ProfileController.names`, `FollowerController` (tag text, live on `FollowerName`),
  `ExhibitController` (pen tags and focus card from `ExhibitNames`).
- Strings: `UiText.rename`, reasons `name long`, `name invalid`, `name blank`, `name filter`,
  `renaming`.

## Evidence (offline)

- `node tools/rbx-check.mjs`: PASS (StyLua, selene, luau-lsp strict, Rojo build), after merging main
  (TTL-01) into the branch.
- `lune run tools/sim/run_specs.luau Rename.spec PetsPanel.spec Data.spec Pets02.spec Ui.spec`:
  22 passed, 1 failed, 5 skipped. The failure is Pets02.spec failing to load offline ("service
  HttpService is not emulated offline"); it fails the same way on the untouched base. Rename.spec:
  5 passed (validator incl. a 600-case random sweep, display/evolution/transfer rules, the attribute
  codec with a 200-case random round trip, the rename step on 13 HUD frames with and without a phone
  keyboard at half the screen height, the Rename button on the same frames with a 20-character
  nickname), 4 engine tests skipped (need Play).
- All offline specs after the merge: no failure outside specs that need engine services or
  Instances (load errors such as "service Players is not emulated offline", PetBuilder.spec's
  Instance.new); none of them touch the changed modules.

## Needs Studio (coordinator)

QA calls are `game.ServerStorage.QA:Invoke(<command>, uid, ...)` in Play.

1. Engine tests: `QA:Invoke("runTests", uid)`. Expect the four Rename.spec engine tests to pass:
   own rename (raw text saved, filtered text in `FollowerName` / `ExhibitNames`, "" clears),
   refusals (another uid -> `not owned`, 201-byte string and a number refused by the specs and the
   handler, spam -> 3 accepted then `cooldown`, trade lock -> `in trade`, filter error -> `name
   filter` with nothing changed, a pet released during the filter -> `not owned`, a second request
   while one waits -> `renaming`), evolution keeps the name, and the real TextService filter answers
   (that one skips itself with a reason if Studio's filter is unavailable). No other spec may
   regress; the tests restore pets, album, exhibit, follower, the filter and rate limits.
2. Desktop rename: open Pets, pick a pet, click the pencil right of the name. The step shows "Rename
   <species>", the box focused with the cursor at the end, placeholder = species name, "0 / 20
   characters". Type "Biscuit", press Enter: hint "Checking the name...", then the step closes, the
   status reads "Renamed to Biscuit.", the detail title is Biscuit with the species as the first
   chip, the card says Biscuit. Reopen, press Escape: closes, nothing sent. Reopen, clear the box,
   Save: "Name cleared.", title back to the species, chip gone. Type 25 characters: the box stops at
   20. Paste text with a newline or only spaces: the hint explains (spaces only clears the name).
3. Phone (Device Simulator, iPhone 17 Pro and Galaxy A06 presets, landscape): tap the pencil; the
   on-screen keyboard rises and the box with Cancel / Save sits above it (title and hint may hide on
   short screens, by design); the keyboard's return key saves. Check the pencil is 48 px with a
   12 px gap after the name, and on a narrow portrait frame that it sits beside the model above the
   chips. Screenshots: the detail with a nickname, the step without and with the keyboard.
4. Gamepad: select the pencil with the D-pad, press A: the box is selected; A opens the keyboard;
   Cancel and Save are reachable; Cancel (or a save) returns the selection to the pencil. Note what B
   does while the step is open (not bound by the step; record it).
5. Two clients (Test > Clients and Servers, 2 players): player 1 names their follower "Biscuit" and
   a pet on show "Pebble" (Show it from the detail). On player 2: the follower tag over player 1's
   pet reads Biscuit and the pen tag / the pen focus card read Pebble (the card's info line starts
   with the species). Rename again on player 1: player 2's tags update without the pet model being
   rebuilt.
6. Filtered text: rename a pet to a word the filter replaces (a common swear word, or a phone
   number such as 5551234567). Studio may not apply the filter; if it does not, check in a private
   test server. The detail, tags and
   status show the hashed text; the console shows no raw text. If Studio's filter does not hash,
   record that and repeat this step on a live private server.
7. Rejoin: `reload(uid)` (or Stop and Play): names come back on the detail, follower and pen tags
   (the follower and pets on show first), and the console has no `[PetNames] filter failed`
   warnings.
8. Evolution: give three identical pets (`grantPet(uid, "birch_fawn")` three times), name the
   second, evolve from the first: the result is called by the second's name.

## Open

- Studio steps above; the live filter behaviour (hashing in Studio vs a live server) is unverified.
- TRD-01 must use `PetNameLogic.forTransfer` for the ledger copy when it is built.
- The pane/page choice still measures species names; a nickname in the pane can push one stat line
  into the scroll area (no overlap, by `CollectionLayout.stats`).
