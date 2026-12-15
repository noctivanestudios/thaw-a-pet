# HTR-01 notes (phase 1: code and unit tests, no Studio)

Branch `htr-01`, rebased on `main` a06ee97 (ZON-01 merge). Feature status in `design/features.json` is
unchanged (the lead runs `game-plan.mjs`). Scope: HTR-01 (twelve visible heater tools), two UPG-01
follow-ups (A: one R14 thaw number on client and server; B: the beam starts at the held heater's tip
in its colour), the owner's "laser works with a delay" report, and Codex checkpoint 2 finding 4 (an
expired re-frozen block stayed traceable for up to 1 s).

## What exists

- `src/shared/HeaterModels.luau`: twelve data recipes and one `build`. The API is unchanged
  (`recipes`, `recipe(tier)`, `build(tier, container, origin?, anchored?) -> Handle`), so
  `Systems/HeaterTool` (held Tool) and `UpgradesController` (ViewportFrame preview) use the new models
  without edits. New: the `BeamCore` attribute and a PointLight at the mouth.
- `src/shared/Logic/BeamLogic.luau` (pure, reads Instances): `heldHeater`, `source` (beam origin,
  colours, width), `frame` (draw / advance per frame), `heatOnEnter`.
- `src/client/Controllers/BeamController.luau`: beam from `Handle.Tip` in the heater's colours, the
  laser-delay fixes, BeamQA commands `beam` and `heat`, and `rate` / `heating` in `state`.
- `src/shared/Logic/EconomyLogic.luau`: `speedFactor`, `thawTimeAt`, `thawTime`, `traceRate`.
- `src/shared/Logic/IceLogic.luau`: `work`, `spotHold(spot, rate)`, `rateFromAttributes`.
- `src/server/Systems/Ice.luau`: `Ice.rateFor`, `Ice.speedFor` (R14 speed factor), `Ice.expired`;
  blocks store `work`. `src/server/Systems/Sync.luau`: snapshot `speed` = the same factor.
- Tests: `tests/Heaters.spec.luau` (3 unit + 1 engine), `tests/Beam.spec.luau` (4 unit),
  `tests/Thaw.spec.luau` (3 unit + 1 engine), `tests/CatchEngine.spec.luau` (expiry path extended),
  `tests/Upgrades.spec.luau` (AC3 data test: new signature, <= 60 parts), `tests/Arc01.spec.luau`
  (the modifier test compares against the legacy speed explicitly).

## Decisions (not in the spec)

### Follow-up A: one thaw number (R14)

1. **Trace rate = work / R14 time.** A block's work is the sum of its seam lengths and hot-spot holds
   (`IceLogic.work`, face units). The R14 time is
   `class seconds x (needed heat / heater heat)^0.6 / speed`, at least 0.6 s
   (`EconomyLogic.thawTimeAt`). The rate is `work / time` (`EconomyLogic.traceRate`).
   - The server uses it in `Ice.rateFor`, which feeds `TraceLogic.accept` (R4 tolerance unchanged:
     `rate x elapsed x 1.25 + 0.15`).
   - The client uses it in `BeamController` through `IceLogic.rateFromAttributes`. It reads the
     block's replicated attributes and the snapshot's `heater` and `speed`.
   - The snapshot `speed` is `EconomyLogic.speedFactor(beam, perks)`, the same function as
     `Ice.speedFor`: Beam level x boosts, capped at x40.
2. **R14 decides the time; R3 decides the gesture.** Every block of a class takes the class seconds
   at exactly the needed heat, in every zone, as in `tools/sim/economy_sim.mjs`. The R3 seam length
   per rarity (Common 3.0 ... Divine 10.0) only changes how far the finger travels, not how long it
   takes. The alternative was a fixed rate per unit, where a Divine block would take 3.3x longer than
   a Common one of the same class. It was rejected: the economy, the sim and UPG-01-AC1 are
   balanced on R14 per class.
3. **ICE-03-AC1 is unchanged.** A Birch common starter (seam 3.0, Small, needed heat 1) at the Pocket
   Heater with Beam 0 has rate 1.0, the same number the ICE-03 playtest measured. The Thaw.spec
   simulation (60 fps advance with the beam 0.3 ahead, 15 Hz accept, seeds 1..40) finishes in about
   3.0 s, inside 2-4 s.
4. **Stronger heaters feel stronger.**
   - The Heat Gun on a zone 1 Small block is 3^0.6 = 1.93x faster (the rev 1 curve gave 1.18x).
   - Birch Small times by tier: 3.0 s, 1.55 s, 0.75 s, then the 0.6 s floor from tier 4.
5. **Biome `rules.thickness` is no longer applied to thaw.** R14 already scales zones through the
   needed heat. Applying both would double-count. The field stays for the ARC-01 fixture tests
   (`EconomyLogic.thawSpeed` / `thawSeconds` are marked legacy).
