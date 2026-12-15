# EXH-01 notes (code and unit tests; Studio check pending)

Owner report (2026-12-04): "Neither the Bestiary nor the pet storage at the base works at all." This
note covers the pen side (exhibit, collector, slots). The Bestiary is ALB-01.

Feature status in `design/features.json` is unchanged. `game-plan.mjs start EXH-01` refuses because
PET-01 is still `todo` in the plan (its code is in). The lead runs `start` / `done` after Studio.

## What was broken or missing

- **No client ever sent `ExhibitAction`.** The server handler existed. The Collection panel had no
  place or remove control, and nothing bound the `Collect` input action.
- **No client drew exhibit pets.** Pedestals stayed empty for everyone; only the server's base
  attributes changed.
- **Not streaming-safe.** The exhibit and collector store were base-model attributes. A client with
  the pen streamed out saw nothing. `AwayController` walked to a tagged pad part that may not exist
  on the client.
- **AC2 drift.** Income was added per tick (`+ips` each `task.wait(1)`). Late wake-ups gave about 406
  instead of 420 over 60 s, outside +-7.
- **Remote gaps.** `collect` had no range check (pay out from anywhere). `place` did not refuse pets
  offered in a trade.

## What exists now

- `src/shared/Logic/ExhibitLogic.luau` (pure). It holds base claim/free, accrual by measured time
  (cap 60 min of income, a larger store is kept, at most 5 s per step) and the range check at the
  pad. It also has fill / best / showTarget, the place and remove checks, the locked-pedestal plan
  (Coin slots with prices, pass, VIP), the descriptor and the replicated string, the pedestal size
  fit, the idle pose and the income text. `ARG_SPECS` are the remote's argument specs.
- `src/server/Systems/Exhibit.luau`: registers `ExhibitAction` itself (Guard 6/s burst 10 + specs).
  It publishes the player attributes `BaseIndex, Exhibit, ExhibitSlots, ExhibitBought, IncomeMult,
  IncomePerSec, CollectorStored, CollectorCap` and clears them when the base is freed. Accrual
  runs at 1 Hz by `os.clock` delta. Collect works on a pad touch (own pad, 1 s debounce) or by
  remote at the base. `Exhibit.handle` is shared with QA.
- `src/client/Controllers/ExhibitController.luau`: every client draws every pen from those
  attributes.
  - Pets: canonical `PetModel.build` at `PetLogic.worldScale`, compressed into the pedestal range,
    facing the plaza, with a bob and a slow turn within 70 studs.
  - Small stud-sized tags (name, rarity, income/s). A large pixel card sits over the pet nearest the
    character, for phones.
  - Frost cubes on locked pedestals with the price, "Exhibit Pass" or "VIP slot". Empty pedestals
    read "Empty".
  - The owner gets a Buy slot prompt on the next Coin slot (`buySlot` -> `Upgrades.buy`). The
    collector board has a live counter, and the owner gets a Collect prompt (C / ButtonX and the
    `Collect` action, range-checked locally too) with a coin burst.
  - Pens are built within 130 studs of the camera (pens are 52 apart, so 2-5 pens), dropped past
    170, and shown only while their parts are streamed in. A pen is redrawn only when its
    attributes change. Pets cast no shadows. Only the 12 nearest pets within 60 studs move, at
    30 Hz. Nothing here is AlwaysOnTop.
- `CollectionController`:
  - The column is Show / Swap in / Take off, then Lock, then Follow. Release moved into the filter
    row (140 + 12 + 140 + 12 + 112 = 416 of the 426 px phone grid).
  - A new info row shows "N / 500 pets" and "On show n / slots", with a Best pets button.
  - Status lines come from Notify `exhibit` and ExhibitAction rejects.
- `AwayController`: walks to the HubLayout collector and closes on `CollectorStored == 0`.
- `FollowerController`: uses `ExhibitLogic.parseDescriptor` (one parser).
- `QA exhibit(userId, action, petId?, slot?)`. `init.server`: trade-lock check wired, and
  `Pets.onRemoved` redraws the pen once per frame (no auto-fill, so slots the player emptied stay
  empty).
- Profile keys: only canonical `"1".."14"` count (`ExhibitLogic.slotFromKey`). The join auto-fill
  drops malformed keys such as `"0"` or `"01"` from a damaged save.

## Decisions (not in the spec)

1. **Show places in the lowest free slot, or swaps out the weakest pet when the exhibit is full.**
   No slot picker on phones. The server re-checks.
2. **A fractional remainder stays in the collector** after a collect: only whole Coins pay. The
   collector reads 0, so AC2's "resets to 0" holds as shown.
3. **The remote collect needs the character within 14 studs (10 up or down) of its own pad.** R8
   says "COLLECT at the base". A pad touch passes the same check, so a forged touch from afar
   pays nothing.
4. **Pedestal size:** a runner's size 0.8..2.6 maps to 0.85..1.25 of the species' size-1 world
   scale. No pet is longer than 4.2 or taller than 4.8 studs (pedestals are 4.67 apart).

