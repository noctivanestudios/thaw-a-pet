# PLAYERS-16 notes (spec revision 112: 16 players per server)

Owner, 2026-12-05 (`design/owner-input/2026-12-05-16-players.md`): "І давай розширимо початкову зону до 16
гравців замість 10" (grow the starting area to 16 players instead of 10). Built offline in the worktree
branch `worktree-agent-a0d7abb2d9f650c06`; no Studio was used. Feature SRV-01 (todo): AC1-AC4 are
offline and pass, AC5 needs the Studio checklist below. Decisions and rejected options:
`design/DECISIONS.md` "spec revision 112". Spec: GAME_SPEC header paragraph "Revision 112", §0 Server,
R1, §4 Pets (Drawing budget), §4 Exhibit, §4 CoreIce, §7 Lobby, §9 step 2, §13 "Rev 112", §14.

## What changed

- `src/shared/HubLayout.luau`: `BASE_COUNT` 16, `LOBBY_MAX_Z` 170 -> 197. Pens 1-10 keep their rev 7
  places. Pens 11-16 stand in a south row, west to east at x -130, -78, -26, 26, 78, 130, centre z 155,
  facing north. Their kerbs are 12 studs from pens 5 and 10, the same gap as inside the columns, and
  their back walls are 24 studs from the south wall. The south promenade (`SouthWalk`) is centred on
  z 125, 36 wide, and runs from x -145 to 145. `CLAIM_ORDER` lists the pens by the flat distance from
  each pen's spawn to the gate, ties to the lower index.
- `world/Hub.luau`:
  - Six more awning colour pairs, plus an assert that there is one pair per base.
  - The `SouthWalk` slab is on layer 0, under the column walks and the main walk.
  - The main walk now ends on the promenade (it used to run to the south wall).
  - The decor scatter is centred on the lobby, with the south row blocked.
  - The south row is added to `nearStructure`.
  - The main walk's south lamps now run from z 68 to 92. The promenade gets four lamps on its north edge
    at x -91, -38, 44 and 89, and a bench by the third lamp.
  - The lamps are `Architectural = "path lamps"` and the pens `Architectural = "base"`. The decor stays
    organic.
- `Logic/ExhibitLogic.claimBase(owners, who, count, order?)` takes an optional order.
  `Systems/Exhibit.assign` passes `HubLayout.CLAIM_ORDER`.
- `Logic/IceSpawnLogic.slotsFor(n)` returns 30 slots, plus one per player above 10 in the zone, at most
  36. `Systems/Ice` counts the characters per zone at most once a second (`slotsIn`) and the refill loop
  fills those slots. When the crowd thins, an extra slot's block stays until it cracks and the slot is
  not refilled.
- `Logic/CrowdBudget` (new) holds the client draw caps:
  - Other players' followers: the nearest 20 are drawn full (10 with Low effects). The rest are
    silhouettes up to 45 drawn in all. The rest are not drawn: new lod "off" in `FollowerController`.
  - Exhibits: at most the 6 nearest pens, inside the old 130/170-stud band (`ExhibitController`).
- `tools/sim/crowd_sim.mjs` (new) models zone contention. Its tests are in
  `tools/sim/crowd_sim.test.mjs`.
- `tools/sim/economy_sim.mjs` now reports crowds of 1, 8, 16 and 20.
- Tests:
  - `tests/Players16.spec` (new)
  - `tests/CrowdBudget.spec` (new)
  - `World.spec`: 16 bases, plus SRV-01-AC2
  - `IceSpread.spec`: 36 blocks fit
  - `Exhibit.spec`: the joiner checks now follow the claim order
- Plan, restated for 16 players:
  - WLD-01
  - PSND-01-AC4
  - ANM-01-AC5
  - QLT-02-AC5
  - ECO-03-AC2
  - CAT-03-AC2 and CAT-04-AC3 (16 runners, under 0.1 ms per runner)
  - LAUNCH-02
  - LAUNCH-05

  Done features keep their 10-player wording as history.

## Numbers

Spawn to gate (flat distance in studs), in `CLAIM_ORDER`:

| Order | Pen(s) | Distance |
|---|---|---|
| 1-2 | 1, 6 | 154.8 |
| 3-4 | 2, 7 | 183.1 |
| 5-6 | 3, 8 | 220.2 |
| 7-8 | 4, 9 | 262.5 |
| 9-10 | 5, 10 | 307.7 |
| 11-12 | 13, 14 | 308.1 |
| 13-14 | 12, 15 | 316.8 |
| 15-16 | 11, 16 | 333.4 |

