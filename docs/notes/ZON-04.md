# ZON-04 notes: Night and Aurora species (code and unit tests; one Ice hook and Studio checks pending)

Spec rev 39 (R25, R33), plan `spec_revision` 71. Choices: `design/DECISIONS.md` "ZON-03 and ZON-04
build". Feature status is unchanged (the coordinator runs `game-plan`). Built offline.

## What exists now

- `Config/Pets.CONDITIONS` (end of the file): Pine Bat, Night Moth, Moon Owl, Midnight Puma
  `{ time = "night" }`; Aurora Reindeer, Starlight Moth `{ weather = { "aurora" } }`; copied onto
  each species' `conditions`. Nightveil Kitsune has none.
- `Logic/SpeciesConditions` (pure): `context(now, epoch, weather)` (night = `DayNightLogic.phase >=
  DayNightData.DAY`, the clock's 18:00-06:30 part), `live()` (server time, Workspace `DayEpoch` and
  `Weather`), `holds`, `allowed`, `fitTier`, `apply(roll, biomeId, classId, rng, ctx)` and
  `rollClass`. `apply` keeps P0's roll when its species holds; else it re-picks uniformly among the
  eligible species of the same tier (one extra `rng:NextInteger`), else the nearest tier that has
  one (tie: the more common). With all conditions holding it is draw-for-draw `IceLogic.rollClass`.
- Embers (`AlbumLogic.emberPool`, `IceLogic.fixed`) do not go through `apply`: conditions are waived.
- A block keeps its prize: the roll is made once when Ice fills the block and stored on it; dawn or
  a weather change reads nothing back.
- Client `NightEyesController` (order 56): runners (tag `PetRunner`) get Neon `Eye` parts in
  `#D6FF6A` from half dark (`SpeciesConditions.darkness >= 0.5`), originals restored at dawn; the 3
  nearest runners also get a PointLight (range 6) unless Low effects is on. Uses
  `CatchController.modelOf` only, so CatchController needs no change.

## Hook for the P0 agent (Systems/Ice is theirs; not edited here)

`Systems/Ice.luau`, the fill draw (currently line 365), one line plus a require:

```lua
local SpeciesConditions = require(ReplicatedStorage.Shared.Logic.SpeciesConditions)
return SpeciesConditions.apply(IceLogic.rollClass(biomeId, cls, serverRng, os.time()), biomeId, cls, serverRng, SpeciesConditions.live())
```

Until it lands, night and Aurora species can spawn at any time (the old behaviour).

## Bestiary

The existing lines stay: "Spawns at night only" and "Spawns only in Aurora Night"
(`UiText.bestiary.nightOnly` / `weatherOnly`, research level 3). AC3 quotes "Night only" and "Aurora
Night only"; the meaning is the same and the strings belong to the Bestiary agent, so the coordinator
decides whether to shorten them.

## Evidence (offline)

- `lune run tools/sim/run_specs.luau Catalog.spec`: 5 passed (AC1: exactly the six, four night and
  two Aurora Night; every tier of every zone keeps an unconditioned species; Kitsune none).
- `Conditions.spec`: 6 passed (AC2: 10000 Pine rolls per class by day and at night, 10000 Polar in
  Clear Skies, Snowfall and Aurora Night; no night species by day, night roll identical to
  `IceLogic.rollClass` and within +/-15 % of its share; Aurora species only in Aurora Night;
  in-tier replacement and the nearest-tier fallback on a fixture; no context empties a tier; a
  fixed roll and Embers of the four night and two Aurora species at any time; the eye switch).
- `node tools/rbx-check.mjs`: PASS.

## Studio checklist (coordinator, after the Ice hook)

1. `QA:Invoke("time", 12)`, Pine: `blocks("pine")` lists no Pine Bat, Night Moth, Moon Owl or
   Midnight Puma among new blocks; `time 23`: they appear among refills. A night block's species
   is unchanged after `time 12`.
2. `weather aurora 600` in Polar: Aurora Reindeer / Starlight Moth can appear; `weather clear`:
   none among new blocks; an existing aurora block keeps its prize.
3. AC3: `time 23` in Pine, Low effects off then on; `catchNear(uid, "pine_bat")` and chase it on
   desktop and Galaxy A06: eyes glow, PointLight on the near runners only with Low effects off,
   `NightEyesController.debugState()` (client) shows `glowing = true`, `lit`, `lights`. `time 12`:
   eyes back to normal. Screenshots in a visual-review subagent.
4. Bestiary at research level 3 for Pine Bat and Aurora Reindeer: the condition line shows.

## Ready-to-paste evidence

- `--evidence "ZON-04-AC1=Catalog.spec 5 passed (lune, <commit>): six conditioned species (4 night, 2 Aurora Night), every zone tier keeps an unconditioned species, Kitsune none, all obtainable"`
- `--evidence "ZON-04-AC2=Conditions.spec 6 passed (lune, <commit>): 10000 Pine day/night and Polar clear/aurora rolls; no night species by day, night shares within 15 %, Aurora only in Aurora Night; prize fixed at fill; Embers any time; Ice hook <commit>"`
- `--evidence "ZON-04-AC3=Studio <commit>, Pine at night, Low effects on/off, desktop + Galaxy A06: runner eyes glow, chase readable (screenshots <paths>); Bestiary condition lines at research 3"`