6. **Hot spots are inside the R14 time.** A spot's `hold` is in work units; the hold in seconds is
   `max(0.25, hold / rate)` (`IceLogic.spotHold`, same on both sides). Rev 31 removed hot spots and
   added their hold work to the rarity's seam length, so the R14 time is unchanged.
7. **Re-frozen blocks (R19, x2)** apply their factor outside the x40 speed cap, then the 0.6 s
   floor: `traceRate(..., factor)`.

### HTR-01: twelve heaters

8. **A visible ladder.** Each tier is bigger (bounding volume), has more parts, and moves up in
   materials: plastic, then metal, then glass orbs, then ivory and gold. Each has a signature piece.
   Numbers from the local build (`measure` in Heaters.spec):

   | Tier | Heater | Body / nozzle / signature | Parts | Bounding box (studs) | Beam | Core |
   |---|---|---|---|---|---|---|
   | 1 | Pocket Heater | box, stub, dial | 9 | 0.51 x 1.27 x 0.91 | #FF9A3C | #FFD27A |
   | 2 | Heat Gun | cylinder, stepped cone, ribs, trigger guard | 12 | 0.55 x 1.29 x 1.45 | #FF3B2F | #FFB59A |
   | 3 | Thermal Blaster | box, barrel, top fuel can, sight | 16 | 0.68 x 1.51 x 1.69 | #FFE01F | #FFF6B8 |
   | 4 | Flame Lance | long copper cylinder, fork, coils, stock | 17 | 0.55 x 1.23 x 2.88 | #2E9BFF | #D6ECFF |
   | 5 | Magma Cannon | slate cylinder, flared bell, lava vents | 20 | 0.79 x 1.68 x 2.08 | #FF1F7A | #FF9A3C |
   | 6 | Plasma Reactor | glass orb with core, ring emitter, 5 coils, pods | 22 | 1.52 x 1.87 x 2.01 | #9B4DFF | #E6D1FF |
   | 7 | Star Furnace | brass box, chimney, twin canisters, star points | 25 | 1.42 x 2.11 x 2.13 | #29E8FF | #FFFFFF |
   | 8 | Comet Torch | cylinder, cone, side boosters, comet tail | 30 | 1.34 x 1.81 x 3.37 | #3DFF6E | #E3FFE9 |
   | 9 | Nova Lance | white lance, trident, stock, star fan | 32 | 1.45 x 1.91 x 3.47 | #FF45E0 | #FFE3F8 |
   | 10 | Solar Forge | forge box, triple barrel, solar wings | 33 | 2.67 x 1.86 x 2.58 | #B6FF2E | #FFF7B0 |
   | 11 | Aurora Engine | big glass orb, two glowing orbits, pods | 37 | 1.98 x 2.42 x 2.72 | #00FFC8 | #C9B8FF |
   | 12 | Divine Sun | ivory capsule, gold bell, rayed sun with halo | 50 | 1.64 x 2.89 x 3.13 | #FFF1B8 | #FFFFFF |

   The box includes the 0.85-stud grip.
