# WTH-02 notes: weather effects on the server

GAME_SPEC R22 (with R14, R2, R25), built offline by the Spawns agent on 2026-12-05 (branch
`worktree-agent-af0ff856d3ea35f82`, no Studio). Choices: `design/DECISIONS.md` "Spawns agent build".
Feature status is unchanged (the coordinator runs `game-plan`).

## What was built

`Systems/Weather.effects()` (the current weather's `WeatherLogic.effects`) now has four readers:

- **Respawn (Snowfall 4.5 s):** `Ice.respawnSeconds(cls)` = the weather's `respawnSeconds` or
  `Ice.RESPAWN` (6 s); Core Ice keeps `CORE_RESPAWN`. A zone slot's wait is counted from the crack
  (`respawnAt` set at the crack, a refill `task.delay`ed to it); before, the cracked block's 2.5 s
  linger ran first, so a slot refilled 8.5-9.5 s after its crack.
- **Thaw speed (Warm Front 1.15, Blizzard 0.9):** one line in `Ice.speedFor`:
  `math.min(Economy.SPEED_CAP, EconomyLogic.speedFactor(perks) * Weather.effects().thawSpeed)`. The
  sync snapshot's `speed` (BeamController's prediction) is now that value through a Sync provider,
  and every client is marked dirty when the weather changes.
- **Catch Coins (Blizzard 1.4):** `Rewards.coinsFor`:
  `math.min(Economy.COIN_MULT_CAP, coinMult * catchCoins)`, then the talents' catch Coins as before.
- **Variant chance (Aurora Night 2):** `IceLogic.rollVariant(rng, chanceMult?)` multiplies the
  Frost, Golden and Crystal chances; still one draw, so the roll stream is unchanged. Shared rolls
  pass the weather through `RareRest.roll` (`IceLogic.rollClass` option `variantChance`). Embers,
  QA and re-frozen blocks keep their own rolls.
- `Systems/Weather` requires QA lazily inside `start` (Ice, which QA requires, now requires Weather).

Economy model (`tools/sim/economy_model.mjs`): the weather cycle read from `Config/WeatherData`
(`readWeather`, own seeded stream, Clear first, 600 s slots on the day clock, never twice, Aurora
only in night slots). A thaw runs at its start's weather, a catch pays in its weather, a prize rolls
its variant in its weather; Snowfall changes nothing there (a cracked slot rerolls at once). Every
report column plays in it; `{ weather: false }` turns it off. Report line "Weather (R22, WTH-02)".

## Studio checklist (coordinator)

Engine specs: `Wth02.spec` (AC1, AC2, AC3 engine tests; they set the weather and restore it).
Engine suites that assert exact coins or thaw times can now vary with a random weather: run
`QA:Invoke("weather", "clear", 3600)` first.

1. Play with one player; run `Wth02.spec`. AC1 cracks a Starter Small block with `Ice.crack(...,
   "instant")` twice (Snowfall, Clear) and times the slot's refill (needs a free collection slot).
2. `weather warmFront 600`, trace a Birch Medium block on desktop: the beam keeps pace with the
   server (no rubber-banding of the melt); `weather blizzard 600`: catch toast Coins ×1.4.
3. `weather aurora 600` at night (`time 23`): refills show more Frost/Golden/Crystal tints; switch to
   `clear`: blocks keep their tint.
4. Phone 667x375: nothing changed in the UI; the weather toast and HUD chip as before.

## Ready-to-paste evidence

- `--evidence "WTH-02-AC2=Wth02.spec unit (lune --dom, <commit>): IceLogic.thaw seconds per spot base, base/1.15, base/0.9 within 5 %; x40 cap holds with Double Heat x Heat Rush and a x100 modifier in every weather; Blizzard coin multiplier min(6, x1.4) (1.4 free, 6 at the cap); engine test pending Studio"`
- `--evidence "WTH-02-AC4=economy_sim --check PASSED with the R22 weather cycle in every column (<commit>); node --test tools/sim/economy_model.test.mjs 28 passed incl. the cycle (Clear first, 600 s, never twice, Aurora only at night) and per-catch weather pay"`
- `--evidence "WTH-02-AC5=Wth02.spec fixture (lune --dom, <commit>): a night-only and a Blizzard-only Birch Common over 10,000 prizes per class: 0 by day in Clear, night share within 15 % of the conditioned odds, Blizzard-only only in Blizzard; a night roll keeps its prize after dawn; no Blizzard-only species in the catalogue (DECISIONS)"`
