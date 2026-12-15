# ZON-01 notes (phase 1: code and unit tests, no Studio)

> **Spec revision 17 (2026-12-04, owner): no Zones buttons.** The rail's Zones button, the Zones panel
> (cards, Unlock button, "Show the way") and `GuideController.showZone` are removed. Zones unlock only
> through the barrier prompt below (same `requestUnlock`, same server path). Steps here that open the
> Zones panel, press "Show the way" or call `ZonesQA` `open` / `buttons` or `GuideQA` `zone` no longer
> apply; `ZonesQA` keeps `card`, `unlock`, `barrier` and `prompt`, `GuideQA` keeps `home`, `stop`,
> `state`. ZON-01-AC1 now checks the barrier prompt and the Home guide only.

Branch `zon-01` (from `main` 0e0c8de). Feature status in `design/features.json` is unchanged (the lead
runs `game-plan.mjs`).

## What exists

- `src/shared/Logic/ZoneLogic.luau` (pure): areas (`areaAt`, `inLobby`, `allowed`, `safe`), the R13
  presence decision (`presence`), unlock rules (`conditions`, `check`, `request`), Zones cards
  (`card`), guide geometry (`gateZ`, `gatePoint`, `chainIndex`, `route`, `penTarget`, `zoneTarget`,
  `arrived`).
- `src/server/Systems/Zones.luau`: `ZoneAction` handler (Guard, 1/s burst 2), the 1 Hz presence loop,
  QA commands `zone`, `zoneMove`, `setZone`, `zoneState`.
- `src/server/Systems/Movement.luau`: `areaAt` delegates to ZoneLogic; new `returnTo(player, pos, why)`
  (the only server move after spawning, used by R13 and R21) and `onReturned(fn)`.
- `src/shared/Config/Biomes.luau`: optional `requires` per zone (extra unlock conditions; none set).
- `src/shared/Config/UiText.luau`: `UiText.zones`, reasons `order` and `no travel`.
- `src/client/Controllers/ZonesController.luau` (order 26): the Zones panel (registered with
  `HudController.registerPanel`, opened by the existing rail button; HudController not edited), the
  barrier prompts and the per-player melt.
- `src/client/Controllers/GuideController.luau` (order 27): Home and "Show the way" trails.
- `tests/Zones.spec.luau`: 7 unit tests + 3 engine tests (skip without Play).

## Decisions (not in the spec)

1. **One action.** `ZoneAction("unlock", zoneId)` is the only accepted request. `"travel"` gets its own
   reason `no travel` (toast: "No teleports here: walk there. Tap Show the way."); another string ->
   `option`; a non-string action, a zone id that is not a 1..24 character string, or any extra
   argument -> `args` (quiet). Already unlocked -> `stale` (quiet).
2. **Unlock order** is checked through `Logic/UnlockLogic`: the previous zone (`zone`), then the zone's
   `requires` (empty), then the price (`coins`, from EconomyData). Reason codes `order`,
   `not enough coins`, `stale`. Any zone after the next one is refused as `order`.
3. **Server path:** request check -> character present -> R21 `Movement.check` (`moved`, quiet) ->
   `Wallet.spend(price, "Zone", zoneId)` -> `profile.zones[id] = true` -> `Sync.markDirty` ->
   `Analytics.custom("ZoneUnlocked", index, {zoneId})` + funnel `SecondZone` (index >= 2) -> Notify
   `zone`. No yield between the spend and the unlock.
4. **Presence (R13).** Every second, for every player: a position in a zone they have not unlocked is
   sent back to the last safe spot sampled by this loop (the lobby or an unlocked zone). Border
   passages are allowed but never a return target, so nobody is put back into the pocket behind a
   seal. With no safe sample (or the sampled zone was locked again by QA) the player goes to their pen
   spawn, else the lobby centre. The spec says "last allowed zone"; the lobby counts as one.
5. **One server move.** `Movement.returnTo` is used by R13 and the R21 three-failure return. It keeps the
   facing, stops the motion, resets the movement track and calls `onReturned` listeners. No remote
   reaches it.
6. **Barriers per player (client).** For a zone the player has unlocked, the client sets the Seal's
   `CanCollide = false`, fades the Ice parts to transparency 1 (1.2 s tween on a live unlock, instant on
   join and stream-in) and changes the gate sign's price line to "Unlocked". Other players keep the
   server state (solid seal, ice, price). Locking a zone again (QA `setZone false`) restores all three.
   Streaming: the FrostBarrier/FrostBarrierSeal tags and `DescendantAdded` re-apply the state to parts
   that stream in.
7. **Prompt (client).** It is created by ZonesController on an Attachment in the Seal, 3 studs out on
   the open side and 5 up. Settings: hold 0.5 s, 16 studs, no line of sight, disabled once open. A
   client prompt can be per player, and the world builder does not change (World.ensure reuses an
   existing world with the same part signature, so a builder edit would not reach a saved place).
   Triggered and the card's Unlock button call the same `requestUnlock`. It runs the same
   `ZoneLogic.check` locally, toasts the refusal (with "Need N more"), otherwise fires the remote.
   The server re-checks everything.
