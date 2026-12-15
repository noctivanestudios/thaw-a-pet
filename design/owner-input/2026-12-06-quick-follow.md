# Owner input 2026-12-06: quick follow / unfollow

## Verbatim

> Мені треба швидко фоловити і анфоловити петів. Зараз мені треба довго листати аби найти петів яких
> анфоловити, аби зафоловити нових

## Today (rev 60, CollectionController)

Tap a pet in the Pets grid -> detail -> Follow / Base / Store. To unfollow, the player scrolls the grid to
find the follower. With 1-5 follow slots and hundreds of pets this is slow.

## Proposed (coordinator default, owner may change)

1. A "Following" strip pinned at the top of the Pets panel: one tile per follow slot (owned slots only) with
   the follower's 3D icon; tap a follower tile = unfollow (store) at once; an empty slot is a plain "+" tile.
2. Follow from the grid in one tap: each pet card gets a small follow toggle (no detail needed). When every
   slot is full, tapping follow on a new pet makes the strip's tiles pulse; tapping one swaps them (one step).
3. Followers sort first in the grid (and show their badge), so they are always at hand.
4. Server-authoritative as today (PetFollow, rate-limited); gamepad: the strip is the first selectable row;
   minimal text, 48 px touch floor, 12 px gaps.
Queued for the next free agent slot.