A server of up to 10 players uses exactly the rev 7 pens. Before this change, the 5th joiner got the
308-stud pen while a 155-stud pen was free. The farthest walk is 333 studs, about 21 s at speed 16.

`node tools/sim/crowd_sim.mjs --seeds 40 --check` puts every player in one zone, the worst case.
Block rates are per player per minute; the newcomer is one fresh player joining the crowd.

| Crowd | Slots | Heat Gun crowd | Mixed crowd | Newcomer first tap (median) |
|---|---|---|---|---|
| 10 players | 30 | 3.36 | 3.32 | 6.6 s |
| 16 players, no extra slots | 30 | 3.12 | — | 5.7 s |
| 16 players | 36 | 3.30 (98 %) | 3.26 (98 %) | 5.4 s |
| 20 players | 36 | 94 % of the 10-player rate | — | 5.6 s |

The 10-player rates are for 10 players on rev 106's 30 slots. Gates: at least 95 % of that rate, and a
newcomer's first tap no more than 1 s later. Both PASS.

Reported, not gated: a party of fresh players who all join at once heads for the same nearest block.
The median first tap is 14.6 s at 10 players and 19.5 s at 16, and at 16 some get no tap in 2 minutes
(owner question 2 in DECISIONS).

`node tools/sim/economy_sim.mjs --check` -> check PASSED. Its crowd report (ECO-03-AC2, not gated) shows
the share of players with a first Legendary-or-rarer catch within 8 h:

| Players | 1 | 8 | 10 | 12 | 16 | 20 |
|---|---|---|---|---|---|---|
| Share | 75 % | 56 % | 51 % (rev 106 report) | 44 % (rev 106 report) | 35 % | 29 % |

The R35 rare rest is per zone of a server, so more players share it (owner question 3 in DECISIONS).
`docs/ECONOMY_SIM.md` is generated and still shows the rev 106 crowds (1, 6, 10, 12); regenerate it with
`--md docs/ECONOMY_SIM.md` at merge.

Draw caps compared with the 10-player worst case:

| | Others' followers in range | Full | Silhouettes | Pens with exhibits built |
|---|---|---|---|---|
| 10 players (rev 60/61) | at most 45 | 20 (10 with Low effects) | 25 (35 with Low effects) | 6 within the band |
| 16 players | up to 75 | 20 (10 with Low effects) | 25 (35 with Low effects) | up to 12 within the band, capped at 6 |

So a 10-player server draws exactly as before. Server costs at 16 are restated in GAME_SPEC §13 "Rev 112".

## Studio checklist (coordinator; dev place only)