9. **Beam colours.** The minimum pairwise CIE76 distance is 38.0 (tiers 8/10). The test floor is 30.
   The Pocket Heater keeps the pre-HTR-01 beam (#FF9A3C / #FFD27A), so tier 1 looks the same as
   before.
10. **Budgets.**
    - Parts per heater: <= 60 (max 50).
    - Ball parts: at most 3.
    - No part extends more than 4.5 studs.
    - One PointLight (Range 3.4..7.8, Brightness 1, no shadows).
    - Every part is CanCollide / CanQuery / CanTouch false, CastShadow false, Massless, and welded to
      the Handle.
    - Triangles were not measured; parts are blocks and cylinders apart from the balls. See Studio
      step 6.
11. **Grip and arm.** The grip is the same 0.3 x 0.85 x 0.4 Handle at the origin for every tier. Its
    nozzle points along -Z and the Tip is the frontmost point (tested).
    - 2026-12-04 (owner screenshot: the navy grip and the fingers poked through each other in patches).
      The Handle is now a 0.2 invisible weld root. What shows:
      - a slim GripPost (0.16 x 0.2) from inside the fist up into the body or the orb's mount;
      - a pistol grip below the fist, raked 12 degrees (GripLow 0.28 x 0.5 x 0.36, trim GripCap);
      - the trigger guard in front of the fingers (a post down from the body, a bar back under the fist).
    - The Trigger is gone. Fin rings are 0.04 proud of the body (was 5 % of its height). The orb's Mount
      starts at 0.4.
    - `HeaterModels.FIST` (grip space, x ±0.3, y -0.34..0.3, z -0.48..0.3): only the post reaches into
      it (tests/Heaters.spec). Tip, body and beam origin are unchanged.
    - Checked in Play with side and front close-ups for tiers 1 and 6, on the default R15 (blocky) body
      and on the owner's mesh avatar: `C:/Noctivane/Sandbox/thaw-a-pet/heater-grip/`.
    - Second pass, same day. The owner's front-left view read "box on a stick": GripLow and its cream cap
      hung a hand-length below the fist, and the post showed between the body and the fingers. Now:
      - a Frame under the body comes down to the fingers' top (`FRAME_Y` 0.23). It is the body's colour
        on box bodies and a metal block on round ones. On orbs, the Mount comes down to the same height.
      - Below the fist only a short GripButt shows (0.26 x 0.14 x 0.3, accent colour, raked 12 degrees),
        about 0.2 studs. The GripCap is gone.
      - `FIST` top is 0.21, the fingers' top in front of the post. Heaters.spec checks two things:
        nothing shows more than 0.25 below the fist, and over the fist the lowest part ends at most 0.05
        above its top.
      - Close-ups (owner avatar, front-left, side and front, tiers 1 and 6):
        `C:/Noctivane/Sandbox/thaw-a-pet/heater-grip/v2/`.
    - Third pass, same day. From the front-left the navy grip still showed 0.4-0.5 studs below the lowest
      finger, and the tier 6 guard hung under the fist like a bracket. Now:
      - The owner's RightHand was measured in grip space (precise collision raycasts). Round the post
        the fist's underside is -0.34..-0.372, the sides -0.28..-0.33, the curled fingertips in front
        -0.07..-0.12. `FIST` bottom -0.34 is that underside (the test pins it to the range).
      - The GripPost ends in a level accent GripButt (cap 0.05). Only `STUB` 0.08 shows below `FIST`,
        so 0.05-0.08 below the owner's fingers. The rake is gone.
      - The guard (guard tiers) is a post down from the body in front of the fingers and a short bar at
        `GUARD.y` 0.02 back to the index finger. No guard part goes below `FIST` bottom + 0.2.
      - Studio showed a second cause: at spawn the engine often welded the Tool with C0 (0, -0.2, 0),
        not the hand's RightGripAttachment (0.117, -0.059, -0.002). That put the hand 0.12 studs
        sideways and 0.14 back, the post at the fist's edge and the guard in front of the fingers.
        `HeaterTool.seat` sets the weld's C0 to the attachment, and a watcher re-seats new or moved grip
        welds (at most 5 times per weld). Five respawns plus an unequip: all seated on the server; the
        client read the same C0.
      - The full Studio suite showed a respawn bug in `HeaterTool`. The old character's heater fired
        Unequipped, and the handler moved it into the new character. There the two heaters unequipped
        each other until the re-entrancy limit, and one stayed in the Backpack. Now only a Backpack
        heater is re-equipped, and `equip` removes a stray second heater. Heaters.spec checks two
        things: an unequipped heater comes back seated, and a heater outside the Backpack stays out.
      - Close-ups (owner avatar, fresh spawn, front-left, side and front, tiers 1 and 6):
        `C:/Noctivane/Sandbox/thaw-a-pet/heater-grip/v3/`.
    - Fourth pass, 2026-12-04 (owner: still a box on the fist, five complaints). The slim post was
      hidden in a solid closed-fist mesh; from the owner's raised palm-side view (owner-image17) the
      fist looked empty. Now the handle is a real one the fist swallows, in the body's colour: a raked
      back strap (18 degrees) from the frame into the thumb web, a straight panel through the fist
      (side faces clear of the finger surfaces, `FINGERS`) that shows as a strip between fingertips
      and palm, and a raked end 0.12 under the fist with an accent butt plate (`GRIP`, `STUB`). The
      frame is as wide as the handle and covers its top; the guard is a square ring of the frame's
      colour in front of the knuckles with a thin trigger at its back (`GUARD`). Tier pass: ribs end
      at the body's bottom, side tanks and orb pods ride higher, the aurora orbits cross in an X
      clear of the fist and the mount, wide boxes ride higher on a full-length frame, the orb mount reaches into the shell, sight
      lenses are glass. `OWNER_VIEW` + a raycast spec keep the fingers visible on every tier.
      Judged by blind opus reviewers over three rounds plus a tier sweep and two checks:
      `C:/Noctivane/Sandbox/thaw-a-pet/session-2026-12-04/heater-hold/` (round1-3, tiers, final,
      final2, final3).
      Open after the last check: tier 11 (aurora orb) still FAILs (the orbit X rises over the back
      like a visor, pods and mount make the orb read as a dark housing; it needs an orb-forward
      receiver redesign); tier 10's lower deck reads as a riser and tier 7's side tank sits close
      above the knuckles (medium); tier 3's tank glow may read as a lamp (medium).
    - Parts behind the body sit above the forearm line: the stock rests on it, the star fan only
      fans upward, and the comet tail rises.
    - Round bodies have a mount block, so the orb sits on the grip.
12. **Offline previews.** I checked silhouettes with an offline ray-cast of the recipe parts: a
    3/4 view and a side view, with an arm proxy. These are sanity checks only, not Studio
    captures. HTR-01-AC1 needs the Studio captures below.

### Follow-up B: beam origin and colour

13. `BeamLogic.source(character)`: the held heater is a character child Tool with a numeric
    `HeaterTier`. A Tool in the Backpack does not count.
    - It gives `Handle.Tip` as `Beam.Attachment0`.
    - The beam end colour is `BeamColor`. The start colour is `BeamCore`; without one, `BeamColor`
      lifted 55% towards white.
    - The width is x(1 + 0.06 x (tier - 1)): the Divine Sun is x1.66.
    - Fallbacks: no heater or a missing Tip means the hand attachment (the old behaviour). A
      `BeamColor` that is not a Color3 means the default colours.
14. The look (colour sequence, widths, glow, light) is re-applied only when the held heater changes.
    The per-frame cost is one `GetChildren` on the character.
15. The tool is hidden locally in Thaw focus (`hideCharacter` sets LocalTransparencyModifier on every
    character descendant, the Tool included). The beam still starts at the hidden tip; the PointLight
    stays lit.

### Laser delay (owner report)

16. **Causes found and fixed.**
    - A press that entered Thaw focus did not heat; a second press was needed. Now the press that
      enters focus heats while it is held (mouse, F, R2, A); a release still stops it. A touch tap
      that enters focus never heats (`BeamLogic.heatOnEnter`); the finger is on the block, and the
      70 px rule applies to the next hold.
    - The beam was drawn only after the server confirmed the reservation (one round trip). It is now
      drawn from the first frame of heating. Heads advance and progress is sent only after
      confirmation (`BeamLogic.frame`).
17. **Other per-frame latency checked, nothing changed.**
    - No smoothing or lerp: the beam end is set every RenderStepped frame in `step`.
    - The seam paint is quantised: a segment turns HOT when the head passes its midpoint. Segments
      are about 0.6-0.75 face units, which is up to about 0.6 s per step at rate 1.
    - The head stalls when the pointer is more than AHEAD 0.6 + tolerance ahead (TraceLogic rule,
      unchanged).
    - `hideCharacter(true)` walks all character descendants every focus frame. That is a CPU cost,
      not latency.
18. **Proposal, not implemented.** These would make the stall and the quantised paint read as
    progress rather than delay:
    - a small glowing ember at the head, moved every frame;
    - a faint ghost line from the head to about 0.6 units ahead, showing where to aim.

    Both are client cosmetics with no rule change.

### Heat lag (owner report 2026-12-04: "thaws as if at 6 fps, and with a delay")

- **Cause 1, choppiness: the seam paint was quantised.** `paintHeads` recoloured whole crack
  segments: HOT when the head passed a segment's midpoint, Neon at its end. The head itself moved
  every frame. A Lune simulation of the real `TraceLogic` on a 5-segment Common seam (60 fps, beam
  0.3 ahead) gives 9 visible paint changes per trace: 3.0 per second at rate 1 (Pocket Heater) and
  5.9 per second at rate 1.93 (Heat Gun). That is the "6 fps" the owner saw.
- **Cause 2, delay: heads waited for the reservation round trip.** Heads advanced only after
  `ReservedBy` replicated back (82 ms in the Studio run above, one RTT plus frames live). Then the
  first segment needed half its length before any colour changed. The first visible heat came
  250 ms after the press with an 82 ms confirmation, and 383 ms with a 200 ms one.
- **Fix 1, frame-rate heat (client only).** `drawCracks` builds everything once on enter.
  - Per crack segment there is a hidden Neon overlay. `paintSeam` sizes it to the exact head
    every frame the head moves, and only touches overlays whose length changed.
  - An ember (Neon ball, `BeamLogic.DEFAULT_CORE`) sits on the active seam's head and pulses. Before
    any heat it marks where tracing starts; it jumps to the next seam's start when one finishes.
  - Each hot spot has a fill disc that grows with held / needed. It turns warm white when done
    (the server's `held >= need - 0.05`). (Hot spots removed in rev 31.)
  - No Instance is created per frame. `exit` destroys the `ThawFocus` model with all of it.
- **Fix 2, local advance before confirmation.** `BeamLogic.frame` now returns (draw, advance,
  send). The beam and the local heads start on the first heating frame. Sends still wait for
  `confirmed`, so the server rules are unchanged (`TraceLogic.accept`, `Ice.onUpdate`).
  - Why the server accepts it: `Ice.onBegin` starts each seam's allowance when it handles
    TraceBegin, one up-trip after the client sent it. The first report makes the same trip, so the
    trips cancel. Only the difference is uncovered: jitter between the two packets and the server
    frame phase.
  - `BeamLogic.traceDt` covers that difference. The local heads start `BEGIN_GRACE` = 50 ms after
    the TraceBegin send, and the first frame never counts time from before the press.
  - Simulation (rates 1-20, 30/60/144 fps, 0-200 ms latency, 0-20 ms begin jitter, two server
    phases): 0 of 1440 runs had a refused report. Without the grace, 16 of 1440 did.
  - Margin: TraceBegin may arrive 193 ms (rate 1), 68 ms (rate 5) or 47 ms (rate 20) later than
    the updates before the first report is refused. A refusal is quiet: `traceSync` resets the
    heads, as for any other report.
  - `tests/Beam.spec.luau` "heat lag" runs this model on `IceLogic` seams. Its negative control
    (grace 0) fails with 20 refused reports.
- **Refused begin.** A `reject` notice for TraceBegin while unconfirmed now ends focus at once. The
  local progress that was never sent does not linger until the 1.5 s timeout.
- **Per-frame cost in `step`, fixed.**
  - `hideCharacter` walked `GetDescendants` every frame. The parts and decals are now cached and
    refreshed on `DescendantAdded` / `DescendantRemoving`.
  - `BeamLogic.source` ran `GetChildren` and allocated a table every frame. It is cached with the
    same invalidation.
  - `paintHeads` wrote Color and Material on every segment every frame. It now writes only what
    changed.
  - Left as is: `GetGamepadState` (one array per frame, gamepad only) and Vector2 temporaries.
- **Rules unchanged, for the owner.** These are TraceLogic rules and design numbers, not lag:
  - Resting the beam on the head (or behind it) creeps at 0.6 x rate. The ember invites aiming at
    the head, which would give 5 s instead of 3 s on a Common Small at the Pocket Heater. If
    playtests show that, raising the creep to 1.0 is a client-only change: the server cap stays
    rate x 1.25.
  - A beam more than AHEAD 0.6 + tolerance ahead of the head stalls it (ICE-02-AC1). The ember
    now shows where the heat is.
  - Re-entering a block you still hold starts the local heads at 0 while the server keeps its
    heads. Reports below the server's are ignored until the local head passes them.

### Expired re-frozen blocks (Codex checkpoint 2, finding 4)

19. `Ice.expired(block)` is `os.clock() >= block.expires`. `canTrace` (begin), progress updates and
    `Ice.crack` return `stale` (the quiet reason a vanished block already used) as soon as it is true.
    The 1 s sweep only cleans up. CatchEngine.spec covers begin, update and crack after expiry; the
    prize and the collection are unchanged.

## Spec gaps and hooks for other owners

- §13 says "beam replication 10 Hz unreliable", but the beam is local only. Other players see the
  held heater, not the beam. This is unchanged from UPG-01. Replicating it needs a remote plus a
  per-viewer Beam (a later feature).
- CoreIce (heat waived) is not built. With needed heat 0, `traceRate` gives the 0.6 s floor.
  CoreIce should pass its own time when it exists.
- A weather or event thaw modifier (WTH-02) must go through Perks / StatLogic and `Sync.markDirty`.
  Otherwise the client's snapshot `speed` and the server's `Ice.speedFor` drift apart, and the server
  refuses progress (R4).
- `Biomes.rules.thickness` is dead for thaw. A spec revision could remove it with the ARC-01 legacy
  helpers.
- §7 style ("massive square forms") suits the bodies. The prongs, spikes, rays and halo are thin
  (0.06-0.1 studs). If the judge finds them noisy at phone size, thicken them in the recipe code
  (one place each).

## Studio phase (exact steps)

Server QA: `local QA = game.ServerStorage.QA`, then `QA:Invoke(name, userId, ...)`.
- In a solo Play the userId is `game.Players:GetPlayers()[1].UserId`.
- In a local server, test players are -1, -2.

The client hook (Studio only) is `Players.LocalPlayer.PlayerScripts.BeamQA:Invoke(cmd, ...)`.

0. **Tests.** Run `rojo serve`.
   - In Edit, run `require(game.ServerStorage.Tests.TestRunner).run(game.ServerStorage.Tests)`.
     Expected: Heaters.spec 3 pass / 1 skip, Beam.spec 4 pass, Thaw.spec 3 pass / 1 skip,
     Upgrades.spec AC3 pass.
   - In Play (one player), run `QA:Invoke("runTests")`. Expected: the Heaters, Thaw and CatchEngine
     engine tests pass. CatchEngine covers the expiry path: begin, update and crack refused as
     `stale` after `expires`.
1. **HTR-01-AC1 (visual): twelve captures from one camera.** Play solo.
   - Stand the character on flat ground in the lobby, e.g. (0, 3, 40). Turn it to face -Z and anchor
     the HumanoidRootPart.
   - Hide all UI on the client: `StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)`, and set
     `Enabled = false` on every ScreenGui in PlayerGui.
   - Set the camera to `Scriptable`, at
     `CFrame.lookAt(hrp.CFrame:PointToWorldSpace(Vector3.new(4.5, 1.2, -4.5)), hrp.CFrame:PointToWorldSpace(Vector3.new(0.8, 0.4, -1.5)))`.
     Keep it fixed for all twelve shots.
   - For n = 1..12:
     - Run `QA:Invoke("setUpgrade", uid, "heater", n)` and wait 1 s.
     - Check the character holds `Heater` with `HeaterTier == n`.
     - Take a screenshot named `htr01-tier-NN`.
   - Optional second set: a side view, with the camera 6 studs to the character's right at hand
     height, looking at the hand.
   - **Judge:** shuffle the twelve images and hand them to someone who has not seen the order. Pass:
     the order given matches 1..12. Note any swapped neighbours; the recipe fix is a size or feature
     change in that tier's row.
2. **Beam colour per tier.**
   - Enter Thaw focus on any block in reach: `BeamQA:Invoke("enter", blockId)` (ids:
     `QA:Invoke("blocks", "birch")`).
   - Put the mouse on the face: `BeamQA:Invoke("faceToScreen", 0, 0)`, then move the mouse there.
   - Run `BeamQA:Invoke("heat", true)`.
   - For each tier n (`setUpgrade`, wait 1 s), check `BeamQA:Invoke("beam")`:
     - `enabled == true` and `fromTip == true`;
     - `origin` ends with `.Heater.Handle.Tip`;
     - `color` equals the tier's Beam column above, and `core` its Core column;
     - `width0 == 0.25 x (1 + 0.06 x (n - 1))`.
   - Screenshot the beam at tiers 1, 5, 9 and 12.
   - Then `BeamQA:Invoke("heat", false)`.
3. **Others see it (HTR-01 description, UPG-01-AC3).** Use a local server with 2 players.
   - Run `QA:Invoke("setUpgrade", -1, "heater", 12)`.
   - On P2's client, `workspace[<P1 name>]:FindFirstChildOfClass("Tool")` has `HeaterTier == 12`
     and 50 BaseParts.
   - Screenshot P1 from P2's camera.
   - Repeat with tier 6.
4. **Follow-up A (one number), ICE-03-AC1.**
   - Step 0 already runs the Thaw engine test: snapshot speed == `Ice.speedFor`, client rate ==
     `Ice.rateFor` for tiers 1/2/7 x factors 1/2, an accepted step inside R4 and a refused one
     beyond it.
   - Manual check: run `QA:Invoke("freshJoin", uid)` (Pocket Heater, Beam 0). Thaw a Birch common
     starter with the mouse at a steady pace.
   - Expected: active trace time from the first heat to the crack is 2-4 s (about 3 s at rate 1).
     `BeamQA:Invoke("state").rate` is 1.0 (+/- 0.01) on that block.
   - Then run `setUpgrade(uid, "heater", 2)`. The same kind of block now reads about 1.93 and
     traces in about 1.6 s.
5. **Laser delay.** Play with mouse and keyboard.
   - Outside focus, press and hold the left mouse button on a block, and keep holding.
   - Within one frame `BeamQA:Invoke("state")` shows `focus = true` and `heating = true`, while
     `confirmed` may still be false. `BeamQA:Invoke("beam").enabled` is true, and the beam is
     visible before the heads move.
   - Release: `heating = false`, beam hidden.
   - Touch: in the device emulator, tap a block. Focus starts and no beam appears. Then a hold 70 px
     above the seam heats.
   - Record a short video of the press-and-hold from outside focus.
   - **Heat lag (2026-12-04).** In focus on a Common Small, hold the beam about 0.3 units ahead of
     the ember.
     - The warm overlay must grow smoothly from the first ~0.1 s, with no segment steps. Compare a
       video at the Pocket Heater and at the Heat Gun.
     - While heating, `BeamQA:Invoke("paint")` shows `shown` equal to `want` within 0.01 studs per
       seam, and the ember is visible at the head.
     - On a Rare+ block, holding a hot spot grows its fill disc (until rev 31; no hot spots since).
     - Count `traceSync` notices in the client context (`ReplicatedStorage.Remotes.Notify`
       `OnClientEvent`). There must be none in a normal trace. `speed` is a quiet reason, so the
       console never shows it.
     - Repeat with the Studio network simulator at 200 ms.
6. **Budgets.**
   - With the tier-12 heater held, read Studio's render stats (or SceneAnalysisService through the
     `rbx-scene-analysis` skill). Record the triangle and draw-call difference against no heater.
   - Check the Upgrades panel preview for tiers 1->2, 6->7 and 11->12. The ViewportFrame fits the
     bounding box, so the bigger models must stay framed. Take a screenshot on a phone profile.

## Studio results (2026-12-03, main fa3dddb, solo Play, desktop 2006x1113)

- **Step 0.** `QA:Invoke("runTests")` at fa3dddb: 171 passed, 0 failed, 1 skipped (the release
  blocker for the 14 placeholder product ids). No console errors.
- **Step 1, captures.** Twelve captures from the fixed camera, UI hidden; every shot checked
  `HeaterTier == n` first. Parts read live: tier 2 = 12, tier 12 = 50 (all tiers <= 60).
  A second, shuffled set was taken for the judge: the tiers were set in a random order drawn in
  Studio (`Random.new()`), so the capture timestamps carry no order. The first shot of that set
  caught the equip pose and was retaken at the end.
  Shuffle key (label -> tier): P1=4, P2=9, P3=1, P4=11, P5=10, P6=8, P7=5, P8=6, P9=2, P10=12,
  P11=7, P12=3.
- **Step 2, beam per tier.** `BeamQA:Invoke("beam")` while heating in focus, after each
  `setUpgrade`: for all 12 tiers `enabled == true`, `fromTip == true`, origin
  `...Heater.Handle.Tip`, colour and core equal to the table above (hex, exact), `width0` equal to
  `0.25 x (1 + 0.06 x (n - 1))` to 4 decimals. Beam screenshots at tiers 1/5/9/12 were not taken:
  the QA camera overrode the focus camera, and the focus view hides the character (see Issues).
- **Step 5, laser delay** (earlier the same day, mouse): frame 1 (+2 ms) `focus = true`,
  `heating = true`; frame 2 (+19 ms) beam on; frame 6 (+82 ms) reservation confirmed; after release
  `heating = false` and the beam off at +248 ms after the release frame.
- **Step 6, triangles.** Not measured validly: `GetTriangleCompositionAsync` gave the same Opaque
  count with and without the tier-12 heater because the heater was outside the camera view at the
  time. Redo with the heater framed.
- **Not run:** step 3 (two-player view), step 4 manual rate check, step 6 Upgrades preview on a
  phone profile.

### Issues found in Studio

- `Ice.spawnPersonal` always uses the same base spot. Two `spawnNear` calls stacked two blocks in
  one place. Only QA calls it today; the future Embers feature must pick a free spot (reuse
  `Catch.refreezeSpot`).
- A reservation without progress ends after `Ice.RESERVE_TIMEOUT` (8 s) and drops focus. That is
  by design; it means QA must keep the beam on the seam during long checks.
- `require` from `execute_luau` returns a separate module copy (no `Ice` folder): blocks spawned
  that way have no parent. Spawn through `ServerStorage.QA` only.

## Step 1 judge rounds (blind, 2026-12-03)

Each round: twelve captures from the fixed camera above, tiers set in a random order drawn in Studio,
letters re-shuffled once more, an independent judge agent with the same prompt (rank weakest to
strongest for a 10-year-old, near ties, defects, appeal 1-5). Keys for rounds 2-3 are in the session
scratchpad (`htr01-judge2-key.md`, `htr01-judge3-key.md`); the decoded orders are below.

| Round | Judged order (tiers) | Inversions | Main defects named |
|---|---|---|---|
| 1 | 1 2 3 4 5 8 7 6 10 9 11 12 | 4 | flat wings and plates read as boards; parts above the grip |
| 2 | 1 2 3 4 5 6 8 7 11 10 9 12 | 4 | parts behind or above the grip cover the face from the 3/4 camera (tail, burst, sun, tank, orbits) |
| 3 | 1 2 3 4 5 6 7 8 11 9 12 10 | 3 | t10 power cell hanging below the gun ("looks broken"); fingers through the box grip on every tier |

Round 3 is the first with tiers 1-8 in exact order. The remaining swaps are near ties by the judge's
own confidence: t11 (cyan orb) below t9, and t10 above t12 "only on size; J (t12) looks more premium,
a kid could easily rank J on top".

Changes for rounds 2-3 (all in `src/shared/HeaterModels.luau`):
- Every top feature moved to the front half; rear features replaced: comet tail -> streamers from the
  front collar, burst -> front collar, panels flush on the flanks, stock -> short butt cap, sun moved
  forward with a vertical halo, no tank on t11, no spikes on t12. Bell throat and fork nozzles
  thickened; coils only on the inner nozzle or throat.
- Box bodies start 0.22 studs behind the hand and run forward (before: `0.22 + 0.12 x len`); orb
  bodies sit 0.45 further forward on their mount.
- Recipes: t4 steel accent and longer nozzle, t5/t7 one vent, t6 four rings, t7 len 1.75, t8 Metal
  body 1.9 x 0.86 x 0.86, t9 len 2.3, t10 len 2.5 x 1.15 x 0.86 with a longer gatling, t11 orb 1.4 with 10 orbit
  segments.
- Iteration budget (3) spent after round 3. Per the loop rule the newest broken element was removed
  instead of tuned: the t10 power cell (added in round 3). t10 was widened (1.0 -> 1.15) and
  shortened (2.65 -> 2.5) so its bounding volume stays above t9 (8.71 vs 8.28) and its muzzle fits
  the frame.

Final measurements (Edit clone probe; HTR-01 invariants): parts 9, 12, 16, 17, 18, 21, 27, 31, 32,
36, 39, 46; bounding volume 0.59, 1.03, 1.87, 1.98, 2.77, 5.99, 6.44, 7.45, 8.28, 8.71, 12.31,
13.65 (all strictly rising); no part past the tip. Tests in Play 171 passed, 0 failed, 1 skipped,
after the last change. The over-the-shoulder play camera (t10) shows the heater beside the
character without blocking the view.

Open (next art pass, new iteration budget; ranked by the round-3 judge):
1. Fingers show through the 0.3 x 0.85 x 0.4 box grip on every tier (noticeable on dark grips); the
   grip also hangs below the hand. The grip size is pinned by `tests/Heaters.spec.luau`, so a fix is
   a spec/test revision (thinner grip or a grip that wraps the hand).
2. Pieces that read as floating: t6 sight block above the dome, t9 magenta cap beyond the coil gap,
   t12 halo rays around the sun orb.
3. Face-level parts from the 3/4 camera: t3 straps, t9 butt pad plate, t11 orbit cage.
4. Readings: t5 rough charcoal texture ("burnt log"), t4 rod past the muzzle ("skewer"), t9 rails
   ("planks"), t10 side panel ("sign") and red Metal reading as painted wood.
5. Tier order near ties: t9 / t11 and t10 / t12 (t12 should lead clearly).

## Steps 3, 4, 6 and the final judge (2026-12-03, main 80dea56)

- **Step 3, others see it.** Local server with 2 players (Studio multiplayer test). After
  `setUpgrade(-1, "heater", 12)`, Player2's client sees Player1 hold one Tool with
  `HeaterTier == 12`, 46 BaseParts and a `Tip`. With tier 6: `HeaterTier == 6`, 21 parts. The
  screenshot from P2's camera could not be taken: CaptureService returned a 24 px icon for the
  multiplayer client window ("StudioCaptureService cannot capture this DataModel right now").
- **Step 4, one number.** After `freshJoin` (Pocket Heater, Beam 0), `BeamQA state.rate` on the Birch
  common starters (moss_bun, birch_fawn) is 1.000. After `setUpgrade(uid, "heater", 2)` it is 1.933
  on moss_bun. The uncommon fernfox starter reads 1.167 at tier 1, which is the uncommon rate. The
  human-paced trace time (2-4 s) needs a person's mouse, like ICE-05.
- **Step 6, budgets.** Play solo, the camera framed on the held heater, `SceneAnalysisService`
  `GetTriangleCompositionAsync` with the heater shown and then hidden (`LocalTransparencyModifier`),
  three samples each: tier 12 adds 3,240 opaque triangles and 3 draw calls; tier 1 adds 360 and 2.
  The scene in that view is about 200k triangles. Upgrades panel on the Samsung Galaxy A06 preset:
  the preview for tiers 1->2, 6->7 and 11->12 stays inside its frame with nothing clipped; the
  bigger models show small.
- **Final judge (rubric, blind).** Twelve new captures of the current models (fixed camera, UI
  hidden, idle pose frozen, server-random order, letters shuffled again). Key in the session
  scratchpad (`htr01-final/key.md`). Judged order: 1 2 3 4 5 6 7 8 11 9 10 12 (2 inversions,
  round 3 had 3); tier 12 now leads clearly. Near ties named by the judge: t2/t3, t3/t4, t7/t8,
  t11/t9. Scores: progression 3, distinct 3, appeal 4, readability 3, polish 3.
  Defects named: the fingers show through the box grip on every tier; from the 3/4 front camera,
  mid and high tiers cover the face (t11 and t10 hide it, t7/t8/t9 most of it; the play camera
  does not); parts that read as floating (discs on the thin rod of t6 and t11, small blocks above
  the t6 dome, the t12 sun rays, the t9 end disc, the t4 tip bracket); t1 and t5 read as a camera
  or a lens; cyan, green and purple tiers read as ice or laser guns; t1/t3, t2/t5 and t6/t11 share
  a shape.
  These match the round-3 open list above and stay visual debt for the M3 polish gate.
