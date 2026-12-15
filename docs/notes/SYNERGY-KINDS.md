# Synergy kinds: follow and base synergies (spec rev 129; Studio pending)

Base synergies agent, 2026-12-06, offline (no Studio). Owner, 2026-12-06: "Синергії є два види: ті коли
пети за тобою йдуть, і ті коли пети стоять на базі" (two kinds: while the pets follow you, and while they
stand on the base). Player-facing name: Synergy; code, saves, remotes and analytics keep "huddle".
Spec: GAME_SPEC R37 (Place, Active, Size and slots, Follow them, Put on base), R36 Show best, §3 Huddles
(Place column, place rule, size rule), §4 Bonuses, §8 Huddles tab and card. Plan: HDL-01-AC1/AC3/AC4
restated, HDL-01-AC6 new, HDL-02-AC1..AC4 restated (both features still todo).

## The split

Rule: each zone's two huddles, and the two that cross zones, take one place each; the more passive kind
goes on the base (Income, Collector, Catch Coins, Heat, tool kinds, Thaw speed, Catch speed); on a tie the
larger huddle goes on the base. The owner moves a huddle by changing its `place` in
`src/server/PetMeta/Huddles.luau` (nothing else holds a list; `tests/PetMeta.spec` SPEC_HUDDLES pins it).

| Synergy | Zone | Members | Kind (code; spec rev 106 in brackets) | Place |
|---|---|---|---|---|
| Pond Pals | Birch | 2 | Catch speed (Precision) | Follow |
| Burrow Buddies | Birch | 2 | Heat | Base |
| Dig Crew | Amber | 2 | Catch Coins | Follow |
| Armour Club | Amber | 2 | Collector | Base |
| Tide Pool | Coral | 3 | Catch Coins (Overheat limit) | Base |
| Reef Watch | Coral | 3 | Thaw speed | Follow |
| Night Shift | Pine | 3 | Catch speed | Follow |
| Masked Bandits | Pine | 3 | Income | Base |
| Hearth Kin | Forge | 4 | Heat | Base |
| Skyfire | Forge | 3 | Heat | Follow |
| Glow Pool | Grotto | 4 | Catch speed | Follow |
| Mushroom Ring | Grotto | 3 | Collector | Base |
| Slide Squad | Polar | 3 | Catch Coins | Follow |
| Aurora Herd | Polar | 3 | Income | Base |
| Temple Keepers | Sanctuary | 4 | Income | Base |
| First Dawn | Sanctuary | 3 | Income | Follow |
| Owl Parliament | across | 3 | Thaw speed | Follow |
| Shell Club | across | 4 | Collector (Cooling) | Base |

## Code

- `src/server/PetMeta/Huddles.luau`: `place` per huddle (`Huddles.PLACES`), asserted at load.
- `src/shared/Logic/BonusLogic.luau`: `placeOf`, `placeSets` (followers; pets on active slots), `activeHuddles`
  by place, `baseKeep` (the copies that keep active base huddles), `countingTalents`; `showBest(..., keep)`.
- `src/shared/Logic/HuddleLogic.luau`: views carry `place`, `placed`, `canPlace`; `followPlan` refuses a base
  huddle ("place"); `basePlan` / `applyBase` (Put on base).
- `src/server/Systems/Bonuses.luau`: `HuddleBase` through Guard (1/s, burst 2, string <= 40); `Bonuses.base`;
  `Exhibit.setHuddleKeep(Bonuses.baseKeep)` so Show best keeps active base huddles.
- `src/shared/Logic/HuddlesLayout.luau`: `showAction`, `actionText`, `actionRemote`, `kindIcon`, `cardAbout`,
  `stateText` ("n/m on base"); the `kind` rect on rows and the card (`KIND_GAP` 6 px).
- `src/client/Controllers/HuddlesController.luau`: paw (`Kit.icons.Collection`) or house (`Kit.icons.Home`),
  the action per place; `HudController` toasts `UiText.huddleBaseReason`.
