# SOC-02 notes: comet blocks

GAME_SPEC §11 Social and retention (comet blocks, server-wide announcement), R35 (comets obey the rare
rest), R20, R23, §12. Built offline by the Spawns agent on 2026-12-05 (branch
`worktree-agent-af0ff856d3ea35f82`, no Studio). Choices: `design/DECISIONS.md` "Spawns agent build".
Feature status is unchanged (the coordinator runs `game-plan`).

## What was built

- `Config/Comets`: every 240-360 s (from the last comet's end), retry 20 s, fade 180 s, class Large
  (else Medium, Small where a zone has no Large table).
- `Logic/CometLogic` (pure): the zones the players on the server have unlocked (chain order), a uniform
  pick, the class, `fades` (unclaimed and unreserved after 180 s), `nextIn`.
- `Ice.spawnComet(zone, cls)`: finds a place by the zone's rules at the class's largest size, then
  rolls the prize through `RareRest.roll` (rests, weather, species conditions) and spawns a shared
  block of kind `comet` (no owner, no slot, never refilled). Its prize source is `comet`.
- `Systems/Comets`: one comet at a time; `WorldFx "comet"` to every client on landing, claim (the
  crack) and fade; a reserved comet waits for its reservation to end; on the grant +1 `stats.comets`,
  `CometClaimed` (value tier; zone, rarity) and `Titles.check` (Stargazer at 1, Comet Chaser at 25).
  Coins pay as the economy source `Comet` (`Systems/Rewards`). QA `comet [zone]` and `rare ...`.
- `Titles.LIVE.comet = true`. Client `CometController`: one toast per announcement ("A comet landed
  in Coral Tide!", "<name> claimed the comet!", "The comet faded"); the block carries the beacon column
  (comet blue, or the rarity colour when Legendary or rarer).

## Studio checklist (coordinator)

Engine specs: `Soc02.spec` (AC1 engine: landing, one comet, announcement log, reserved wait, fade;
the grant hook), `Rar01.spec` "AC4 engine" (a comet obeys the rests).

1. Two players (Studio Test, 2 clients), one in Birch, one in Amber with Amber unlocked: QA `comet`.
   Both clients show the landing toast once; the column stands over the block in its zone.
2. One player traces the comet: the other is refused ("reserved"). Stop tracing: after 3 min from the
   landing it fades with the "The comet faded" toast. Land another and crack it: the claim toast for
   everyone, the catch pays (Studio `[analytics] economy source ... (Comet/...)`), Stargazer earned.
3. Phone 667x375: the toast is one line between the touch controls; nothing else on screen.

## Ready-to-paste evidence

- `--evidence "SOC-02-AC1=Soc02.spec unit (lune --dom, <commit>): zones are the union of the players' unlocked zones in chain order, picked uniformly; every zone has a comet class; fade after 180 s unclaimed, never while reserved or cracked; plain toast texts; Titles.LIVE.comet; engine and two-client playtest pending Studio"`