0. **Server size (dev place only).** `Players.MaxPlayers` can only be set through the place's settings
   ([Players.MaxPlayers](https://create.roblox.com/docs/reference/engine/classes/Players#MaxPlayers):
   "only be set through a specific place's settings on the Creator Dashboard"). Set it in one of two
   places. Labels may differ slightly between Studio builds.
   - **Creator Dashboard:** Creations, then the **dev/test experience**, then Places, then the dev place,
     then its server settings. Set **Server Size** (Max Players) to **16** and save.
   - **Studio, with the dev place open:** Home, then Game Settings, then Places. Open the dev place's
     menu, choose Edit, set **Max Players** to **16** and save.

   Do not touch the production experience; publishing and production settings need the owner. Read it
   back in a server running on Roblox (Team Test or a private dev server):
   `print(game:GetService("Players").MaxPlayers)` must print 16. A Studio Local Server reports Studio's
   test settings, not the place's.
1. Sync the branch with Rojo and let `World.ensure` rebuild. The world signature changes: 16 bases and
   the new walks. Check `Workspace.World.Hub:GetAttribute("LintFails") == 0`.
2. **Screenshots from fixed cameras** (the beautify loop). Use `Camera.CFrame = CFrame.lookAt(eye,
   target)` and judge them in an opus/high visual-review subagent. Take a 10-pen "before" set from the
   same cameras on main if one is not in `Sandbox/` already.

   | # | View | Eye | Target |
   |---|---|---|---|
   | C1 | hub spawn, player eye | (0, 8, 62) | (0, 6, 160) |
   | C2 | overview from over the gate | (0, 170, -235) | (0, 0, 60) |
   | C3 | south row, elevated | (0, 70, 40) | (0, 0, 150) |
   | C4 | south-west corner (pens 5 and 11) | (-100, 10, 92) | (-170, 4, 150) |
   | C5 | south-east corner (pens 10 and 16) | (100, 10, 92) | (170, 4, 150) |
   | C6 | promenade, west to east | (-140, 7, 115) | (140, 5, 120) |
   | C7 | pen 13 spawn (the 11th joiner's view) | (-26, 8, 137) | (0, 6, -170) |
   | C8 | behind the south row (back walls, flags, edge trees) | (60, 30, 192) | (0, 0, 120) |

   Spec rev 142 moved pens 11 and 16 to the columns' south ends (the south row holds 12-15): C4 and C5
   now show the column's fifth and sixth pens; `docs/notes/HUB-PENS.md` has the rev 142 views.

   Look for:
   - nothing clipping, floating or sunk
   - no lamp or bench in a pen's mouth
   - the promenade reads as one walk joined to both column walks and the main walk
   - each of the 16 awning colours reads as its own
   - no row-like decor in the south strip and corners
   - flags behind the south row clear of the south wall
3. **SpatialAudit** on `Workspace.World.Hub`. Use the game copy `world/SpatialAudit.luau`:
   `SA.report(workspace.World.Hub, { cell = 40 })`. Expect floating = 0 and sunk = 0, as offline (World.spec
   "decor is grounded"). Review any clipping, rows or mirrors in the south half.
4. **Local Server**, with as many clients as the machine runs (Test, then Clients and Servers; at least
   4, ideally 8). Let the clients join one after another and check:
   - Each client's `BaseIndex` follows `CLAIM_ORDER`: 1, 6, 2, 7, 3, 8, 4, 9 for 8 clients.
   - Each client sees its nameplate and the YOUR PEN label.
   - The spawn faces the gate.
   - The walk to zone 1 works.
   - Close one client and start another: the freed pen is reused.
   - No console errors.

   A south pen is only handed out to the 11th joiner and later. To preview one with fewer clients, run on
   the server `Players.<name>:SetAttribute("BaseIndex", 13)`. That is a client-side preview of the Home
   trail and the YOUR PEN label only; ownership does not move, so rejoin afterwards. Then check that the
   Home trail reaches pen 13's front on the promenade.
5. Optional load pass toward LAUNCH-02 (with bots if available):
   - `FollowerController.budget()` shows full ≤ 20 and full + silhouettes ≤ 45 among other players'
     followers.
   - At most 6 pens' exhibits are built from the plaza.
   - Fill one zone with 11 or more characters: the zone's live block count rises above 30 within about
     1 s, and never above 36.

## Evidence lines (ready to paste once the coordinator runs `game-plan done`)

- SRV-01-AC1: `lune run tools/sim/run_specs.luau Players16.spec` -> 6/6 ok: pens 1-10 at rev 7, kerb gaps
  >= 12, spawns face the gate, CLAIM_ORDER sorted with pens 1-10 first (155-308) and the max 333 (<= 335),
  claimBase in order with reuse.
- SRV-01-AC2: `lune run tools/sim/run_specs.luau --dom World.spec PlacementLint.spec Players16.spec` -> all
  ok: 16 Base models, keep-out kerbs, hub lint 0, SpatialAudit floating/sunk 0, no coplanar overlaps,
  SRV-01-AC2 (south pens complete, 16 distinct colours, promenade overlaps MainWalk/Walk-1/Walk1 at other
  heights, south spawns on it).
- SRV-01-AC3: `Players16.spec` slotsFor 30/30/31/36/36; `IceSpread.spec` "SRV-01-AC3 ... 36 blocks fit"
  ok in 8 layouts with 16 players on the path; `node tools/sim/crowd_sim.mjs --seeds 40 --check` -> check
  PASSED (geared 3.30 vs 3.36, mixed 3.26 vs 3.32 blocks/player-min, newcomer 5.44 vs 6.59 s);
  `node --test tools/sim/crowd_sim.test.mjs` 5/5.
- SRV-01-AC4: `lune run tools/sim/run_specs.luau CrowdBudget.spec` -> 4/4 ok (followers 20+25 / 10+35 at
  75 in range, a 10-player crowd unchanged; exhibits at most 6, band 130/170 with the 10-stud keep, the
  16-pen hub never builds more than the 10-pen hub's worst case of 6 on an 8-stud grid).
- SRV-01-AC5: pending the Studio checklist above.
