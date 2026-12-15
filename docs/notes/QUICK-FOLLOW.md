# FOL-05 quick follow (spec revision 126)

Owner (2026-12-06, `design/owner-input/2026-12-06-quick-follow.md`): "Мені треба швидко фоловити і анфоловити
петів. Зараз мені треба довго листати аби найти петів яких анфоловити, аби зафоловити нових".
Built offline by the quick follow agent (branch `worktree-agent-a9c5b60f7e6a76b77`, no Studio). Status: todo
until the Studio items below pass; the coordinator sequences `game-plan done`.

## What the player gets

- **Following strip** at the top of the Pets panel body: one tile per owned follow slot (followers first, their 3D
  card icon in the rarity rim; an empty slot is a plain "+"). Tap a follower tile: it is stored at once.
- **Follow toggle** on every card (round paw at the art's bottom right, 48 px tap area): dark = tap to follow, lit
  green = follows (tap to unfollow), grey = in a trade (refused), gold = waiting in swap mode.
- **Full slots**: 1 slot swaps at once; 2-5 slots enter swap mode (follower tiles pulse gold), a tile swaps in one
  request `PetFollow(new, true, out)`, a tap anywhere else in the body cancels.
- **Sort**: only the explicit Follow sort promotes followers (revision 210).

## Code map

| Part | File |
|---|---|
| Decisions (pure) | `src/shared/Logic/QuickFollow.luau` |
| Server swap rule (pure) | `src/shared/Logic/PlaceLogic.luau` `PlaceLogic.swap` |
| Server path | `src/server/Systems/Pets.luau` `Pets.follow(player, uid, on, replace)`, `FOLLOW_SPECS` third optional uid |
| Sort | `src/shared/Logic/PetSort.luau` `sort` |
| Layout (pure) | `src/shared/Logic/CollectionLayout.luau` `strip`, `countBeside`, `shift`, `cardCorners().toggle` |
| Client | `src/client/Controllers/CollectionController.luau` (strip, toggle, swap mode, catcher, pulse) |
| Text | `UiText.followReason.swap`, `UiText.collection.countBeside2` |
| Tests | `tests/QuickFollow.spec.luau` (offline), `tests/PetFollow.spec.luau` engine part (Studio Play) |

## Measured layout (offline, `tests/QuickFollow.spec`)

- 667 x 375 phone body 568 x 220: 48 px tiles on one row for 1-5 slots, the count line beside them on two lines
  ("N / 500 pets, On show n / s" / "Following f / F"); the grid's view loses 24 px (the 60 px band less the
  36 px count row it replaces).
- 320 px portrait (264 x 452): 5 tiles wrap to 2 rows; the count line stays in the list.
- HD 1080 (661 x 510): 64 px tiles; the detail stays a side pane.
- Average Windows laptop (582 x 431): the strip leaves too little height for the pane, so the detail is now a page
  (was a pane). Decision recorded in DECISIONS "Spec revision 126"; reversible by the owner.

## Studio checklist (FOL-05-AC4 engine half and AC5)

Setup: Play, QA grant of at least 8 pets, 2 owned follow slots, one pet offered in a trade (open a trade with a
second test player, or `Pets.setTradeLocked` from the server command bar). Client hook:
`Players.LocalPlayer.PlayerScripts.PetsQA:Invoke(cmd, arg)` with `"follow", uid`, `"tile", index`,
`"elsewhere"`, `"state"`; the reply has `strip`, `countBeside`, `countBox`, `firstCards`, `swap`.

1. Run `tests/PetFollow.spec` in Play (engine part): the rev 126 swap block passes (`swap,args,args,args,trade`).
2. **Phone 667 x 375** (Device Simulator, landscape), panel open:
   - Strip at the top, 2 tiles (48 px), count line beside them on two lines; Sort and Show best below, clear of
     it; nothing overlaps; screenshot.
   - Follow from a dark toggle: the toggle lights green, the pet appears in the strip and as a follower in the
     world within 1 s; the card moves to the front of the grid.
   - Unfollow from a strip tile and from a lit toggle: the tile turns "+", the toggle dark, the world follower
     leaves.
   - Fill both slots, tap a third pet's toggle: toggle gold, tiles pulse; tap tile 2: the pets swap in one step
     (the new pet in tile 2's place). Repeat and tap the grid instead: swap mode ends, nothing changes.
   - The traded pet: toggle grey; tapping it shows "That pet is in a trade."; as a follower its tile is dimmed and
     refuses.
   - Open a card's detail page: the strip hides with the grid; Back brings it back.
   - Release mode: toggles hidden, strip dimmed and inert.
3. **Desktop HD 1080**: 64 px tiles, detail in the side pane under the strip; repeat follow / unfollow / swap once.
   **Average Windows laptop**: detail as a page (expected); screenshot both.
4. **1 owned slot**: tapping a new pet's toggle swaps at once (no swap mode).
5. **Gamepad only**: open the panel -> selection on the first follower tile; press it -> unfollowed. Fill the
   slots, press a card's toggle -> selection jumps to the first swappable tile; press it -> swapped. Enter swap
   mode again, move back to the waiting card's toggle and press A -> cancelled, selection stays on that toggle;
   enter it once more and press A on another card's body -> cancelled (no detail opens on that press).
6. Console: no errors or warnings from CollectionController / Pets during all of the above.

## Open points for the owner

- Average Windows laptop now shows the detail as a page (strip height); alternative: a pane with a scrolled stat
  block.
- One owned slot swaps at once without swap mode (no extra tap); with 2+ slots the player picks.
- The detail's Follow button keeps the R40 auto replace (longest-following, not in a huddle); the strip swap may
  take a huddle member out because the player names it.
- The card's separate Following badge is gone: the lit toggle carries that mark (same green paw).