## Tests

`tests/Exhibit.spec.luau` has 17 pure tests and 1 engine test. The engine test skips without Play
and a player. It covers AC1 claim/free/reassign, AC2 420 (also with late ticks), the cap, the live
counter, the collect range, argument specs, place/remove refusals, fill/best/showTarget, the slot
plan, slot keys, descriptors, pedestal fit, idle pose and income text.

The engine test covers:
- AC1 on the live player;
- AC2 through `Exhibit.accrue` / `collect`, with a collection of only the three test pets;
- handler refusals with nothing changed;
- the remote collect refused 40 studs out in the plaza and paid at the pad (the character is moved
  with `PivotTo` + `Movement.reset`, then put back).

Lune (offline, stubs): 17 passed, 0 failed, 1 skipped. A mutation run (per-tick flooring, an
off-by-one active check) failed 2 tests, so the harness can fail.

## Review (independent read-through, 2026-12-04)

No critical or high findings. Resolved:
- **Medium: `IncomeMult` stayed boosted after Income Rush ended** (boosts end by the clock, with no
  `Perks.onChanged`). It is now published on the 1 Hz tick.
- **Medium: `Pets.onRemoved` -> `autoFill`.** A bulk release ran up to 100 fills and refilled slots
  the player had emptied. It now runs one deferred `Exhibit.refresh` per player.
- **Medium: phone cost.** Build distance went from 170 to 130, pets cast no shadows, a pen is redrawn
  only on attribute change, and only the 12 nearest pets animate, at 30 Hz.
- **Low: a pad touch skipped the range check.** It now needs `atBase`.
- **Low: malformed slot keys earned.** Fixed with `slotFromKey`.
- **Tests:** the live range check was skipped near spawn (now it always moves the character); the
  test depended on the tester's own pets (now hermetic); the phase check compared a value with
  itself (now it checks every pen and slot).

Not changed:
- `FollowerController` builds a raycast filter table every frame. This is not EXH-01 code; it is a
  PET-01 follow-up.
- The live test calls `Exhibit.handle` directly, so Guard's rate limit and the spec wiring are
  covered only by `Guard.spec` and the pure spec test.

## Studio check (lead)

1. Play solo. Expected output: `[client] ready`, no errors. Your pen shows up to 4 pets on the low
   row, "Empty" on the rest of slots 1-4, frost cubes with "400 Coins / Buy slot" on slot 5, prices
   on 6-10, "Exhibit Pass" on 11-13 and "VIP slot" on 14.
2. Open Pets (Collection), pick a pet, press Show: it appears on a pedestal and the status line says
   so. Press Take off, then Best pets. Check the info row and the Release button on the phone
   profile (Device Simulator), including the gaps.
3. AC2: `QA exhibit` / the engine test via `ServerStorage.QA:Invoke("runTests", uid)`. Or place 3
   pets with 1, 2 and 4 income (`birch_fawn` sz 1, sz 2, sz 1.6 stars 2), wait 60 s, then touch the
   pad: +420 +-7 and the board reads 0.
4. Press C away from the pen: nothing. At the pad: collect, a toast and a coin burst.
5. Multiplayer (2 clients): each sees the other's pets, tags and board. Walk 250+ studs away and
   back: pets return.
6. AC3: set `lastSeen` back 10+ min with Coins stored, rejoin: the card shows, and Walk to collector
   reaches the pad.
7. Screenshots: pen from the plaza, the focus card at phone size, and a locked pedestal close-up.

## Label fix (Studio review 2026-12-04)

The lead's Studio check found that front-row and back-row labels overlapped at normal viewing
distance ("Exhibit Pass Locked" over "Birchling Fawn Common +1/s"). Stud-sized tags only stop
overlap between neighbours in the same row. The back row stands 6 studs behind the front row and
2 studs higher, so its tags project onto the front row's. Fix:
- Prices, "Exhibit Pass", "VIP slot" and "Locked" are written on the frost cube's front face (a
  SurfaceGui). "Empty" is written on the pedestal's front face. No floating label is left.
- Pet tags have two lines (name, income/s), are 3.6 x 1.15 studs, show within 30 studs and fade out
  from 20.
- `ExhibitLogic.tagHeights` places each back-row tag 2.5 studs above the front-row tag of its
  column, up to the awning (9.5). A tall front pet's tag stays low enough for that gap to fit.
  Measured from the plaza (pitch 0-30 degrees, 4-20 studs out): 0 of 617 front/back pairs overlap.
- Every 0.1 s, all labels are projected to the screen. `ExhibitLogic.declutter` keeps the focus
  card and collector boards, then the nearest labels, and hides any that would overlap a label
  already kept.

Tests: 20 pure tests pass under Lune. The new ones cover declutter (300 random boxes), fade, tag
heights and the plaza projection. A mutation run (row gap 0.5, pinning off) failed 3 of them.
