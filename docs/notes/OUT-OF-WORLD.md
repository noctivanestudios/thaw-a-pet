# OUT-OF-WORLD notes (spec revision 141: the walled world is a server-side limit)

Owner question, 2026-12-08: "Чи є невидимі обмеження, щоб гравець не міг потрапити в закриті зони чи за
межі мапи будь-якими читерськими способами?" (are there invisible limits so a player cannot get into
locked zones or off the map by any cheating means?). Security fix agent, branch `fix/out-of-world` from
`integration-9`, offline (no Studio). Decisions: `design/DECISIONS.md` "spec revision 141". Spec: GAME_SPEC
header "Revision 141", R13, §4 Zones.

## Before

- Invisible boundary walls (world/Bounds, up to 200 studs) and frost barrier Seals stop honest players and
  most physics tricks. They are client-simulated collisions: noclip and fly exploits pass through them.
- The server's 1 Hz presence check (Systems/Zones, R13) returned a player found in a **locked zone**
  (X/Z box, any height) to their last safe spot. That part was already exploit-proof.
- The gap: every point outside the eight zone boxes counted as allowed (the lobby, the gate passages, but
  also everything past the walls, high above the map and under the ground). An exploiter could leave the
  walled world and stay there.

## What changed

- `src/shared/Logic/WorldLimits.luau` (new, pure): the world as 17 boxes, built from the same shared
  data as the walls (Biomes, HubLayout):
  - the lobby to its wall faces: X -200..200, Z -173..197;
  - each zone to its wall faces: X origin +-120, Z from the exit face to the entry face (the zone's
    440-stud footprint + 3 at both ends);
  - the gate passage through each border wall: the 36-stud gate width (X -18..18 on the chain's axis),
    Z across the 18-stud wall between the two faces, up to the boundary lid (GATE_TOP 25).
  - Heights: FLOOR -20 (the ground's top is 0 everywhere; a root lower has fallen through it) to CEILING
    210 (the boundary walls' top 200 + 10) in the areas, GATE_TOP 25 in the passages.
  - SLACK 4: a root may stand 4 studs past a wall face or a passage side (a player pressed against a
    wall is 1.5 studs inside the face: the boundary wall's inner face is 0.5 in front of it).
  - `inWorld(pos)`, `boxAt(pos)` (box id or nil), O(17) per call, NaN-safe.
- `world/Bounds.luau`: `Bounds.hub()` / `Bounds.zone()` take their wall faces from `WorldLimits.hubRect()`
  / `zoneRect()`, and `TOP`, `GATE_TOP`, `GATE_HALF`, `ZONE_WALL_THICK` from WorldLimits. Same numbers as
  before: the built world does not change (the build stays deterministic, same lint).
- `Logic/ZoneLogic`:
  - `inWorld(pos)` and `OUTSIDE_GRACE = 1.5`.
  - `safe(pos)` also requires inWorld: a spot above the ceiling (a flyer over the lobby) never becomes the
    last safe spot.
  - `presence(pos, zones, last, home, outside?)` returns a third value, the reason. A locked zone returns
    at once ("zone", as before, any height). Outside the world, it returns once `outside >= OUTSIDE_GRACE`
    ("outside"). Before that the player is left alone and the last safe spot is kept.
- `Systems/Movement`: `movedAt(player)` is the os.clock() of the last server move. Every server move goes
  through `Movement.reset`: spawn, respawn, R13/R21 returns, QA teleport, `zoneMove`, `secretGo`.
- `Systems/Zones.checkPresence`: keeps `outSince[player]`. It is the first check that saw the player
  outside, moved forward to `Movement.movedAt` when a server move came later, and cleared when the
  player is inside or returned. It passes the time out to `presence` and returns through
  `Movement.returnTo(player, target, "outside")`. No Notify or toast (the locked-zone toast text would be
  wrong). It prints `[zones] returned <name> from outside the world at <pos> (<s> s out)`.
  `Zones.state` / QA `zoneState` add `inWorld`, `outsideFor` and `lastReturnWhy`.

Timing: the check runs every second, so a player who leaves the world is back 2 to 3 s later: first
seen out 0-1 s after leaving, then returned on the first check at least 1.5 s after that.

Not changed: the R21 movement check (`Movement.allowedAt` still uses the zone rule only), prices,
analytics (no event existed for R13 returns; none was added), the client.

## Why a grace, and why 1.5 s

No mechanic pushes a player through a wall. There is no knockback, launch or ragdoll, and the server
sets velocity only in `Movement.returnTo` (to zero). Polar slick sheets slide inside a zone against
collidable walls. The top running jump (64 studs/s) is 35-39 studs long but never higher than 7.2. The
grace absorbs a physics hiccup, e.g. a character squeezed into a wall body, with SLACK on top. It never
counts from before a server move, so a spawn or a QA teleport can never be returned by its own move.

## Checks (offline)

See `design/PROGRESS.md` "spec rev 141" for the pass counts of this run.

Numbers from a one-off probe on the built world (`--dom`, not committed):

- 137 walkway parts, 19 secret anchors, 1,705 landmark parts.
- The closest secret is 16 studs inside its walls (the hub's snow friend). The closest landmark part
  centre is 49 inside (Amber's scaffold).
- Only one walkway comes near a wall: the Sanctuary's `Path5`, whose world box reaches 1.8 studs past
  the end wall's face. Its top-face corners pass with SLACK.
- The highest collidable top inside the walls is 102.7, the crystal on the lobby gate's frost spire.
  Plus a root and a jump that is 113, against the walls' top of 200 and CEILING 210.

- `tests/WorldLimits.spec.luau` (pure, 6 tests), covering:
  - the boxes: the lobby, the zones and the passages tile the chain exactly, the passages are 36 wide
    and 18 deep, and the gate line is inside;
  - inside: the lobby centre, spawn pad, centre spawn, tower, crater, zone 1 gate, all 16 pens (spawn,
    corners, 14 pedestals), every zone's arrival, centre, corners, ember pit, barrier front, prompt and
    gate point, and every passage (middle, both sides, a jump up, a walk through every stud);
  - outside: past every wall, inside a border wall beside a gate, over a gate above the lid, beyond the
    last zone, on the outer snow, above the ceiling, under the floor, NaN, far away;
  - presence: the grace, the last safe spot, home, the reasons, a locked zone at any height, a passage
    that is never a return target;
  - every return target is safe.
- `tests/World.spec.luau` (built world, `--dom` or Studio), 3 new tests:
  - the boundary walls stand on the WorldLimits rects (faces, gate edges, lid undersides);
  - every walkway part's top (paths, gate floors, plazas, crater court, observatory walk, Forge rails),
    the lobby spawn pad, all 19 secret anchors (each in its own area's box) and every landmark part
    (the walk-in observatory, the Forge yard and mine) is inside;
  - the highest collidable top inside the walls + root + a jump stays below the walls' top, and nothing
    to stand on is below FLOOR.
- `tests/Zones.spec.luau`: an engine test (Play) teleports an anchored player past Birch's east wall and
  expects the 1 Hz loop to return them to Birch at >= 1.5 s and <= 3.1 s, with `lastReturnWhy`
  "outside".

## Studio checklist (not run: offline agent)

Play (Server + 1 client), dev data. On the server (`execute_luau`):
`local QA = require(game.ServerScriptService.Server.Systems.QA)`,
`local P = game.Players:GetPlayers()[1]`, `local root = P.Character.HumanoidRootPart`.

1. **Unit and engine specs.** Run the suite with the player in Play. `WorldLimits.spec` and the World
   spec's three "R13 rev 141" tests must pass. In `Zones.spec`, "R13 rev 141 server: a player teleported
   past a wall is back after the grace, within 3 s" must pass.
2. **Teleport outside a wall, hovering (fly hack).** Unlock only Birch. Run `QA.run("zoneMove", -1,
   "birch")`, wait 2 s, then `root.Anchored = true`,
   `QA.run("teleport", P.UserId, 170, 10, -414)` (past Birch's east wall). Poll
   `QA.run("zoneState", P.UserId)` every 0.2 s. Expect: `inWorld == false` and `outsideFor` counting
   up, then within ~2.5 s (2 to 3 s) the character is back at the Birch spot with `lastReturnWhy ==
   "outside"`. The server log reads `[zones] returned ... from outside the world`. No toast on the
   client. Then set `root.Anchored = false`.
3. **Teleport outside, falling.** The same without anchoring. There is no collidable ground past the
   walls, so the character falls. It is returned (or, if it reaches the destroy height first, respawns
   at its pen). Either way it ends inside the world, with no error in the output.
4. **Fly above the map.** Anchor the root and teleport to (0, 260, 40) over the lobby. It is returned
   within 3 s. At (0, 150, 40), under the ceiling, it is left alone (`inWorld == true`).
5. **Under the ground.** Anchor the root and teleport to (0, -40, 40). It is returned within 3 s.
6. **No false returns.** Unanchored, with every zone unlocked (`unlockAll`), walk at the top Speed:
   - from a pen through the lobby to the zone 1 gate, then through every gate passage to the Sanctuary
     (along each zone's path and through each passage);
   - along both lobby side walls, the south wall and each zone's side walls, pressed against them;
   - round the observatory, inside it and up to its gallery deck, and through the Forge yard to the mine;
   - to two secret spots (`secretGo`).
   `lastReturnAgo` must not change (no return), and `zoneState.inWorld` must stay true at every sampled
   point. Jump against walls and on the slick sheets in Polar.
7. **Locked zone unchanged.** With only Birch unlocked, `QA.run("zoneMove", -1, "amber")`. The player is
   back in under 2 s with `lastReturnWhy == "zone"` and the locked-zone toast.
