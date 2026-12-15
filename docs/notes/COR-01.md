# COR-01 Core Ice shared event (spec rev 93)

Build round 2026-12-05, Co-thaw agent, worktree `agent-ab485d5f5da15d207`. Built offline (no Studio).
Rules: GAME_SPEC R12 as re-specified by rev 93, §4 CoreIce, R35 (Core Ice); decisions in
`design/DECISIONS.md` "spec revision 93". Shares the co-thaw melt model of ZON-07
(`docs/notes/ZON-07.md`).

## What was built

- `Logic/CoreIceLogic` (pure): the clock (`nextAt`: first at 120 s, then every 420 s), `fades` (180 s
  after the last progress), `coins` (max of 180 s of exhibit income and 200 x the best zone's base
  income x the coin multiplier; NaN-safe), `bestZone`, `pick` (rerolls a Legendary-or-rarer draw
  while the event's rare is closed), `shuffle`, `countdown`.
- `Systems/CoreIce`: spawns one square Core block at `HubLayout.CORE_CENTER` (biome `lobby`, Epic
  layout, every built style, Heat 0, no species shown) through `Ice.spawnBlock` + `Ice.openShared`;
  the 1 s step ends a cracked event, fades an unclaimed one and spawns on time; publishes Workspace
  `CoreIceLive` and `CoreIceNext` (server time); `CoreIce.reward` pays every contributor once in a
  random order (Coins source `CoreIce` sku `reward`, one sleepy Titan-table pet through
  `Rewards.release(prize, "instant")` with the reveal card, Coins only and a toast when the
  collection is full), `stats.coresJoined + 1`, `CoreIceRewarded`, title check `core`;
  `CoreIceJoined` once per player per event. QA: `QA:Invoke("coreIce", "spawn" | "state")`.
- `Systems/Ice`: a Core block has no reserver; every tracer has a cursor (`block.helpers`) and its
  own face; `Ice.needFor` waives Heat (Ember rate for the player's Heat against the starter zone's
  Core requirement); `crackShared` cracks it for nobody (the reward is CoreIce's); `Ice.crack` and
  `Ice.chargeAllowed` refuse it (no Thaw Charge).
- Client: `CoThawController` sets the HUD chip `coreIce` ("Core Ice" with "Now" or "m:ss") and the
  reward toasts; `IceController` names the block "Core Ice" and hides its rarity row.
- `Titles.LIVE.core = true` (Core Breaker earnable).
- Tests: `tests/CoThaw.spec.luau` (pure: contributors, the 25 % rule, a solo completion of a real
  Core layout, the clock, Coins floor, one rare per event), `tests/CoThawEngine.spec.luau` COR-01-AC1.

## Dependency

RAR-01 (Spawns agent) owns the lobby rest clocks. Call
`CoreIce.setLobbyRest({ resting = function(): boolean, spawned = function(tier: number) })` from its
module start; until then no rest closes a tier (only the one-rare-per-event cap applies).

Done in the build round integration (2026-12-05): the server init calls
`CoreIce.setLobbyRest(RareRest.lobbyRest())`; the hook now passes the set of resting tiers
(`resting(): { [tier id]: true }`, `spawned(rarity)`), so a reward roll falls to the Titan table's open
tiers per tier (`design/DECISIONS.md` "build round integration"). Studio: `QA rare state lobby`.

## Studio checklist (coordinator)

Engine spec: Clients and Servers, Local Server with 2 or 3 clients (the third is the watcher). Server
command bar: `require(game.ServerStorage.Tests.TestRunner).run(game.ServerStorage.Tests)`, read
`CoThawEngine.spec > COR-01-AC1 engine ...`. It spawns the Core block in front of the first allowed
player (stand on open ground) and removes any live one first.

By hand:

1. Play: the chip reads "Core Ice 1:59" counting down; at 2:00 the block appears in the hub crater
   (or `game.ServerStorage.QA:Invoke("coreIce", "spawn")`) and the chip reads "Now". The block sits on
   the crater ice (not floating, not sunk), square, the badge "Core Ice" without a rarity row.
2. Two players trace it from different faces at once; each sees the other's melt; a line the other
   just traced is held 2 s. `QA:Invoke("coreIce", "state")` lists each player's lines and length and
   `contributor`.
3. COR-01-AC2 solo: one player traces every line; on the crack the reveal card shows a pet (no chase)
   and the toast "Core Ice reward! +N"; `state` shows the reward. With a full collection: Coins only
   and the "Collection full, Coins only" toast.
4. A third player who only stands in focus without melting gets nothing.
5. Leave it 3 min without progress: it fades and the chip counts down to the next (7 min clock).
6. Desktop and a 667 x 375 phone: the chip fits the top strip (no overlap with Coins or Heat), the
   toasts stack readably, the crater block is reachable by tap focus from the crater rim.

## Evidence lines (offline ACs)

--evidence "COR-01-AC1=offline part, tests/CoThaw.spec (lune run tools/sim/run_specs.luau CoThaw.spec, passed 10/0): on a real Core Ice layout (IceLogic.layout epic/core/lobby) two players closing different lines are both contributors, each listed once by CoThawLogic.workers, a watcher and the canon are not; 25 % of the total line length counts, 24 % does not; engine part tests/CoThawEngine.spec COR-01-AC1 needs Studio multi-client"
--evidence "COR-01-AC2=offline part, tests/CoThaw.spec: one player traces every line of a real Core Ice layout through lock/replay/spread and completes it as a contributor; Studio playtest pending"
