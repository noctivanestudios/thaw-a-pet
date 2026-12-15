# ZON-07 Co-thaw and the Grotto glow (spec rev 93)

Build round 2026-12-05, Co-thaw agent, worktree `agent-ab485d5f5da15d207`. Built offline (no Studio).
Rules: GAME_SPEC R31 as re-specified by rev 93; decisions in `design/DECISIONS.md` "spec revision 93".

## What was built

- `Logic/CoThawLogic` (pure): eligibility (`cothaw` mechanic in `Config/Biomes`: grotto, polar,
  sanctum; Titan or Core; shared zone blocks only), `joinRefusal` (`helpers` when the reserver turned
  Helpers off or 2 help already), the share (one `TraceLogic.State` per participant, `spread` copies
  advanced lines into the others, `lock` holds a line 2 s for its last advancer, work per player:
  length melted and lines closed), `fullLine`, `contributor`, `glow`.
- `Logic/TraceLogic`: an optional `blocked` set on a state (nil outside co-thaw). `nearest` skips
  blocked lines, their pending warm-up is dropped, Twin Beam skips them. Solo paths are unchanged
  (trace_sim green).
- `Systems/Ice` (reservation model and hooks only): `Cursor` per helper (`block.helpers`), the block's
  `share`, attributes `CoThaw`, `HelperIds` (",id,id,") and `HelperNames`; `TraceBegin` on a block
  another player holds goes to `beginShared` (reach, Heat, sight, face, `joinRefusal`); `TraceUpdate`
  replays on the sender's cursor with `lock`/`spread`; completion cracks for the reserver;
  `Ice.chargeAllowed` refuses Thaw Charge (`helpers`, `reserved`) and `Ice.crack(..., bound)` checks
  it; helpers drop on leave, on `releaseFor`, after 8 s without a report, and when the reservation
  resets; hooks `Ice.onShareCracked`, `Ice.onJoined`.
- `Systems/CoThaw`: the helper reward (`Wallet.add(helper, catch reward x coin mult, "Catch", "help")`,
  `stats.helped + 1`, `CoThawHelped`, title check, toast) once per block, only with a closed line.
- Setting `helpers` (Template default on, Migrate repair, Settings `TOGGLE_KEYS`, SettingsController
  toggle "Helpers on my blocks"); refusal text `UiText.reason.helpers`.
- Client: `BeamController.enter` lets a player enter focus on a co-thaw or Core block someone else
  holds and takes the reserver's face; `BeamController.helping`; the beam's ready gate accepts a
  helper. `IceController` badge: "Titan: A + B, C" (reserver then helpers), refreshed on
  `HelperNames`. `Controllers/CoThawController`: the Grotto glow (PointLight in the ice model,
  rarity colour, faint up to Rare, bright from Epic, within 160 studs; Low effects: Epic and above,
  at most 12 nearest) and the reward toast.
- `Titles.LIVE.cothaw = true`; analytics `CoThawHelped` in the allowlist.
- Tests: `tests/CoThaw.spec.luau` (pure, 10 tests), `tests/CoThawEngine.spec.luau` (multiplayer).

## Hooks other owners need

- Overdrive (`Purchases.useCharge`): call `Ice.chargeAllowed(player, block)` before spending a charge
  for a clean refusal (Ice.crack refuses a bound crack anyway, after the charge path started).
- Trade `thawing()` checks: a helper is not `reservedBy`; check `block.helpers[player]` too if a
  helper must count as thawing. Done in the build round integration: `Trade.thawing` reads
  `Ice.inFocus` (a helper or Core Ice tracer counts as thawing; DECISIONS "build round integration").
- ZON-09 rite seams: done in the integration, `Ice.relightRite` on join and leave.

## Studio checklist (coordinator)

Engine specs: Test tab, Clients and Servers, Local Server with 3 clients (a 4th checks the third
helper refusal). In the server's command bar:
`require(game.ServerStorage.Tests.TestRunner).run(game.ServerStorage.Tests)` and read
`CoThawEngine.spec > ZON-07-AC1 engine ...`. It spawns its own Grotto Titan block in front of the
first allowed player, so stand on open flat ground. Solo Play skips it.

By hand (two clients, both in Grotto with Heat for a Titan: server command bar
`game.ServerStorage.QA:Invoke("unlockAll", uid)` and `QA:Invoke("set", uid, "heater", 12)` per player):

1. A starts a Grotto Titan. B walks up and starts it: B enters focus on A's face; the ring reads
   "Titan: A + B" for everyone. With A's Settings "Helpers on my blocks" off, a new helper gets the
   toast "No room to help on this block."
2. B traces the line A is on: nothing melts for B for 2 s. B traces another line: both see it melt.
3. B tries Thaw Charge: refused. The block cracks: the pet runs from A only; B gets "+Coins" once.
4. Desktop and a 667 x 375 phone: the ring text fits (no clipping with two helper names), the toast
   does not cover the beam controls, focus enter works by tap.
5. ZON-07-AC3 glow: Grotto at night and day, Low effects off then on: blocks glow in the rarity
   colour (faint up to Rare, bright from Epic); with Low effects only Epic+ and at most 12
   (`require(game.StarterPlayer.StarterPlayerScripts.Client.Controllers.CoThawController).lit()` in
   the client's command bar); the chip still shows the rarity word and icon. Screenshots on desktop
   and the 667 x 375 phone. Brightness and range are placeholders (`CoThawController.LOOK`).

## Evidence lines (offline ACs)

--evidence "ZON-07-AC2=tests/CoThaw.spec (lune run tools/sim/run_specs.luau CoThaw.spec, passed 10/0): every class x every zone x shared/personal, only Titan and Core shared blocks in grotto/polar/sanctum take helpers; joinRefusal: Helpers off or 2 helpers -> helpers, a re-entering helper keeps its place, non-co-thaw -> reserved; Template settings.helpers default true; Warm Hands earned at 25 helped (not 24), Helping Hand at 1. Reach, sight and Heat use the reserver's canTrace path (Ice.beginShared); the engine spec checks the heat refusal"
--evidence "ZON-07-AC1=offline part, tests/CoThaw.spec: a line another player advanced < 2 s ago melts nothing (free after 2 s), per-player seconds per spot (2x need melts half), helpers close their own lines and a closed layer moves everyone on, the closer is credited; engine part tests/CoThawEngine.spec ZON-07-AC1 needs Studio multi-client"