- `tools/sim`: catalogue reads `place`; `bonusState` counts base huddles from the pets on show;
  `metaOptions` splits `huddles` (follow) and `baseHuddles`; `showBestMeta` keeps and places base huddles.

## Offline evidence

- `node tools/rbx-check.mjs` PASS; `lune run tools/sim/run_specs.luau --dom ...` (Huddles, PetMeta, Heat and
  the specs around them) pass, the two offline-only failures (Exhibit.spec and Arc01 AC3 call `HttpService`,
  which lune does not emulate) are unchanged by this branch.
- `node --test tools/sim/` 37/37. `economy_sim --check`: with main's prices zone 8 moved 7.89 h → 8.94 h and
  comets 9.63 h (FAILED); after `economy_refit --match` main (zones 5-8, heaters 6-10) PASSED: free zone 7
  3.83 h, zone 8 8.05 h, comets zone 8 8.43 h; G4 wallet 5.42e15 under the 9.01e15 clamp. Huddles ever
  active in 200 free runs: Night Shift 194, Masked Bandits 199, Dig Crew 105, Pond Pals 56, Armour Club 39
  (main, all as followers: Masked Bandits 200, Temple Keepers 196, Tide Pool 183, Dig Crew 105, Pond Pals 42,
  Armour Club 12, Burrow Buddies 9, Night Shift 1). Tide Pool, Temple Keepers and Burrow Buddies never earn
  their base slots in the model; the freed follow slots go to Night Shift. Median bonus at 8 h: Income +0 %
  (main +25 %), Catch speed +30 % (main +5 %), Catch Coins +24 %, Collector +20 min, 2 active huddles.
- Not run: `tests/PetMetaEngine.spec` (HuddleBase through Guard, the Heat huddle on show) needs Studio Play.

## Studio checklist (phone 667 x 375 first, then 320 portrait, iPad, 1080p)

1. Run `tests/PetMetaEngine.spec` in Play: the HDL engine test expects the refusals
   `members,F:place,hidden,hidden,args,trade,hidden,hidden,rate,rate,rate`, Tide Pool on show after
   `HuddleBase`, Pond Pals following after `HuddleFollow`; the rev 90 Heat test expects Burrow Buddies to
   count on show and not while following.
2. QA-grant two Tide Pool members: the Synergies tab row shows two members and a "?", the house icon,
   "0/3 on base", no button. Grant the third: the card shows "Synergy unlocked!", the house icon beside the
   effect, "On while all of them are on your base." and Put on base.
3. Press Put on base with a full base (4 slots, one Epic talent pet, three plain pets): the three members
   take the plain pets' slots, the talent pet stays, the replaced pets are stored, the row reads "Active";
   nothing else moved. Repeat with only the talent pet and two members of Burrow Buddies on show: refused
   "No room on your base", nothing moves.
4. Press Show best: the Tide Pool members stay on show (it never breaks a base synergy).
5. Pond Pals (follow): paw icon, "1/2 following", Follow them works as before; Follow them never shows on
   a base synergy and Put on base never on a follow one.
6. Tab line atop the tab reads "A synergy works when all its pets follow you or are on base." on one line or
   wrapped inside the plate width; icon, state and button 12 px from each other, 48 px button, no overlap
   on every frame; screenshot each frame (visual review subagent, per the token rules).
7. Followers of a base synergy taken by Put on base leave the formation at once (the follower models).

## Open questions for the owner

- Put on base replaces the lowest earners on show (like the Base button) when no slot is free; it never
  replaces a counting talent or another active base synergy. Is that the wanted behaviour, or should it
  only use free slots?
- The split itself (table above): any synergy to move?
- A base synergy holds income slots that a follow synergy never holds, so in the model Tide Pool, Temple
  Keepers and Burrow Buddies are never worth placing and Masked Bandits is stored by mid-game (prices were
  refitted to keep the pacing). Should base synergies get a larger effect than follow ones so they stay
  worth a slot? Not changed without an owner decision.