8. **Zones panel.** One card per zone in chain order:
   - left: a number badge rimmed in the zone's ice colour;
   - middle: name (22), line ("Unlocked" / "Unlock for 1,500 Coins" / "Unlock Amber Quarry first"),
     family, and "Need N more" in coin colour;
   - right: Unlock (coin + price, 156x48, green or grey) above "Show the way" (156x48), 12 px apart.
   Zones further down the chain show no buttons. "Show the way" closes the panel so the trail is visible.
9. **Guides (client, cosmetic).** Spec rev 26 (owner 2026-12-04: the straight strip "is done
   crookedly", it ran through a rock wall base and climbed the rock face) replaced the gate-to-gate
   strip:
   - Route: a walkable path from `PathfindingService` computed on the client (agent radius 3,
     height 5; walking only first, the goal pulled back 6 then 12 studs when it stands inside a
     block; a jumping agent only when nothing can be walked), from the floor under the player to
     the farthest point of the walkable chain (`ZoneLogic.route`: gates, then the target) within
     300 studs (the client only sees streamed-in parts), the gates beyond lowered to the floor
     (`source` "path" when it reaches the target, else "partial"). Renewed when the player strays
     more than 8 studs or the drawn window nears the end of its path or probed part
     (`Logic/GuideLogic.needsRoute`), never on a timer. No path: the gate route lowered to the floor
     (`source` "gates"), renewed every 3 s with a path search after a 5 s back-off.
     `Logic/GuideLogic.build` merges near points, splits segments to <= 4 studs and smooths corners
     (two Chaikin passes, < 1 stud off the path).
   - Look: gold Neon chevrons (two thin arms, 3.3 studs wide) every 4 studs, lying on the floor:
     raycast probes every 2 studs along the first 140 studs, aligned to the slope; a probe counts only
     with a walkable normal (slope <= ~44 degrees) at the route's floor height (median offset +-0.9),
     and a chevron lies only between two probes whose height difference matches their slopes
     (within 0.25 studs: never across a step, a walk's edge or a pen floor). Chevrons face along
     the route over 2 studs centred on them. Only the next 52 studs are drawn; the
     chevrons drift forward at 2.5 studs/s with a brightness wave, fade in 3-9 studs in front of the
     player and out towards the window's end and the route's end. A gold light pillar and two ground
     ripples mark the target. Parts are made once per trail; per frame only CFrames (BulkMoveTo) and
     changed transparencies are written.
   The arrival is checked every 0.2 s. Home toggles (a second press removes the trail), a different
   guide replaces the current one, and the trail hides while the player's own runner is out.
   Targets:
   - Home: the pen spawn (within 10 studs, or anywhere inside the pen + 2 studs). Without a pen: the
     lobby centre.
   - An unlocked zone: its arrival point (within 12 studs, or anywhere inside the zone).
   - The next locked zone: a spot 10 studs in front of its barrier (within 8 studs). Every arrival point
     is inside the prompt's 16-stud reach (unit-tested).
   Arrival toasts "You're here!"; pressing while already there toasts "You're already here."

## Spec gaps and hooks for other owners

- **R5 (Ice owner).** "Being moved by a server correction (R13/R21) releases the reservation": Systems/Ice
  does not do this yet, and Ice was not edited here. Hook, in `Ice.start`:
  `Movement.onReturned(function(player) <release player's reservation and reset its progress> end)`.
  It fires after every `returnTo` (why = "zone" or "movement").
- **Return target wording.** "Returned to the last allowed zone": implemented as the last safe sample
  (lobby or unlocked zone), else the pen. A player who never stood in a safe spot since joining (only
  possible via QA) goes to their pen.
- **Gate sign** text changes client-side only. The world builder still writes the price for everyone;
  this is correct for players who have not unlocked.
- **Engine tests need Play.** The two-player parts of AC1 (melt only for P1, P2 blocked, the trails)
  have no automated test. They are the Studio steps below.

## Studio phase (exact steps)

QA calls run on the server: `local QA = game.ServerStorage.QA` and then `QA:Invoke(name, userId, ...)`.
Test players in a local server have negative UserIds (-1, -2). Client hooks (Studio only) are in
`Players.LocalPlayer.PlayerScripts`: `ZonesQA:Invoke(cmd, zoneId)` and `GuideQA:Invoke(cmd, zoneId?)`.

Geometry for the checks:

| Point | Coordinates |
|---|---|
| Lobby gate | Z = -182 |
| Birch | Z -194 .. -634 |
| Amber barrier line | Z = -646 |
| Amber unlock prompt | (0, 5, -643) |
| Amber barrier guide target | (0, 3, -636) |
| Amber arrival point | (0, 3, -678) |
| Lobby plaza point for AC1 | (0, 3, 40) |

0. **Tests.** Run `rojo serve`.
   - In Edit, run `require(game.ServerStorage.Tests.TestRunner).run(game.ServerStorage.Tests)`.
     Expected: Zones.spec 7 pass, 3 skip.
   - In Play (server, one player), run the same command. Expected: all 10 Zones.spec tests pass.
1. **AC2 (a).** Play, one player standing in Birch (`QA:Invoke("zoneMove", -1, "birch")`, wait 1 s).
   Run each call below; every one must return `ok=false` with the listed reason and `moved < 0.5`.

   | Call | Expected reason |
   |---|---|
   | `QA:Invoke("zone", -1, "travel", "amber")` | `no travel` |
   | `QA:Invoke("zone", -1, "unlock", "coral")` | `order` |
   | `QA:Invoke("zone", -1, 5, "amber")` | `args` |
   | `QA:Invoke("zone", -1, "unlock", "amber", "x")` | `args` |
   | `QA:Invoke("zone", -1, "unlock", "lava")` | `option` |

   `QA:Invoke("zoneState", -1).area` stays `"birch"`.

   The QA command calls the handler directly, so it shows no toasts. To check the real remote path,
   fire the remote from the client, 1.5 s apart (rate limit 1/s, burst 2):
   - `game.ReplicatedStorage.Remotes.ZoneAction:FireServer("travel", "amber")`;
   - then `"unlock", "coral"`, then `5, "amber"`.

   Expected:
   - the server output prints `ActionRejected ZoneAction no travel` and then `... order`;
   - the client shows the matching toasts;
   - `args` is quiet (no toast, no print);
   - the character does not move.
2. **AC2 (b).**
   - Run `QA:Invoke("setZone", -1, "amber", false)`. Stand in Birch for at least 1 s.
   - Run `QA:Invoke("zoneMove", -1, "amber")`, then poll `QA:Invoke("zoneState", -1)` every 0.2 s.
   - Expected within 2 s:
     - `area == "birch"`, `lastReturnFrom == "amber"`;
     - the output line `[zones] returned <name> from locked zone amber`;
     - the toast "That zone is locked. Unlock it at its frost barrier."
3. **AC1, two players** (Test > Local Server with 2 players, or robloxstudio-qa
   `multiplayer_playtest`).

   **Setup.** Lock Amber for both players and give P1 the price:
   - `QA:Invoke("setZone", -1, "amber", false)`
   - `QA:Invoke("setZone", -2, "amber", false)`
   - `QA:Invoke("setCoins", -1, 1500)`

   **Before the unlock.** P1 walks to the Amber barrier, or uses Zones > Amber > "Show the way". The
   trail ends near (0, 3, -636) with the toast "You're here!". On both clients,
   `ZonesQA:Invoke("barrier", "amber")` returns:
   - `collide=true`;
   - `prompt.enabled=true`, `prompt.object="Amber Quarry: 1,500 Coins"`;
   - `sign="Unlock: 1,500 Coins"`.
   Take a screenshot of the prompt.

   **Unlock (P1).** Hold the prompt (E, or the touch button), or run `ZonesQA:Invoke("prompt", "amber")`.
   - Server output: `[zones] <P1> unlocked amber for 1500`. The Coins pill reads 0.
   - P1 sees the toast "Amber Quarry unlocked! Walk on in."
   - P1 `ZonesQA:Invoke("barrier", "amber")`: `collide=false`, `sheetTransparency=1`,
     `prompt.enabled=false`, `sign="Unlocked"`.
   - P2 sees the same call unchanged: `collide=true`, sheet about 0.12, prompt enabled, the price on
     the sign.
   - Take a screenshot from each client: melted for P1, intact for P2.

   **Walk through.** P1 walks to (0, 3, -678): `zoneState(-1).area == "amber"` and no
   `lastReturnFrom` in the next 3 s. P2 walks at the same gate: P2's Z never passes -644 (the seal),
   and `zoneState(-2).area` stays `"birch"` or nil.

   **Guides.**
   - P1 walks back to the lobby plaza (0, 3, 40). Note the root position. Press Home.
     `GuideQA:Invoke("state")` has key `home`, `source == "path"`, a route that ends within a few
     studs of P1's pen spawn (on the floor), `arrows > 0` and `probesOk` close to `probes`.
     The root position is unchanged (< 0.5 studs). Take a screenshot of the trail. Press Home again:
     `state` is nil.
   - Open Zones and press "Show the way" on the Amber card. `state.key == "zone:amber"` and the route
     is `[(0,3,-182), (0,3,-646), (0,3,-678)]`. The position is unchanged. Press again: nil.
   - **Arrival (checked separately).**
     - Press Home and walk to the pen. `state` becomes nil once inside the pen box, with the toast
       "You're here!".
     - Press "Show the way" on Amber and walk into Amber. The trail is removed on entering.
4. **Look and devices.** Open the Zones panel on the device check (Galaxy A06, iPhone 17 Pro, iPad 10th).
   - Cards fit and scroll; names may wrap to two lines on phones.
   - `ZonesQA:Invoke("buttons")` lists Unlock/Show-the-way rectangles. All are 48 px tall (at least
     44), with a 12 px gap.
   - Nothing overlaps the Coins pill, the rail or the jump button.
   - Take screenshots of the trail from the player's eye and from above: chevrons readable on snow and
     on the lobby floor, flat on the ground, going round the gate spires, rocks and props, never on a
     prop or a wall face (rev 26).
