# Lessons — Thaw a Pet!

Mistakes and how they were fixed, so the next session does not repeat them.

## 2026-12-03 — SHP-01 receipts

- **"A save finished" is not "my change was saved".** `PlayerData.forceSave` returns on any
  `OnAfterSave`, including an auto-save that started before the change. ProfileStore passes the
  written data to `OnAfterSave`; `saveConfirmed` waits for a write that contains the PurchaseId.
- **Granting before the save needs a rollback that cannot be safe.** Coins from a coin pack can be
  spent during the save wait; undoing them after a failed save goes negative or leaves a free
  upgrade. Store the receipt with a pending grant, save, then apply; apply pending grants at load.
- **Unresolved receipts are never refunded** (MarketplaceService reference). Refusing a paid receipt
  for policy reasons keeps the player's Robux and gives nothing; enforce R16 at the prompt instead.
- **Idempotent receipts are not enough; gate the prompt too.** Until a receipt is granted, the
  one-time flag and boost end time are unchanged, so a second prompt passes every check. Hold a
  product while its prompt is open and its receipt unresolved (gating only, never granting).
- **Prove the test harness can fail.** The pure specs were run under a scratch Lune harness with a
  virtual instance tree; a deliberately broken router (duplicate check removed) made 7 tests fail
  before the green run was trusted.

## 2026-12-03 — world placement and detail

- **Rows and symmetry crept in through "nice" code.** Even spacing (`for i = 1, n do x = i * step`), angle = `i / n * 2π` rings and mirrored left/right blocks all produce patterns the owner rejects. Fix: clumps of uneven size around random centres with minimum gaps; a registry in `Scenery.place` nudges a prop that would extend or complete an evenly spaced line of its kind; `PlacementLint` (row, mirror, even, grid, bare, ground) fails the build.
- **The `even` check needs a second criterion.** Nearest-neighbour spread alone flags natural clumps (distances inside a clump are similar). Arcs, lines and grids also have a second neighbour about as close as the first; clumps do not. Both conditions must hold.
- **"Blue stripes" and a "half pyramid" were geometry bugs, not taste.** A rail line of identical grey blocks on one diagonal read as stripes; terraces offset backwards were buried in the north wall. Fix: real props (sleepers + rails), landmarks centred and radius-checked against the walls (assert ≥ 24 studs clearance).
- **Void behind a portal.** A portal against a wall with open space behind looks unfinished. Fix: a closed tunnel (floor, sides, back, roof) and backdrop masses outside every wall.
- **Lint passing is not the same as looking right.** After 0 findings, screenshots still showed a green "ivy cube" around a broken pillar and flat slab clouds that read as floating blocks. Always screenshot player-eye and elevated views; fix props whose identity is unclear.
- **Backdrop tiers with random yaw per tier looked messy.** Tiered masses keep one yaw for all tiers, centred, shrinking upwards.
- **Studio Edit-mode `require` caches modules.** Rebuild with clones (`Shared`, `WorldBuilders`, `Tests` swapped for fresh clones, then restored) or the run uses stale code.

## 2026-12-03 — stale Edit world (owner: "why didn't you remove the animals in the ice as I asked?")

- **A builder fix is not visible in Studio Edit until the Edit world is rebuilt.** Commit b5744ca removed the frozen creatures from the frost barriers and Play showed them gone, but the place's saved Edit `Workspace.World` still had `Frozen1-3` in all 7 barriers (plus the template Baseplate), and that is what the owner looks at. Fix: run `tools/studio/rebuild-edit-world.luau` in the Edit datamodel after every commit that changes `world/` or `Config/Biomes`, then check the owner's view (Edit camera) as well as Play; the owner saves the place.
- **Owner request: "remove these blue things" (2026-12-03).** The lobby's melting-ice props (a translucent block, a blue glass puddle, a wet ring) read as stray blue blocks, not as warmth at work. Removed from the hub style and the tower plaza. Removing a prop shifts every later random draw: a scattered lantern then landed 16 studs from another, because the lamp-spacing check ran before `settle` nudged the prop. Fix: `settle` only accepts a nudged lamp spot that is still `lampFree`.

## 2026-12-03 — MAT-01 textures (ready-made pack)

- **Owner: take ready-made commercially usable textures, do not make our own.** A free Creator Store pack (13591987222) loaded in the group experience at once; the self-generated route (Studio generator, uploads) had failed on asset ownership. Search the Creator Store first.
- **Too large a tile reads as blur.** At StudsPerTile 5 the brick on the pen walls looked soft and the owner called it out ("make them smaller so they do not look blurred"). Halving the tiles (brick 2.5, wood 3, rock 5, grass 4) made the maps crisp at player distance; judge close-ups at the size players stand from (pens, plaza), not only from the spawn.
- **The part colour multiplies the colour map and cannot brighten it.** The pack's maps are painted in colour (deep green grass, slate cobble), so a pale part colour still renders dark; tint and saturation only pull a map down. Pick pack variants by the value of their map (the "Stone" map rendered the Heat Tower plinth near black; "Iron" and "Concrete" replaced it).
- **A grass map on leaf blocks reads as moss cubes.** Foliage is built with LeafyGrass and folded to plain SmoothPlastic; only ground parts get the grass texture.
- **Rojo serve does not pick up a new top-level node in default.project.json.** The MaterialService mapping needs a `rojo serve` restart (the owner then reconnects the plugin); until then the variants were created in Edit from the same data.
- **Map pixel sizes of another creator's asset cannot be read from here**: EditableImage refuses ("no permission to load asset") and asset delivery needs a scope we do not hold. Measure the memory instead (GraphicsTexture at a fixed camera, palette on vs off).

## 2026-12-03 — connected frozen world (rev 3)

- **A white frost sheet on top of the ground read as a flat paper cut-out.** Large translucent white slabs over green grass looked like floating sheets, not snow. Fix: the ground itself is the frozen colour (snow/glacier per zone, `Biome.FROZEN_GROUND`) and the zone's own ground shows through in thawed patches.
- **Polygon patches looked like torn paper.** Patches built from rotated rectangles have hard corners at player eye height. Fix: each patch is 3-5 overlapping flat cylinders (discs) of different sizes.
- **Too many copies of one hero prop become a pattern.** A minimum-gap scatter of many identical log piles was flagged `even` by PlacementLint. Fix: `Scenery.pickHero` caps how many clusters one hero kind may lead per area (`HERO_CAP` per listing).
- **Identical benches flagged `uniformScale`.** Props built at one fixed size need a scale from the cluster (`Model:ScaleTo`).
- **Silhouettes pasted on a glass wall read as stickers.** Flat dark shapes on a bright neon backing looked like signs. Fix: each creature stands inside its own rarity-tinted translucent ice block at the foot of the barrier (the same picture as the prize blocks in the zone), with a rarity gem above; the wall itself is a crest of uneven ice chunks.
- **A test assumed where a part sits instead of reading the layout.** The barrier stands in the middle of the 24-stud border between zones, not on the zone edge; assert the range (between exit and next entry), not an invented tolerance.

## 2026-12-03 — CORE-04 data schema v2

- ProfileStore 1.0.3 `store.Mock:StartSessionAsync(key)` drops the `params` table: `Cancel` (and so our load deadline and the QA forced failure) never runs on the mock. Fix: apply the QA failure before calling the store. The real store still gets `Cancel`. Check a library's mock path, not only its main path, before using it to prove a failure branch.

## 2026-12-03 — owner playtest round 2 (world readability)

- **Landmark pieces floating in the air read as junk.** The Forge's three iron "spires" and the Sanctum's gold frame hung above their terraces; the owner could not tell what they were. Fix: every landmark piece stands on something (furnace on the top ledge, kilns on the ground, sun resting on a gate lintel). Check the bottom face of every piece against the surface under it, not only the lint.
- **Invisible collidable placeholders become invisible walls.** 179 transparent ice placeholders with `CanCollide = true` blocked the path. Fix: a placeholder never collides until its visible block exists (ICE-01 turns both on together).
- **Square water.** Box-shaped pools look like tiles. Fix: `Props.discLayout` (overlapping discs in an oval, always connected) for every lake, pond and pool.
- **A flat neon sheet is not a pool.** The Grotto's purple neon disc on the floor read as nothing. A pool needs a rim (basin), water slightly below the rim edge but visible, and a reason to look at it (crystal cluster in the middle, light).
- **Decoration at a gate needs a purpose.** Frozen creature silhouettes in blocks at the foot of each zone barrier meant nothing to the owner. Removed; the barrier's sign and the ice wall carry the message.
- **A thick frost slab on a small mushroom cap reads as a stool.** Frost cap thickness follows the cap size (`min(X, Z) * 0.1`, 0.15-0.7 studs).
- **Studio `screen_capture` does not draw `AlwaysOnTop` BillboardGuis.** A label that exists, is enabled and on screen was missing from every capture; the same label with `AlwaysOnTop = false` showed. Prefer non-AlwaysOnTop billboards where possible, or verify AlwaysOnTop ones by properties plus a capture with it switched off.
- **Fixed random streams shift when a builder changes.** Removing or adding draws from one stream moves every later prop; the Polar edge drifts then lined up 4 in a row. Fix the generator (no consecutive drifts, wider wall offset), never the seed.

## 2026-12-03 — CORE-06/07

- **`Lighting.Technology` is read-only and `LightingStyle` / `PrioritizeLightingQuality` need plugin capability.** A game script that writes `LightingStyle` throws ("lacking capability PluginOrOpenCloud") and stopped the server bootstrap. Place settings live in the place (set from Studio Edit); server code only checks them and warns.
- **Rojo does not sync into a running playtest.** The Play datamodel is a copy: after editing files, stop and restart Play before re-running tests (assert a marker string in the synced source first).
- **PowerShell `[Math]::Max(0, $double)` picks the Int32 overload** and truncates to 0; pass `[double]0`.
- **A test should measure the thing the criterion names.** "Gate meets zone 1" was first checked with the model pivot (its bounding-box centre) and failed while the world was right; the bounding-box span plus a floor raycast is the real check.

## 2026-12-03 — CORE-07 visual review (eight judge rounds)

- Tuning values does not fix a wrong mood. Three rounds of haze, tint and light values left mood at 2 ("a green summer park"); changing the layout (snow over the lobby, a small warm circle round the tower, ice walls) moved it to 3 at once. When a score stays under 3 after a round, change the approach, not the numbers.
- Adding a light without checking for an existing one doubled the tower's PointLight and blew its base out. Search the model for lights before adding one.
- Dynamic Clouds drift, so two captures of the same build differ; the judges read Cover 0.55 as "summer blue" and 0.72 as "grey storm". Expect ±1 noise on lighting and mood between rounds; compare a change against its own capture, not against a different round's verdict.
- Rojo did not sync into the running Play session (again): stop Play, check a marker string in the synced Source, then start Play.

## 2026-12-03 — lobby debt pass, spec rev 11

- Ask what the owner means by "cold" before chasing the judges' sky notes. Three rounds went into the sky (cloud cover, density, haze, Creator Store skyboxes); the owner wanted a cold colour grade and a frosty haze over the whole game. A global grade (ColorCorrection tint + Atmosphere colour) changed the mood in one step.
- Creator Store skyboxes are not "just a Sky": all three free ones tested shipped Scripts, two with hidden UI and RemoteFunctions. Insert only into a sandbox folder, list every descendant, delete at once. Listing text like "credit goes to Valve" marks ripped IP.
- `Kit.onGround(...)` with a lifted position floats the part: the trade board hung 2.5 studs in the air and lint did not catch it because the pavilion was marked Architectural. Grounding checks must cover architecture too (follow-up: SpatialAudit floating check for Architectural parts).
- A landmark on the axis between the spawn view and the objective hides the objective: check sight lines from the spawn camera before placing a hero object, or mark the goal with something taller and wider than the blocker.

## 2026-12-03 — CORE-08..11 (HUD, input, analytics, settings)

- **Device Simulator captures in ScaleToPhysicalSize are downscaled.** Round-1 judges measured phone text at 11-13 px because the 667 px phone came out about 450 px wide. Set `SetScalingModeAsync(ActualResolution)` in Edit before Play so 1 image px = 1 UI px.
- **UIStroke Border is drawn outside the frame by default.** A 2 px stroke on two neighbours ate 4 px of every 12 px gap: the layout check (AbsolutePosition/AbsoluteSize) said 12, every judge measured 8-10. Use `BorderStrokePosition = Inner` on plates and buttons.
- **Judges read cap height as font size.** A 20 px TextSize was reported as "14-15 px". Give the judge the TextSize facts up front; keep the 18 px rule checked by code (`TextSize x UIScale`), not by eye.
- **Studio cannot inject hardware gamepad input.** `user_keyboard_input` and the QA MCP send ButtonX as `UserInputType.Keyboard`, which gamepad InputBindings ignore; VirtualInputManager is RobloxScript-only; the Controller Emulator connects Gamepad1 but takes the keyboard focus and needs manual clicks. A Scriptable InputBinding with `Fire(true/false)` proves the handler path; a real controller press stays a human check.
- **`execute_luau` on the Client datamodel runs in its own Lua state.** Requiring a client module there makes a second copy; drive live UI through a Studio-only BindableFunction (`Hud.HudQA`) instead.
- **A running `rojo serve` did not pick up a new top-level node in default.project.json** (SoundService groups). Create such instances from the server at start as well, or restart `rojo serve` after editing the project file.
- **Fire HD 10 broke the flat 1.7 tablet scale**: 959x541 at 1.7 left 116 logical px between the chat window and the player list. Scale tablets by short side / 450, capped at 1.7.
- **A repeated toast stacked copies of itself** (three "Move a little closer." toasts, one fading). Replace a toast with the same text and let a fading toast give up its slot at once.

## 2026-12-03 — WTH-01, sky and owner world review

- **A Beam samples Color and Transparency only at its segment joints.** With `Segments = 1` the middle keypoints were skipped and every aurora ray read as a mint-to-violet blend (it looked purple at the bottom). Use enough segments and put keypoints on joints (k / Segments).
- **A ground-level sky effect hides behind the map.** Aurora curtains with their lower border at 68 studs, 520 studs away, sat behind the hub walls from the spawn, so only the violet tops showed. Keep sky effects camera-relative and set heights by elevation angle.
- **Test the owner's "how it looks in real life" before building.** Auroras hang over the polar side as curtains of rays, not as rings on all four sides; one symmetric curtain still read as "one line". Ask for or find a reference image first.
- **A flush top surface means a sunk part.** Pen pedestals were 0.6-stud plates whose tops equalled the step tops, so they sat fully inside the steps and read as flat stains ("щось поховалось"). Check part tops against what they stand on; give plinths visible height.
- **Pieces that only touch at a face plane can still miss each other.** The Heat Tower's cage posts reached the cap's height but stood outside the 45°-rotated cap's footprint, so cap, crown and finial floated; the octagon rim's segments were shorter than the octagon side. `world/ConnectLint.luau` now fails any prop or landmark group that touches nothing.
- **The baseplate template's SpawnLocation stays in the place unless removed.** Its default decal (grey plate with a black sun) sat next to the Heat Tower; code-built worlds should own or remove every Workspace part.
- **Functional props are not filler.** A street lamp in a cluster's "smalls" list could land twice round one tree, next to a pen's own lantern (three lamps together). Lanterns now register where they stand (`Props.lampFree`, 20 studs) and scattered decor swaps a lamp for filler near another one; a World.spec test guards it.
- **A size already scaled must not be scaled again.** `Vector3.new(0.8, h, 0.8) * s` with `h` already in scaled studs made small corals' branches shorter than their tip offsets (tips floated) and spire segments shorter than the stack height (gaps). The lint found 27 + 17 such props at once; keep scaled and unscaled numbers apart (`Vector3.new(0.8 * s, h, 0.8 * s)`).
- **A rotated piece offset along world X drifts away from its parent.** Coral arms offset by `x + 0.8 * s` beside a branch turned by `a` stood beside it; offset along the branch's own direction.
- **A connectivity lint needs ground it can see.** Rays ignore `CanQuery = false` parts (backdrop hills, decor), so every backdrop pine "floated" until the lint turned them queryable for the run and restored them; rays must start above the part, because a ray that starts inside terrain or a part does not hit it.
- **A late wake-up must not move the schedule.** The weather loop set the next end from the wake-up time (up to 0.25 s late); over a day the slots would drift off the DayEpoch grid that decides night slots. Advance from the scheduled boundary (Codex review).
- **Studio's generators upload to the user, not to the group.** `generate_material` (like `upload_image` before it) puts its maps on the signed-in user's account; a group-owned experience gets "User is not authorized to access Asset" in Play and even Edit renders the variant flat. For a group game, make textures locally and upload them to the group with Open Cloud (the aurora path), or have the owner share the assets with the experience. Test one asset in Play before generating a batch.
- **MaterialVariant maps are PluginSecurity.** Game scripts cannot create textured variants at runtime; they must exist in MaterialService (Studio, or Rojo `*.model.json`, which writes them through the plugin).

## 2026-12-03 — owner fixes: seams, flicker, ice, paths

- **A part's texture restarts at every part.** MaterialVariant maps are laid per face, so a wall of 18-20 stud segments showed a seam at every joint even with one colour and one height (Edit probe: one 54-stud part was seamless). Build each straight run as one part; get height variation from separate crest blocks that stand on it, narrower than the body so no face shares its plane.
- **"Different heights" must be clearly different.** Discs 0.002-0.01 studs apart still z-fought at play distance. `Props.LAYER_STEP` (0.04) is the step between overlapping flat layers; `Props.levels` gives overlapping discs different levels (greedy colouring), and a layer laid on another starts a step above its highest disc. Runs that meet get a fractional `rise` so integer random heights can never match.
- **Coplanar overlaps hide everywhere, not only in discs.** `world/CoplanarLint.luau` found about 4,500 overlapping faces in one plane: duplicate fence posts and coplanar X braces, lips and trims level with the tops they cover (whole terrace tops flickered), rungs flush with rails, cracks crossing at one height, starfish arms meeting at the body. After the fixes 87 remain, all between randomly placed decor or buried ground ends; World.spec fails on any overlap in the world's structure.
- **A palette fold can change what a surface means.** Ground folded into Grass turned the birch and pine paths into green strips; check every role a fold lands on (paths, water, ice) after changing `MaterialPalette.fold`.
- **Walks join by running on under what they meet.** Walks that stop at a plaza edge leave gaps or snow wedges at an angle; a round court meets walks cleanly from any direction, and the higher layer covers the joint.
- **A pad inside the floor cannot be touched.** The pen collector (top 0.5) lay inside the 0.8-stud pen floor: hidden, and `Touched` never fired. Check interactive parts' tops against the surface the player stands on.
- **Fine cobble reads flat grey from afar.** TP_Cobble at 1.5 studs per tile mipmaps to an even grey beyond about 30 studs; the grain shows only close up. Larger tiles would read from further away (owner's call: the size was set on request).
- **`cmd | tail && git commit` commits a failing check.** The pipe's exit code is `tail`'s, so a FAIL from `rbx-check` still ran the commit (ice-05, amended before any push). Capture the check's own exit code (`node tools/rbx-check.mjs > log; rc=$?`) and commit only on 0.
- **A requirement that pins "no balance change" fixes the order of commits.** When a later feature changes the balance on purpose, keep it in its own commit after the refactor and verify the refactor on the commit before it; update the older test's expectation in the later commit with the reason.

## 2026-12-03 — HTR-01 judge rounds, CAT-02 automated chase

- **Measure a module edit in Edit with a clone.** `require` in the Edit DataModel keeps the first copy: clone the ModuleScript into the same parent (`NV_HMProbe`), require the clone, destroy it. Play needs Stop/Start to see Rojo changes.
- **Freeze the idle pose for comparison shots.** The idle animation (507766388) moves the arms between frames, so a heater sat higher or lower from shot to shot. Set the track's `TimePosition = 0` and `AdjustSpeed(0)` before a capture set.
- **A held item covers the face from the 3/4 front camera.** Anything above the hand or behind it sits between that camera and the head. Put tall features on the front half, mount round bodies forward of the grip, and check the over-the-shoulder play camera too (there the heater never blocks the view).
- **A part added in the last allowed iteration can be the worst defect.** The t10 power cell hung below the gun and the round-3 judge called it a table leg ("looks broken"). With the iteration budget spent, remove the new part (best candidate) instead of tuning it.
- **The Studio MCP client bridge restores `CameraType` after each Client `execute_luau`.** It puts back the camera type it found when the call started, so `CameraType = Custom` set inside a call that began in Scriptable (left by a capture lock) flips back as the call returns. Set it with `task.delay(1, ...)` and confirm in a second call. Not a game bug.
- **Read LESSONS before chasing a capture artefact.** The missing catch ring was the known `AlwaysOnTop` capture gap (above); a red/blue control billboard proved it again (CaptureService, both MCP capture tools, Workspace and PlayerGui parents).
- **A straight-line bot walks into the cracking block.** The runner flees directly away from the player, so the cracked block (solid for about 2 s) stands between them; a `MoveTo`-to-target bot stalled there and measured about 5 s of "approach". Steer round `IceBlock` parts in the line (side waypoint), as a person would, before trusting chase timings.
- **The PlayerModule moved and its control API changed.** The engine now keeps it in `StarterPlayer.PlayerModule`, not `PlayerScripts`, so the old `PlayerScripts.PlayerModule:GetControls():Disable()` found nothing and Thaw focus never turned controls off. The public API is `require("@rbx/PlayerModule").ControlModule.Enabled` (the engine's own deprecation warning names it). Requiring the `StarterPlayer.PlayerModule` instance from a game script returns a separate copy the engine never reads. Phone preset check through a Studio-only `BeamQA controls` command: a thumbstick drag moved 0.00 studs with controls off and 23 studs with them on. Not yet checked whether the thumbstick stays drawn while controls are off.
- **The Studio MCP Client bridge has its own `require` cache.** `require(BeamController)` from `execute_luau` gave a fresh copy (`current()` nil while the game was in focus), so state read that way is not the game's. Drive and read game state through the Studio-only QA BindableFunctions.
- **Injected keys reach `UserInputService` but not movement.** `user_keyboard_input` and `simulate_keyboard_input` W taps were seen by `InputBegan` yet moved the character 0 studs; a left-button drag on the thumbstick in the Device Simulator moves it like a touch. Use the drag for movement checks.
- **The test suite assumes a free test player.** `runTests` during a manual chase failed 4 tests (the catch is "busy"); the same run with no runner passed 171/0/1. Finish or let lapse every manual runner before running tests, or the result is noise.
- **QA spawns in front of the player can land behind a zone wall.** `catchNear` puts the block 8 studs ahead; after a long chase the player stood at the zone's ice wall and the block went past it (runner and player stuck 8 studs apart). Move the player back to the zone entry before each trial.
- **A hitbox that stops colliding still answers queries.** `CanCollide = false` on the cracked block removed the wall for characters, but raycasts still hit it: the runner's floor ray could lift it onto the invisible block and the pointer could pick it (Codex checkpoint 3). A part that should vanish from play needs `CanQuery = false` too (allowed only once `CanCollide` is false).
- **Gate a pop-up on the moment it shows and on every moment after.** The Daily card waited for a calm player before it opened but stayed when the player got busy right after. An auto card now steps aside while the player is busy and returns after 4 s of calm.
- **Shared code must build under Lune for the offline pet audit.** Lune's Roblox emulation has no derived `BasePart.Position` ("missing default value"), so one `Fx` read failed `puffcap_frog` offline while Studio passed. Read `part.CFrame.Position` in `src/shared` pet code.
- **A Codex `--resume-last` thread belongs to the Claude session that made it.** In a new session the companion finds no thread; start one fresh with the standing brief (spec, owner input, latest review) and resume from there.
- **Run the suite through `QA runTests`, not `TestRunner.run` from `execute_luau`.** The MCP bridge has its own require cache, so a direct run sees no loaded player profile. It reported 15 false engine failures and 7 extra skips. The same code through `ServerStorage.QA:Invoke("runTests", uid)` passed 174/0/1. Read a red engine test as "which module state?" before reading it as a bug.
- **A bounded review still needs one re-check of "broken".** The fix pass cleared 4 of 7 broken pets. The single Codex re-check found 3 residuals: one real (hidden coincident faces), two judgement calls. Fix the measurable one; record the judgement calls with both opinions for the owner, rather than starting a new round.
- **A reviewed asset is not a shipped asset.** Two rounds of pet review judged 120 `PetBuilder` models offline, while the game itself still drew every pet with the placeholder `Shared.Silhouette` (one shape per body plan, flat colour, no eyes). The owner saw "only colour differs, no eyes". After any asset pipeline lands, grep the game's call sites for the placeholder and look at the asset in Play, in every place it appears (ice, runner, reveal, cards, follower).
- **A lint that skips a face class hides a whole bug family.** `CoplanarLint` ignored every downward face ("nobody looks at the underside"), but players walk under gate bridges and lintels and look up. Raised down faces now count unless they rest wholly on a top face. Decor was also exempt from the test, which hid 137 overlaps (rungs 0.02 from rails, bench posts at the seat's underside). Lint what the player can see, not what is convenient.
- **A layout signature must be as fine as the fixes it guards.** `Kit.signature` rounded positions and sizes to whole studs, so 0.05-0.3 stud anti-flicker fixes left the signature unchanged and a saved world kept the flickering geometry. It now counts 0.01 stud.
- **Quantised progress reads as low frame rate.** Recolouring whole crack segments at their midpoints gave 3-6 visible changes per second ("it thaws at 6 fps"). Draw progress continuously at frame rate, and start local feedback before the server round trip.
- **Tie a follower's slot to walking, not facing.** An owner-space slot swings round the owner on every turn in place. Use the owner's walking velocity for the trailing slot and keep the pet put while the owner only turns.
- **Interpolate server-stamped positions for remote movers.** A 10 Hz anchored part chased with exponential smoothing pulses; stamp each server position with the server clock and draw it a fixed delay behind, interpolating every frame.

## 2026-12-04 — thaw rework (spec rev 24)

- **Measure the indicator against the input, not against itself.** The head, the overlay and the glow each added their own lead (LEAD 0.25, a half-width overshoot, a centred glow with a size pulse), so the heat sat up to 0.47 units ahead of the beam. A frame probe that compares each drawn front with the beam's nearest point found all three in one run.
- **Decide a direction once, at the moment of intent, and store it on both sides.** Choosing the seam's end by which half the beam was on at the first moving frame flipped on curled seams, and a re-entry rebuilt the client's direction from scratch while the server kept direction-less heads. The landing end is now fixed at landing, stored by the server and re-sent.
- **A "near the line" test needs a window and an isotropic metric.** A window that ran to the seam's end let a beam beside the far part of the seam count, and face units were up to 1.6x wider across a wide block. Measure near the head, in the units the player sees.
- **An idle timeout must not count a player who is waiting on purpose.** The 8 s no-progress reservation timeout closed Thaw focus whenever the beam rested. Renew on a cheap keep-alive from the focused client, with a cap so a block cannot be hoarded.
- **A probe can lie on curled paths.** Projecting the beam onto the whole seam picked a far arc and reported a 0.10 lead that was not there; project within the same window the code uses.
- **Someone else may be at the mouse.** During the Studio proof the cursor moved and the character walked without my input; check the cursor before each scripted trace and read probes as "what happened", not "what I did".

## 2026-12-04 — smarter runners (spec rev 25)

- **Stop-go hides in many small places.** No single bug made runners "run, stop, run": a gait with a built-in pause, a vanish that zeroed speed, a speed band with a hard step, clamps the steering did not know about and a wall sweep that froze the runner for a tick. Measure "ticks below half speed while fleeing" and "stops" in a sim first; then fix each source and keep the metric as a test.
- **Let the mover see what it is clamped by.** Clamping a position after steering pins it against the edge; score directions by the room they leave inside the leash and the zone (now and further along) and confine with a tangent heading, so it turns along the edge instead of pressing into it.
- **Clamp a pursuit prediction to the gap.** Aiming away from where the owner will be 0.3 s later put the predicted owner past the pet when it was close, and the pet looped round its owner. Limit the lead to half the distance.
- **Check the sign of every "closing" term with a test.** The juke compared the owner's velocity with the wrong sign and never fired; the sim showed 0 tricks per chase before the test did.
- **A faster pet must stay catchable for the player the zone expects.** Speeds above the zone's walk speed made under-geared catches impossible in the sim; tie pet speed to the zone's expected gear and check a "3 levels behind" owner, not only a gear-matched one.
- **Lune timings overstate Roblox Luau cost for Vector3-heavy code.** Lune's Vector3 is an FFI object (~200 ns per operation); write hot paths in scalars, compare relative costs offline and confirm the real cost with an engine test in Studio.

## 2026-12-04 — guide trail (spec rev 26)

- **A guide drawn as straight lines between waypoints crosses whatever stands between them.** The FTUE trail joined gate points with one strip at a fixed height, so it ran through a rock base and climbed a rock face. Route a guide with pathfinding, lay its markers on raycast-probed floor (walkable normal, the route's floor height, no marker across a step), and keep the straight gate line only as a fallback.
- **A hint must live exactly as long as the guidance it belongs to.** The FTUE glow had its own rule ("until the third pet") and outlived the trail; the owner asked why a block was still highlighted with no arrows. Derive the glow from the trail's own state, not from a parallel condition.
- **Check enum values against the current docs, not memory.** The guide's partial-path branch waited for `PathStatus.ClosestNoPath`, which the pathfinder no longer reports (Path docs: Success, otherwise NoPath), so far targets silently fell back to the straight gate line. A client sees only streamed-in parts: path to the farthest gate in reach and follow the chain from there.
- **"No marker across a step" needs the surface slope, not a rise limit.** A rise limit per stud that admits a walkable ramp also admits a 0.44-stud walk edge between two probes, so the marker floats over the lower floor. Compare the height difference with what the two hit normals predict.
## 2026-12-04 — owner playtest: climbing out of a zone

- **No lint looked at what the player can reach, only at how decor is placed.** The owner walked onto a raised snow slab inside Birch and up to the side wall top. It was a backdrop snowhill (up to 210 studs wide, placed 40-130 studs past the wall) reaching 5-60 studs through the wall into the play area, non-colliding, so the player sank into a "solid" slab. PlacementLint walks decor, ConnectLint and CoplanarLint skip invisible or backdrop parts, and nothing compared the backdrop's footprint with the walls or traced a climb from the ground to a wall top. In one offline layout, 18 backdrop pieces reached the floor (lobby 8, Forge 4, Pine 3, Birch 2, Polar 1) and 26 decor tops were a jump from a wall top (hub edge pines and the gate lamps). A closed world needs its own tests: every wall face covered high above the nearest top, a reachability search from the ground to wall tops, and the backdrop kept outside every walled footprint (`tests/World.spec.luau`, `world/Bounds.luau`).
- **Run a layout rule over several seeds before trusting it, and let it check its own result.** Pushing edge props to exactly `WALL_KEEP` from the wall lined up four lobby pines (PlacementLint row) on one of six offline seeds; a random extra distance or a constant shift each still failed one seed in ten. `Bounds.keepDecorOff` now lints the moved props' families and redraws any move that adds a failure. Studio uses Roblox's `Random`, so one offline layout says little about the real one.
- **A structure at the wall is part of the wall line.** The climb test failed in Studio's Pine layout: the exit gate's frame (post tops 25, caps 26.2, lintel 28.4) stands within a jump of the wall tops, and an 18.5-stud wall ledge beside the opening (0.55 x the 32.8-stud NE wall) was a step onto a post. Ten offline seeds never drew that ledge high enough. Rules that keep things off wall tops must cover every structure that touches a wall top (gate frames, bridges), not only the wall runs: ledges near the opening now stay 8 studs below the post tops and decor keeps off the frame (`Bounds.frame`).

## 2026-12-04 — EXH-01 exhibit

- **A server handler with no client caller is a dead feature.** `ExhibitAction` was validated, rate-limited and unit-tested, but no client fired it and no client drew the result, so the owner found "pet storage does not work at all". For every remote in `Net`, grep for a `FireServer` call and a client reader of what it changes before calling the feature done.
- **Count time, not ticks.** Income added once per `task.wait(1)` paid about 406 instead of 420 over 60 s, because each wake-up comes late. Accrue `rate x (os.clock() - last)` with a bounded step.
- **Draw shared world state from Player attributes, not streamed parts.** The exhibit and collector store were attributes on the pen model, and `AwayController` walked to a tagged pad part. With StreamingEnabled, a client far from the pen has neither. Player attributes always replicate; draw at `HubLayout` positions and show the drawing only while the pen's parts are streamed in.

## 2026-12-04 — walkable ground and visible re-freeze (spec rev 28)

- **A "floor" ray that sees everything finds the wrong floor.** Casting down from above the runner (5 studs for the runner, 40 for the re-freeze spot) took prop tops, rocks, canopies and cliffs as ground: pets hovered on rocks and re-froze out of sight. Cast the floor only against walkable geometry (Ground and Path folders) and cap the height above the zone floor.
- **A ray that starts inside a part does not see it.** Reading the floor from "current height + climb" never found a ledge taller than the climb; read from above the tallest ledge you care about, then judge the rise.
- **A mutant that passes means the test does not reach the code.** The first ledge test passed with the detour removed; a head-on ledge scenario made it fail (161 stalled ticks) and now guards it.
- **Draw a state change before it ends.** Destroying the runner and spawning the block in the same frame read as "it just disappears"; a short server-held "freezing" state with the target box lets every client animate into exactly what comes next.

## 2026-12-04 — thaw reach and the visible character (spec rev 27, 30)

- **Measure reach to what the player sees, not to an object's centre.** "40 studs plus half the diagonal" from the centre let a player thaw a Core block from about 50 studs. Use the distance to the oriented box's surface, the same function on client, server and the FTUE guide, so the trail ends, the hand shows and a press works at the same distance.
- **A camera placed where the character stands forces you to hide the character.** The rev 24 focus camera stood square in front of the face and hid the avatar every frame; the owner noticed at once. Put the character somewhere the frame can hold it (beside the face) and solve the framing as pure maths with tests over every size, side and aspect ratio before touching Studio.
- **Framing tests are not a look check.** The first rev 30 camera passed every FocusFrame test (everything in view, nothing overlapping) and still looked like a botched first-person shot: close behind the head, the face at a steep angle. Pin the look itself in tests (yaw off the face normal, the character's share of the screen height, the camera's distance from the character) and take a screenshot from front, side and behind on desktop and a phone preset before committing a camera.
- **Compare a new framing with the old one in numbers.** A first threshold ("the face fills 45 % of the width") failed on a Small block; the old camera only gave it about 38 % of the height. Testing against the previous framing (Small at least 75 %, Medium and up at least 90 %) catches real regressions without inventing a target.
- **Stud-sized tags only keep neighbours in one row apart.** Exhibit tags were sized in studs so that side-by-side pets never collided. The raised back row stands 6 studs behind the front row, so its tags projected onto the front row's and were unreadable. Write fixed labels on surfaces (SurfaceGui), place each row's tags with a measured vertical gap, and declutter on screen (nearest first) so no two labels can ever overlap.

## 2026-12-04 — block pets (spec rev 32)

- **Z-fighting is not only between aligned boxes.** Two faces in one plane flicker whatever their rotation about the plane's normal, so a check that compares only aligned parts misses, for example, a bar turned 45° on a body. Compare face planes and test whether the face polygons overlap. Fix it by moving the new face off the plane, preferably outwards, because shrinking a face can detach a thin part.
- **Box features grow into the face.** Turning a round snout into a box made it taller at the sides, and it covered the eyes on several pets. Give the face a budget: a ceiling for snouts, beaks and hats, a floor for the eyes, and a test that looks at each eye from in front. Sample the whole line of sight, not only the eye's surface: a check at the surface missed a dream bubble floating in front of an eye.

## 2026-12-04 — the Bestiary redesign (spec rev 35)

- **A catalogue screen is for looking, not for doing.** The first Bestiary put research purchases, an Ember button and an odds browser behind three tabs; the owner rejected it at once ("no other buttons here at all"). Keep collection screens to a list and an entry, and put every purchase where the player already buys things (the Upgrades panel), so there is one place and one remote for spending Coins.
- **Use automatic triggers for one-shot rewards.** A "Use Ember" button needed a zone picker and refusal texts. Using the Ember on the next entry into a zone that still hides a species needs neither. Spend a one-shot reward when its result lands (the pet caught as a new species), not when it starts (the spawn or the crack): a review found that spending on the crack lost the Ember whenever the pet got away.

## 2026-12-04 — the Edit-mode world is a saved snapshot

- **Mistake.** The owner saw the gate diamonds (removed in f9aed96) and asked why they came back. The code was synced, and every Play rebuilds the world (`World.ensure` on the server), but the Edit DataModel still held a world saved at BuildVersion 8, and the owner was looking at Edit.
- **Fix.** After merging world changes, rebuild the Edit world too: run `require(game.ServerStorage.WorldBuilders.World).ensure()` in the Edit DataModel (a long call: it may time out on the MCP side and still finish; check `Workspace.World` BuildVersion and the changed parts afterwards).

## 2026-12-04 — never `git add -A` in a checkout another agent works in

- **Mistake.** Two merge commits picked up the thaw agent's uncommitted `FocusFrame.luau`, `FocusFrame.spec.luau` and a probe spec from the shared main checkout.
- **Fix.** Both were amended out before anything else was built on them. Stage only the files of the merged diff (`git diff --name-only <base> <branch>`) plus resolved conflicts; check `git show --stat HEAD` before moving on.

## 2026-12-04 — a grip as big as the hand fights the hand

- **Mistake.** The heater's visible Handle (0.3 x 0.85 x 0.4) was about as wide and deep as the fist.
  - The hand mesh and the grip block shared nearly the same faces.
  - In the owner's close-up the fingers and the navy grip poked through each other in patches.
  - The trigger guard, inside the fingers, did the same.
- **Fix.**
  - Inside the fist, keep geometry clearly smaller than any hand, so no face lies near the hand's surface: a slim post and an invisible Handle.
  - Show the grip only where the hand is not: below the fist and in front of the fingers.
  - `tests/Heaters.spec` checks every tier against a fist box (`HeaterModels.FIST`).
- **Second mistake.** The fix hid the grip inside the fist, but it hung a hand-length grip below it and left the post showing above the fingers. From the front-left this read as a box on a stick.
  - A held toy pistol shows almost nothing of its grip.
  - The body rests on the knuckles, and only a short butt shows under the little finger.
  - Judge the fix from the owner's own camera angle (front-left), not only side and front.

## 2026-12-04 — Studio captures reset the camera

- **Mistake.**
  - The billboard hiding in thaw focus (`UI/BandClear`) worked in the live check but not in the screenshots.
  - Both capture tools set `CameraType` back to Custom. The hide test read `Workspace.CurrentCamera.CFrame`, which the camera module had moved, so the tag counted as clear of the HUD band and came back for the capture.
- **Fix.**
  - Project from the framing the code means (`f.camBase`), not from whatever the camera shows this frame.
  - While in focus, set the camera back to Scriptable every frame.
  - Before trusting a focus screenshot, check `BeamQA state` (`camType`, `billboards`).

## 2026-12-04 — Pets panel grid and detail view (spec rev 37)

- **Buttons added one feature at a time end up on no grid.** PET-01 had a filter row and an action column; EXH-01 added Release to the filter row and an info row with Best pets; PET-02 put Evolve on the card. Each fit its own space and together they shared no edge. Lay out a whole panel from one pure function and pin edges, widths and gaps in a spec, so the next button has to fit the grid.
- **A list of things needs a place to read one of them.** Cards held a name and a rarity; the owner could not see anything else about a pet he caught. Any collection screen needs a detail view before it gets more actions.
- **Save provenance when it happens.** The catch zone was known at the moment of the grant and thrown away; older pets can now only show "—". Store cheap facts (where, when, how) on the record the first time, even before a screen shows them.
- **Mistake: a layout pinned with fixed rects, but one block grew on its own.** The spec pinned every rect of the detail view, but the chips beside the model wrapped through a UIListLayout and could grow past their rect. The lines below started at a fixed y, so a third chip ("Small animal", added later) covered the Size value. **Fix:** anything whose height depends on text (chips, wrapped names, stat values) is measured (`TextService:GetTextSize`) and placed by the same pure layout. The next block starts under the lowest of its neighbours. The spec tests the longest strings on every frame, not just the rects.
- **Mistake: a layout class decided by size alone.** "Wide body, so a pane" held for the rects, but a tablet pane had room for the chips and no stat line. **Fix:** decide pane or page from what it must show: measure the worst-case content (longest name and chips, three lines) in the candidate pane and pick the page if it does not fit.
- **Mistake: a count with a fixed plural.** The evolve line formatted "%d more %s" with a plural name, so a count of 1 read "1 more Mossbuns". **Fix:** choose singular or plural from the count, and test the count of 1.

## 2026-12-04 — a size rule touches everything that draws the pet

- **Mistake (caught before commit).** Size classes made large and huge pets bigger than the old 3.6-stud cap. Two places silently assumed small pets:
  - The follower slot kept a pet's side only 1 stud from the owner's centre. Huge pets at size 2.6 went 0.7 studs into the owner's arm.
  - The re-freeze shell grows to the block's size, while a huge runner stayed bigger than its block.
- **Fix.** Before changing a world size, list every place that draws or positions the pet (runner, freeze shell, follower slot, pedestal, tags, ice silhouette, cards). Probe each at the largest size the pet can roll. Here:
  - The slot now clears the owner's arms (`PetLogic.FOLLOW_OWNER`).
  - The runner shrinks into its block while the ice grows.
  - Pets01.spec checks every species at every size.

## 2026-12-04 — a fit is only as good as the weld it was measured on

- **Mistake.** The heater grip was fitted twice to "the fist" from screenshots, and the owner's front-left view still showed the post below the fingers.
- **Cause.** Two unmeasured assumptions:
  - The fist box was guessed, not measured on the real hand.
  - The Tool weld was assumed to use the hand's RightGripAttachment. At spawn the engine often used a legacy C0 (0, -0.2, 0) instead. That moved the hand 0.12 studs sideways and 0.14 back, so the post sat at the fist's thin edge.
- **Fix.**
  - Measure the real hand in grip space (precise collision raycasts) and pin the model's limits to the measurement.
  - Read the live weld (`RightGrip.C0` against the attachment) on a fresh spawn, not only after a manual re-equip.
  - `HeaterTool.seat` keeps the weld on the attachment.

## 2026-12-04 — never stage while another agent's merge is open

- **Mistake.** Staged files (`update-index`, `git add`) while the coordinator's merge was in progress in the shared checkout. My commit stopped on conflict markers, but the merge commit picked up my staged changes (audit 2.6 landed inside 6ed4eb5).
- **Fix.**
  - Before staging or committing in a shared checkout, check `.git/MERGE_HEAD`, `CHERRY_PICK_HEAD`, `REBASE_HEAD` and `rebase-merge` / `rebase-apply`.
  - If any exists, wait.
  - The thaw agent's commit and staging scripts now refuse in that state.
  - Nothing was lost (verified file by file against the merge base).

## 2026-12-04 — engine tests: background loops move state between reads; grants leak into later tests

- **Mistake 1.** The R21 engine test read `Movement.lastValid` once, then yielded through two more hack steps before the return. The 5 Hz sampler runs in those yields. With the anchored root standing still, time refilled the slightly overdrawn budget, and the sampler validated a spot that had just failed. The return correctly went to that newer spot, 3.72 and 3.23 studs off the test's stale read (offline replay: off in 251 of 500 sampler phases).
- **Fix 1.**
  - Read state that a background loop owns right before the call that uses it, with no yield in between.
  - Step synthetic motion by real elapsed time, not a fixed 0.1 s, so a late frame cannot turn a hack step into a pass.
  - Prove the assertion offline against the real logic before claiming a code bug.
- **Mistake 2.** PurchasesEngine "grant handlers" granted the Starter Pack (heater 2, the Bound Lynx, `oneTime.starter`), Income Rush and a coin pack on the tester's live profile. It relied on the QA backup, which is restored only when the session ends, so the rest of the suite and the tester played with heater 2.
- **Fix 2.** Every engine test that changes the live profile saves what it changes and restores it outside its `pcall`, pass or fail, then refreshes what reads it (HeaterTool.equip, Exhibit.refresh, Sync.markDirty), as Upgrades.spec does.
## 2026-12-04 — a nil in a Luau list is a hole, not a value

- **Mistake (caught by Spark.spec before commit).** Evolution collected the three inputs' grades with `table.insert(grades, rec.sk)`. For a pet saved without a grade that inserts nothing, so the "missing counts as C+" rule silently dropped the input: F, C and a missing grade evolved to C instead of C+.
- **Fix.** Normalise before collecting (`SparkLogic.sanitize(rec.sk)`), and test the missing value in every position of the list, not only one.

## 2026-12-04 — place the HUD by the screen, not by the active input

- **Mistake (owner report, phone in the Device Simulator).** `HudController` passed `PreferredInput == Touch` to `HudLayout`, and relayout ran on every `PreferredInput` change. Pressing WASD dropped the touch keep boxes and the 2x2 rail fell about 130 logical px; the next tap moved it back. A tablet with a keyboard does the same.
- **Fix.** Placement (scale, chat width, keep boxes, caption floor, rail, Coins, toasts, Exit) uses `touchCapable` (`UserInputService.TouchEnabled`); `touch` (PreferredInput) only says which input is active. Ui.spec compares every placed rect for Touch and KeyboardAndMouse on each touch-capable frame.
- **Mistake 2 (ALB-01 AC7 judge).** Panels and the Daily card each saved and restored `GuiService.TouchControlsEnabled` themselves, and only when PreferredInput was Touch at open time, so in the simulator the thumbstick and jump button stayed drawn under the open card.
- **Fix 2.** One owner, `Logic/TouchHold`: windows hold a key, the controls are on exactly when no key is held, and a respawn re-syncs. Ui.spec checks switches, stacking, double closes and 200 random sequences.

## 2026-12-04 — a new income factor breaks every exact income test that did not run offline

- **Mistake (caught by the Studio suite after the QLT-01 merge).** Four engine tests failed: ARC-01-AC1 (catch Coins 44 instead of 43), PET-02-AC1 and EXH-01 (exact income), and Spark.spec's own remote-name check ("grade" inside "BuyUpgrade"). The offline sweep could not see them because engine tests skip without Play. Blocks spawned from `IceLogic.fixed` draw a random grade, and grants without one are C+ (x1.03, spec §5), so every pre-Spark exact Coins or income expectation drifted; ARC-01 passed only when the random grade happened to be C.
- **Fix.** Engine tests that pin pre-Spark numbers give their pets an explicit grade C (x1.00) or compare like with like (same `sk` on both sides); the remote check matches whole CamelCase words. A feature that changes a shared formula runs the full Studio suite before it is reported done, not only its own spec.

## 2026-12-04 — an economy model must not let the player pick from an unlimited shelf (ECO-02)

- **Mistake.** After the audit 2.3 fixes, the modelled player still chose the best block class every time from unlimited supply, so 50–80 % of its thaws were Large or Titan blocks that a real zone offers far less often. Prices fitted to that model would have been too high for real play; the same model also let three Birch Field Notes pay for the Heat Gun in under 40 s.
- **Fix.** Model the visible supply the way the server spawns it (30 prizes per zone, class caps, reroll on crack) and keep the old variants as report columns, so every model change shows its own effect on the zone times. Tune rewards against the earliest milestone they can reach, not only the late ones.
- **Mistake 2.** The spec edits were made as revision 41 while main moved to 42 in parallel.
- **Fix 2.** Merge main right before writing a spec revision and take main's header + 1 at that moment; keep spec edits as a script or diff so they can be re-applied.

## 2026-12-04 — place decor by its footprint, not by its centre; furniture follows the walks

- **Mistake (owner report, Birch).** Decor kept off the path by its centre's distance from the
  path's centre line (8 studs for 5-stud half-width paths), and cluster companions, `settle` nudges
  and the wall-keep pass moved props after that check. A drift with a 5.5-stud footprint lay across
  the path; offline, the layout had 57 props on or against a walkway.
- **Fix.** Walkways carry a `Walkway` attribute; PlacementLint measures each prop's ground footprint
  (parts below 3 studs, so a canopy may hang over a path) against every walkway, and a last pass
  (`Walkways.tidy`) moves offenders straight off or removes them. Check the final placement, after
  every pass that moves props, not the first draw.
- **Mistake 2 (owner report, lobby).** Lamps and benches were cluster companions, so they stood in
  open snow, faced anywhere and touched trees.
- **Fix 2.** Lamps and benches are path furniture: placed from a plan beside the walks
  (Architectural, steady spacing, benches facing the walk) and checked by lint rules (`reach`,
  `facing`, `tilt`, `touch`); never drawn from a scatter list.
- **Mistake 3 (owner report, Amber).** A rail track that started and ended in open ground read as
  broken. **Fix 3.** Both ends of a built line mean something (a buffer stop and loading platform, a
  tunnel in the wall), and where it meets a path it crosses it (a level crossing, no step).

## 2026-12-04 — a window built on its own drifts in size (UI size pass, spec rev 53)

- **Mistake (owner playtest).** The Away card was built early with fixed screen px (300 x 108, 16-22 px text) on a ScreenGui without the HUD's UIScale. Later windows (reveal, Daily, panels) moved to the scaled safe-frame pattern and grew after owner reviews, but the Away card was never revisited, so on a 1080p screen it was about half the size of every other window ("this little window is quite small"). Titles across windows ranged from 22 to 34 px and two secondary lines were 16 px on phones.
- **Fix.** One token module (`Logic/UiSizes`: tiers, title / body / caption sizes, button, close, gap, padding, corner) and one chrome helper (`UI/Dialog`: scaled host, plate, title, close). A new window starts from them, and `tests/UiSizes.spec` pins every window's tier, text sizes and button spacing on the HUD device frames, so the next window cannot pick its own numbers.

## 2026-12-04 — a grip judged from the wrong side (heater hold, five owner rounds)

- **Mistake.** Each round fixed the last complaint by removing visible grip (a shorter post, then a hidden one) and checked only side and front-left captures, so nothing ever showed fingers wrapping a handle, and the owner's raised palm-side view, where the fist looked empty, was never captured. **Fix.** Capture and blind-judge the owner's own complaint view first, design the part as the real object (a handle the fist swallows) instead of hiding it, and pin that view in a spec (`HeaterModels.OWNER_VIEW` raycasts on every tier).

## 2026-12-04 — a wing built as plates along separate bones crosses itself (Ice Wyvern, "what's with the wings")

- **Mistake.** The wyvern's membrane was two plates per side, each laid along its own bone direction (shoulder to elbow, elbow to tip) and pushed 0.05 off the bone plane, so the outer plate reached back past the elbow and crossed the inner one at another angle: pale slabs at odd angles from the side, and the far wing poking above the body as a "floating panel". The "dark box under the wing" was the tail crystal, a dark glass cube. The same pattern (each feather or plate placed on its own) gave panel overlaps of 0.11–0.62 studs on the drake, bat, griffin, phoenix, sphinx, starlight moth and seraph. Nothing checked wing panels against each other, and the offline renders were reviewed for faces and silhouettes, not for wings from the side and behind.
- **Fix.** A wing is one flat plane (`Kit.wingFrame`); every panel is laid in it edge to edge and the left wing mirrors the right, so panels cannot cross by construction. `tests/PetBuilder.spec` measures it on every winged species at two scales: SAT overlap depth between panels at most 0.02, mirror symmetry within 0.01, every wing part chained to the torso, span within the plan's width limit, and a `WingL`/`WingR` rig group pivoting at the shoulder; a synthetic model proves the checks catch crossing, lopsided and loose panels. Judge every wing change blind from the side and behind, not only the card view.

## 2026-12-04 — mirrored pieces placed one by one come out lopsided (hootlet's eye plates, beaver's legs)

- **Mistake.** Four causes, none of them checked. (1) The z-fight guard in `Kit.add` moves a new part's face off any plane it shares with an earlier part, so the second of two twins that meet at the middle (the hootlet's face disc plates, the beaver's feet, the halo bars, the corona) was nudged and the first was not. (2) Scattered pieces were hand-placed lists marked "irregular on purpose" (spots, quills, moss, wool, crystals, scales, pebbles, scutes), with sizes varying by list index, so one side always differed. (3) Loops that turn one way (jelly tentacles, octopus arms) and crests with different numbers per side cannot mirror. (4) No test compared the two halves, and the blind judge was asked about cuteness and broken parts, never about symmetry. Before the fix 56 of 120 species had unmirrored parts.
- **Fix.** `Kit.pair` lays each right part on the exact mirror image of its left twin; `Kit.sides` builds placement lists from the centre line and one side; `Kit.loop` pairs mirrored bars. Deliberate one-sided parts carry a `OneSided` reason from a closed list. `tests/PetSymmetry.luau` checks every species at two scales and in every variant (0 of 120 flagged after), and the pet-audit export reports it per species. Ask the visual judge about symmetry explicitly. Place pieces that must stay apart by a point on the box, not a direction (a direction crowds twins together on a low body). When a redesign is judged worse than the look it replaces, go back to the earlier look and record the item as open.

## 2026-12-04 — followers out of the thaw view (FOL-03, R41)

- **Mistake.** The first return walk never ended: the separation pass pushed every non-focus follower out of the owner's arms band using the box's current yaw, but a returning pet faces its walking direction, not the heading the formation slots are laid out for, so the push held it about a stud short of its slot for ever. **Fix.** Only pets in `follow` mode take part in the separation; a pet walking to a focus spot or back keeps to its own way.
- **Mistake.** The chase rule ("no follower ahead of the walking direction") measured 2.4 and then 10.8 studs ahead. Two causes: the leash ran after the clamp and pulled a pet forward again, and the probe sampled on Heartbeat, after the physics step had already turned the humanoid's velocity, so it compared the last drawn frame with the next frame's direction. **Fix.** The clamp is the last transform before `PivotTo` and uses the whole box's front along the walk; the probe samples inside the controller's own render step (what is drawn). After both: worst front -0.50 studs over 170 samples with 12 sharp turns.
- **Mistake.** Entering a block from behind found no spot for the huge follower: 158 of 160 candidate floors were "missed", because the floor came from the character's height where it pressed Thaw (on a fence or a slab), not from the thaw spot. **Fix.** `focusOn` raycasts the floor under the thaw spot. `FollowerQA spotStats` counts floor misses and the first blocking part per candidate box; use it before tuning distances.
- **Mistake.** Every engine check passed (no follower part on any sight line, every box 0.5 studs behind the face plane), yet the first judged screenshots scored 2-4: follower name tags floated over the face, the heater and the head; pets behind the clear ice showed through it; a small pet stood right behind the character's legs. A sight line ends at its target, so it never sees what stands behind the target, and billboards are not parts. **Fix.** Spots are also checked against the focus camera's screen (`FollowFormation.keepRect`: the block with its depth and the character, plus a margin) and `FocusClear` hides any follower with a drawn part on that rectangle; every follower tag is off for the whole focus. **Rule.** For "never block the view" test the screen area (projected boxes), not only rays to points, and look at the images before calling it done.
- **Note (Studio checks).** In this game `Humanoid:Move` from `execute_luau` does nothing (there is no PlayerModule; the game's own controls own the character), while `Humanoid:MoveTo` works. Server runner parts live in `Workspace.World.Runners` (a Part per runner), the client's runner models elsewhere. `thawBlock` twice at the same spot stacks two blocks; restart Play for a clean set. `robloxstudio-qa capture_screenshot` writes every image to the session's `tool-results` folder, which is how review images reach `art/review/` without passing through the main context. The beam aims at the mouse, which in Studio captures sits off the view: BeamQA `aim` points it at a face point. The Titan block needs the Flame Lance (heater tier 4: QA `set heater 4`). `require` from `execute_luau` gets its own module copies, so read live client state through the controllers' QA BindableFunctions.

## 2026-12-04 — a trace that measured position, not motion (spec rev 66, TRC-01)

- **Mistake (owner report).** Moving almost anywhere near the lines still thawed the block. Rev 24 fixed *where* the heat was drawn (never ahead of the beam) but still paced progress by the heat and only gated it by the beam's position near the head, with a tolerance that grew without a cap (0.55 + 0.04 per level, x 1.5). The unit tests checked single frames (a point ahead advances, a point off does not), so a still, circling or random beam was never tested over time. **Fix.** Progress comes from the beam's own motion along the seam, in order, inside a capped corridor (traced front), and the heat follows that (heat front); the server checks marks the beam left along the seam. **Rule.** For any skill mechanic, test the abuse inputs as whole sessions (still, wiggle, circles, chaos for 30 s, a straight stroke, a jump to the end) next to honest players in a closed-loop sim, and gate on both (`trace_sim --check`: honest players finish with 0 refusals, chaos never does).
- **Mistake (while building).** Three tighter rules each looked right on paper and stalled honest players in the sim: an alignment gain broke under finger noise, a local-stretch projection stuck on zigzags, and a server "order" check refused 13 legit reports. A "moving towards the projection only" guard made touch players up to 26 % slower (p10 0.74 of the R14 time). **Fix.** Keep the simple catch-up rule (at most 1.2 x the beam's motion towards its projection) and bound its slack instead (LEAD 0.5, the landing window). **Rule.** Every rule change runs the full sim before it stays; report the honest players' time against R14, not only the abuse numbers.
- **Mistake.** The offline runner could not load specs that call `game:GetService("Players")` at the top, so the engine-skipping specs (Seams) never ran offline. **Fix.** `lune_env` emulates `Players` with no players; the engine tests skip themselves as in Studio Edit.

## 2026-12-04 — one place per pet and several followers (FOL-01, R40, schema 3)

- **Mistake.** The first version-3 migration step rebuilt `followers` from the old `follower` key on every run, so a second run (a profile saved as version 3, then loaded through the same step by a test or a retried load) would have emptied the list. **Fix.** `PlaceLogic.migrateFollower` leaves a profile with no `follower` key and a `followers` list alone (it only normalises `followSlots`); Data.spec loads every fixture twice through `Migrate.run` and `sanitize` on a copy and expects the same result and no repairs. **Rule.** Write each migration step so that running it on its own output changes nothing, and test that.
- **Mistake.** The walking formation reported a medium pet "crowded" next to a large and a huge pet at size 2.6: the line order (biggest on the rearmost line) put the huge pet on a rear diagonal and the large one on the other side, which walled in every spot within 12 studs, and the sides are closed too because a centre may not be ahead of the owner. Engine checks never placed those three together. **Fix.** `FollowFormation.layout` rotates and mirrors the line assignment in a fixed order until every pet has room; 3,000 random sets of 1-5 pets (any species, sizes 0.8-2.6) gave 0 crowded layouts. **Rule.** Stress packing code with random mixes of the extreme sizes, not only the hand-picked sets.
- **Mistake.** Splitting the pet actions into the place row and a second row (Follow / Base / Store over Lock / Evolve / Release) left 4-40 px of stat lines on landscape phones (bodies 184-227 px tall), which the owner already reported once ("I can't see the stats"). **Fix.** A detail view under 300 px tall puts the six actions in one row when they fit (place buttons first); taller views keep two rows. The layout test checks both.
- **Mistake.** Old fixtures had a pet on show and following at once ("On show (slot 2), Following"); under R40 that state cannot exist, so tests built on it checked nothing real. **Fix.** Every such fixture now has one place per pet (11 specs swept); a profile field rename is a search over `tests/` as well as `src/`.
- **Note.** Specs that should also run offline (`tools/sim/run_specs.luau`) must get engine services (`Players`, `HttpService`, `ServerStorage`) inside the engine test, not at the top of the file, or the whole spec fails to load in Lune.
- **Mistake.** The formation passed every unit check, yet the first two-minute Studio walk measured a follower 1.06 studs from the owner's root (inside the 2-stud arms band) and two boxes overlapping by 2.2 studs. The leash guard ran after the separation pass, on the drawn point, and measured in 3D from the root: every jump raised the root, so the guard pulled every follower in under the owner, along its own radius, into the band and into each other. **Fix.** The leash now runs on the follow state before the separation (the separation has the last word) and measures from the owner standing on the pet's floor, so a jump does not count. Measured after the fix: nearest edge 2.15 studs, overlap 0, farthest edge 10.8 (5.5 with room). **Rule.** Sample a formation in the frame it is drawn (a hook called after the draw, not a thread resumed on RenderStepped, which can run before the draw and sees the owner one frame ahead), and measure the drawn models, not the state before the last guard.
- **Mistake.** A huge follower (14 x 16 studs at size 2.6) standing behind its owner held the default camera inside its body: the screen was a white wall. Followers' parts do not take part in camera occlusion (CanQuery off), so nothing moved the camera. **Fix.** `FocusClear.walk`: outside the thaw focus, a follower whose box is within 3 studs of the camera is hidden and one on the camera-to-character line fades to 0.85 (10 passes a second). A faded body that close still covered half the screen, hence hidden, not faded. The first judged formation shots still scored clutter 2: a huge pet beside the owner, not on the line and not near the camera, took 40-60% of the default view and hid the tutorial arrows. A follower whose box covers more than a quarter of the screen now fades to 0.6 while walking (Invisicam-like). **Rule.** For crowds of big followers judge the default camera view, not only the numbers; screen share is the measure.
- **Note.** The Studio MCP `execute_luau` puts the camera type back to what it was when the call began once the call ends (console: "The execute_luau changed camera type. Resetting from ... back to ..."). A camera left Scriptable by an earlier call therefore snaps back to Scriptable after a call that set it to Custom. It is the tool, not the game: only BeamController writes `CameraType`, and only in focus. Check `BeamQA state` before calling a Scriptable camera a game bug.

## 2026-12-04 — follower formation after the wing merge (FOL-01, FOL-03 follow-up)

- **Mistake.** Two FollowFormation guarantees were only tested on today's biggest species, so a model change broke them unseen. The wing and symmetry merge (79ee855) made the Inky Octopus 0.09 studs shorter (6.24 x 6.23 to 6.24 x 6.14 at size 2.6), and five of them left one pet 10.9 studs out (EDGE is 6). The layout kept the first try that merely stayed within EDGE_MAX; a sweep over five equal footprints on a 0.3-stud grid up to 6.3 studs found 31 of 441 sets without room, 10 of 400 random small mixes, and one random big set with two pets closer than GAP. **Fix.** `layout` now falls back to a packed shape built from the footprints themselves (beside right, beside left, behind, behind right, behind left, each clear of the earlier ones by construction) whose edge bounds hold for any sizes: at most 5.2 studs for sides up to 6.3 (five tiny or small pets have room) and 11.3 for 14.3 x 15.6 (every huge species within EDGE_MAX). The spec now checks the class footprint ranges as boxes (441 grid sets and 300 random mixes), not only named species. The worst layout time in the sweep fell from 1351 ms to 120 ms, because crowded big sets no longer rotate through every line try.
- **Mistake.** A focus spot exactly GAP from another follower was accepted (strict `<` in doubles), then stored as a world CFrame. Vector3 is single precision, so the stored boxes came back 1.06e-6 studs short of GAP (FOL-03-AC1 "two follower boxes overlap"). The new footprints happened to land two candidates exactly on the boundary. **Fix.** `FollowFormation.SLACK` (1e-3 studs) is added to every clearance chosen in face space (pet to pet, block sides and back, the face plane). Any check that a value computed in doubles survives storage in a Vector3 or CFrame needs a margin larger than float32 rounding at that distance from the origin.

## 2026-12-04 — follower size cap (spec rev 65, FOL-04)

- **Mistake.** The new `PetLogic.followTarget(speciesId)` (the follower's class target) was silently replaced by the existing `PetLogic.followTarget(ownerPos, heading, shape)` defined further down the same module, so every call failed with "attempt to index nil with 'X'" inside the position helper. Luau gives no warning for a second `function M.name` assignment. **Fix.** Renamed to `followClassTarget`. Grep `function Module.name` across the module before adding a public function.

## 2026-12-04 — followers grow back when stopped (spec rev 67, FOL-04)

- **Back easing pops at 0.3 s.** The standard ease-out-back (1.70158) moves 24 % of the whole change in the first 60 FPS frame of a 0.3 s tween, which reads as a pop. **Fix.** A quartic with slope 1.5 at the start and 0 at the end (peak 7.7 % past the target) keeps every frame under 15 %. Measure the largest per-frame step of any short tween, not only its peak.
- **Debounce on a smoothed speed.** The follow's smoothed owner speed (rate 12/s) stays above 2 studs/s for 0.15–0.2 s after a key is let go, so a 0.25 s move debounce let a 0.1 s tap at the top boots speed (29.5) switch. **Fix.** 0.3 s, with a unit test that feeds taps through the same smoothing at the base and top walk speeds.
- **Switching layouts and leashes.** Two formations (moving and full boxes) put a pet's slots at different distances; a leash computed from the current slot alone would snap a pet in the moment the layout switches. **Fix.** Both leashes (the follow step's and the leash guard's) allow the farther of the pet's two slots.
- **ScaleTo is absolute.** `Model:ScaleTo(k)` sets the canonical scale relative to 1, not relative to the current size. PetBuilder bakes its scale into the parts (GetScale stays 1), so the follower can ScaleTo the factor over its built size; a model that had been ScaleTo'd at build time would need its build scale multiplied in. BillboardGui offsets are set explicitly after ScaleTo since the docs do not say whether it scales them.

## 2026-12-04 — the thaw trace in Studio (spec rev 66, TRC-01 Studio phase)

- **Mistake.** Offline green, Studio red: Lune computes in float64, but Studio's Vector2 is float32, so exact compares of the traced front after a leave or a lift failed in Studio (TracePath.spec) and a float32 replica of the heat lag found refusals Lune never showed. **Fix.** Those checks compare with `close(..., 1e-5)`; the Studio suite runs before a Logic change is called done. **Rule.** Any value that passes through a Vector2, Vector3 or CFrame is float32 in the engine; offline specs must allow for it.
- **Mistake.** The client sent the newest MAX_MARKS marks per report. After a hitch (a lost report, high ping, a low frame rate) the backlog was longer than one report, the oldest marks were skipped and the server refused with "gap" (Beam.spec heat lag, 1 failure in Studio). **Fix.** Marks go oldest first (`TraceLogic.marksFor`), the head reported is capped at the marks sent (`reportHead`) and the seam stays dirty so the rest goes next tick.
- **Mistake.** The server set a seam's clock to `now` on every accepted report, so a backlog sent in parts lost the time the first part did not use and the next part failed the speed check. **Fix.** `TraceLogic.seamClock` carries the unused time forward (idle time stays capped by the gap). **Rule.** A rate check over partial reports needs a clock that advances by the work accepted, not by the report time.
- **Mistake (harness).** The Studio harness placed QA blocks on a downward raycast that hit a tree canopy, so a block sat 40 studs up and focus never confirmed ("not confirmed", the player 38 studs away). **Fix.** The ground probe includes only the zone's ground parts and checks a clearance box. Also: medium blocks need heater heat 10 (QA `set heater 3`), so "enter refused" there is the heat gate, not a bug; and the harness's "seam done" must use `TraceLogic.DONE` (0.02), not 1e-3, or a finished seam looks stuck.
- **Note.** The Studio MCP JSON result drops the hash part of a table that also has an array part; return tables with string keys only.
- **Mistake.** Listed Creator Store lengths were wrong for three of the first picks (13.9, 1.7 and 3.0 s measured), and the chosen shatter is silent for its first 0.12 s. `PlaybackLoudness` is 0 in Edit mode. **Fix.** Pick by measured `TimeLength`, measure the loudness envelope in Play, and skip a silent lead-in (`SoundBank.start`).
- **Mistake.** The thaw feel met the spec on paper (heat sparks, crack shards), but the first visual review of recorded clips saw no sparks (0.07-stud particles) and no crack: the camera cut back to the view from before focus in the same frame and the shards flew off screen. **Fix.** Larger sparks that drift up; a cracked block hands the camera back facing the block (the default camera keeps the look direction it is handed, checked in Studio). The second review still saw white specks, the block vanishing with the cut and a return marker one segment ahead of the ember (three similar balls). Second fix: warm sparks; the focus view holds 0.35 s on the burst while the controls come back at once; the marker sits where the glow ends and stands in for the ember. **Rule.** Judge an effect from a recorded clip at phone size, and check what the camera shows in the frames right after a state change (crack, exit), not only the effect's own code.
- **Mistake.** Facing the cracked block put the pet straight behind the player's head: the default camera always centres the character, so whatever it "faces" sits behind it. **Fix.** The handed-back view looks 25 degrees beside the block (runner on screen 132/132 frames, never behind the head). **Rule.** To show something with the default camera, aim beside it, never through the character.
- **Mistake.** An engine test forged an off-line mark by shifting it two corridors sideways; on 2 of 16 random blocks the shifted point landed back on the bending seam inside the server's mark window (an honest mark), so the test failed about 1 run in 6. **Fix.** The test picks a shift that is off the whole seam. **Rule.** A forged input in a test must be checked to really be forged on the generated geometry; and a flaky engine test gets a probe over many seeds before anyone touches the server.
- **Note.** QA `runTests(uid, match)` copied only the matching specs, so a spec that requires a helper module (TraceMarks) failed in a subset run; subsets now copy every non-spec module too.
- **Note.** In multi-client Studio tests an unfocused client renders at about 15 fps (Heartbeat still 60); timings from such a client are not player timings.
- **Mistake (rev 68).** The rev 66 anti-chaos gate ran chaos at the plain heat rate, but in the tracer the heat rate is what holds chaos back (the trace may lead the heat by only 0.5). So the gate never saw the pass's ×1.25 or a fast heater: chaos completes 26–32 of 300 blocks in 30 s there, against the 1 % the gate implied. **Rule.** An abuse gate runs at the worst realistic setting of every input the defence depends on, not only the one under review. Also run it on enough blocks: `maxtol` is 1/100 at 100 blocks but 10/300 at 300.

## 2026-12-04 — follower layout cost (coordinator review of rev 67)

- **Mistake.** Rev 67 doubled the follower layout (moving and full boxes) and reported 41–246 ms per relayout as acceptable because it ran "only on changes". Any synchronous client work over a few milliseconds is a visible hitch, and a phone is several times slower. **Fix.** Profile first (99.5 % was one routine: a 0.1-stud scan running the full fit check at every point), prune it with exact interval maths, prove the result is unchanged against the plain scan, then time-slice what is left (coroutine jobs, 2 ms a frame, provisional formation meanwhile). Budget every client computation per frame, not per call.
- **Proving an optimisation exact.** Keep the old path behind a flag (`FollowFormation.PRUNE`), dump both outputs over a large corpus once, and keep a smaller comparison in the spec. Shrink pruning intervals by a tolerance so floating-point edge cases fall back to the exact check instead of being skipped.
- **Yielding inside a pure module.** A module-level slice deadline plus `coroutine.isyieldable()` lets the same code run synchronously (`layout`) or sliced (`layoutJob`); keep the checkpoints only where no shared scratch state is in use, since another job may run between two resumes.

## 2026-12-04 — FTUE first two pets (FTU-01) and follow slots (FOL-02)

- **Mistake.** `lune run tools/sim/run_specs.luau Analytics` printed "passed 0, failed 0, skipped 0" and looked like a pass: the runner matches module names, so a spec name without `.spec` selects nothing. **Fix.** Always pass `Name.spec`; read 0 passed as "nothing ran", never as green.
- **Mistake (caught before commit).** A funnel step logged from a `Rewards.onGranted` hook ran before the caller logged its own earlier step: Rewards starts hooks with `task.spawn`, which runs them at once, inside `Rewards.grant`. In an instant crack the hook's FirstPet filled in TraceCompleted (the funnel logs skipped steps), so Ice's own TraceCompleted call no longer logged and its `FtueT_TraceCompleted` timing was lost. **Fix.** The hook `task.defer`s the step. Code that must run after the caller's next lines cannot rely on `task.spawn`.
- **Note.** The conservative text estimate (`UiSizes.estimate`, 0.6 em) wraps the 42-character catch chip into three lines on the 320 px portrait frame (two with the measured 0.38-0.45 em). Specs that bound line counts with the estimate need a frame-dependent limit; the real wrap is checked in Studio.
- **Mistake (found by the first Studio run).** Rewards.grant set the first pet following and relied on `Exhibit.autoFill` to publish it, but autoFill publishes the base only (`publish`); the `Followers` attribute comes from `publishFollower` (`Exhibit.refresh`, join, place). Offline specs passed because they model the profile, not the attributes clients draw from. **Fix.** A grant that made a follower calls `Exhibit.refresh`; the engine test checks the attribute. Read the publisher before trusting a comment about what it publishes, and give each engine expectation a label (a bare `expected true, got false` does not say which check failed).
- **Mistake.** The FOL-02 engine test sent seven requests at once with a burst of 6, and Guard checks the rate before the argument specs, so the seventh came back "rate", not "args". **Fix.** A fresh bucket before the seventh.
- **Same bug, second log.** The FOL-02 engine test counted new BuyUpgrade refusals from `#Upgrades.rejections(p)`, a ring of the last 20 (`Upgrades.LOG`), so it had the PetFollow defect below. **Fix.** It lifts `Upgrades.LOG` while it runs and restores it after.

## 2026-12-04 — PetFollow engine test failed on a second suite run (FOL-01-AC2)

- **Mistake.** The test read new refusal reasons as the entries past `#Pets.followRejections(p)`, but the log is a ring of the last 20 (`Pets.FOLLOW_LOG`). One run of the test leaves 14 entries, so a second run in the same Play session filled the ring during the forged batch, and the trade batch replaced two old entries at the same length: "trade,trade" came back empty. **Fix.** The test lifts the cap while it runs and restores it after. Any test that counts from a length into a capped or ring log must clear or uncap it first; run engine suites twice in one session to catch shared state.

## 2026-12-04 — FOL-02 / ICE-05 / FTU-01 Studio pass

- **Mistake (game).** The FTUE toast "... is waiting in Birch" also showed on the trail to the second block, which starts inside Birch, so it told a player in the zone to go there. **Fix.** `guideTo` shows the toast only from outside the zone it names (8b17439); the chip and the arrows already say enough. Verified at runtime: the toast fired on the first trail from the hub (0.1 s), never on the trail to block 2.
- **Mistake (reading the sim).** The timed desktop run reached the Heat Gun at 116.3 s against a sim window of 45-110 s (median 49 s), and the first suspect was FTU-01. The sim's gated column counts Field Notes (ZON-03, not built), picks the best-income block every cycle and does not model walking between blocks. With notes off the sim says 59 s; a phone run on best-income blocks with no idle took 134.9 s because the Uncommon and Rare blocks were 64-92 studs apart. **Fix.** `economy_sim` reports an ungated "current build" column (f) next to the design gates (coordinator decision). Compare a playtest with what the build pays, not with the design target, and remember that the model has no walking time.
- **Mistake (UI gap, found by the visual review).** The FTUE chip sat 6 px under the Coins pill: the gap was a literal `+ 6` that predates the owner's 12 px rule, and FTU-01 reused it without measuring. **Fix.** `FtueController.CHIP_GAP` = 12, used for the chip position and for the toast reserve. Measure a gap from `AbsolutePosition` and `AbsoluteSize` on the phone frame (pill bottom 52 px, chip top 58 px) instead of trusting a constant.
- **Harness: chips last 4-6 s and a turn costs 3-16 s.** A chip captured in a later tool call is usually gone. **Fix.** Put the poll (wait for the chip text, then 0.7 s for the reveal card's 0.2 s out beat) and `screen_capture` in one tool batch.
- **Harness: client-side teleports.** `Character:PivotTo` from a Client `execute_luau` is a move the server's Movement check refuses: it returns the character to the last valid position, Ice logs trace refusals "moved", and focus ends within a second. My "caught" check (no runner after 3 s) passed anyway. **Fix.** Move the character with QA `teleport` (a server move that restarts the movement check), and check the result by the freed count, never by a missing runner.
- **Harness: a scripted trace stalls at a seam's end hook.** The last points of a seam turn back, so a beam held past the tip projects behind the head and the head stops (0.93 progress for 40 s). **Fix.** Drive from the live head (`seams[i].head`) in steps of 0.06 face units, never from a cursor the driver keeps itself.
- **Harness: the route lookahead.** A MoveTo point under 1 stud ahead counts as reached, so the character never walked. **Fix.** A distance lookahead of 5 studs along the GuideQA route, with a jump when stuck for more than 0.6 s.
- **Harness: where the QA hooks live.** FtueQA, GuideQA, BeamQA and FollowerQA are in PlayerScripts; HudQA is under `PlayerGui.Hud`.
- **Suite leftovers on the client.** A spec's Ember block event leaves an "ember" guide trail on the client after `runTests`. FTUE never replaces another trail, so an FTUE run right after the suite showed no FTUE trail at all. **Fix.** Stop the guide (GuideQA `stop`) or restart Play before FTUE runs that follow the suite.
- **Long QA sessions: a camera left Scriptable after respawns.** After hours of framing captures with a Scriptable camera, every respawn in that Play session left the camera Scriptable and frozen. A fresh Play session did not reproduce it under seven conditions: a plain respawn; after focus enter and exit; after a capture; after a manual Scriptable/Custom switch; after the A06 simulator on and off; after setting CameraSubject; after freshJoin and two catches. The cause is not found, and nothing points at game code. **Fix.** Restart Play before timed or visual runs that follow camera experiments, and bisect camera bugs with a `CameraType` change signal that logs time and focus state.
- **Polling the server during `runTests`.** A Server `execute_luau` that waits in a loop while the suite runs fails with "Target is not reachable". **Fix.** Poll with instant reads of `_G`.
- **Shell tool lost mid-session.** The env file that hooks append to grew past the Windows command-line limit, so Bash refused every command, including git and node. Commit at each milestone so a restart costs nothing (see the studio's env-file lesson).

## 2026-12-04 — The pet in the ice shrank on approach (P0 item 2) and the ice pump timer (Codex B9)

- **Mistake.** The far level of detail matched the near model "by the world-size measure": one scale that made the generic silhouette's largest side equal the pet's. A generic shape keeps its own proportions under one scale, so the largest side matched and everything else did not: a flat lizard's far quad stood 4.6x the lizard's height, and the swap at 90 studs read as the pet shrinking. The spec only checked that the far shape stayed inside the hold box and was "no bigger than the match", never that it equalled the near model. **Fix.** Stretch the stand-in per axis to the near model's box and test both tiers' real part boxes across the whole catalogue (`tests/IceSilhouette.spec`). **Rule.** A level-of-detail stand-in is checked against the model it replaces on every axis and the centre, for every asset, not on one measure.
- **Note.** Turned pieces (wings, fins, flukes) under a per-axis stretch are no longer boxes; `Silhouette` keeps the stretched long side and squares the rest (Gram-Schmidt), and the fit rescales by the measured bounds (3 steps: 8 % -> under 0.1 %). The fit is linear in the box, so it is computed once per species and multiplied by the world scale.
- **Mistake (Codex audit B9).** The ice pump timed only its build loop; the backlog was rebuilt and re-sorted every frame before the timer started, so `peakFrameMs` could not show it. **Fix.** Rank when the backlog changes and time the whole per-frame function. **Rule.** A per-frame cost counter starts at the top of the frame callback.
## 2026-12-04 — follower shrink lag and the Studio camera harness (spec rev 71, FOL-04)

- **Mistake (design).** Rev 67 tuned the motion debounce (0.3 s / 0.35 s on a speed smoothed at 12/s) so a single key tap would not switch, and reported the tween length (0.3 s) as the change time. What the player sees is input to first changed frame: 0.28–0.32 s for the shrink and 0.53–0.55 s for the grow (Studio, keyboard), which the owner called "works with a delay". **Fix.** Rev 71 reads the own player's intent (`Humanoid.MoveDirection`) with a 3-frame wait and tweens of 0.15 / 0.18 s. **Rule.** Time a reaction from the input to the first changed frame, and weigh a debounce against what it costs every normal press, not only against the edge case it suppresses.
- **Note (engine, Studio check).** `Humanoid:MoveTo` walks leave `Humanoid.MoveDirection` at zero for the whole walk (scripted walks, click-to-move, the QA route walker). On a key press MoveDirection and a root speed of 12 studs/s appear in the same frame; on release the root falls under 2 studs/s one frame after MoveDirection drops. So intent needs a raw-speed fallback (`FollowSize.intentOf`), and the rev 67 lag was the smoothing plus the debounce, not the physics.
- **Mistake (harness).** The open lesson "a camera left Scriptable after respawns" has its cause: the Studio MCP `execute_luau` restores at the end of each call the camera type it saw at the start (console: "The execute_luau changed camera type. Resetting from Custom back to Scriptable"). A call that starts in Thaw focus and exits it (BeamQA `exit`) hands the camera back as Scriptable, and it stays so through respawns. **Fix.** Exit focus and then fix the type after the call returns (`task.delay(0.5, function() camera.CameraType = Enum.CameraType.Custom end)`), or enter and exit focus in calls that start outside focus; read the console for that line before blaming game code.
- **Note (harness).** A Thaw focus can re-enter on its own when an `[input] Thaw` arrives while the player stands next to a QA block, so a "focus still on" after BeamQA `exit` may be a new focus, not a failed exit; check the console.
## 2026-12-04 — Aurora rework (WTH-01 visual debt)

- **Measure a texture before tuning the beam that shows it.** The aurora texture's body was turquoise (0.17, 0.92, 0.83), and its light rose over only 6-25% of the strip. The rig drew it at about 3.6x Brightness (pleat 2.3 plus glow 2.6 at half weight), which clipped G and B to 1: cyan over emerald, and the soft ramp squeezed into a hard lower line with dark sky under it. **Fix.** Column means of the PNG went into `tests/Aurora.spec`. The summed additive layers stay under 0.95 per channel, the colour comes from a tint that multiplies the measured profile (blue down for emerald), and a wider glow layer softens the edge.

## 2026-12-04 — FOL-04 Studio slot ended with gaps

- **Mistake.** The Studio run followed my own checklist in HANDOFF, not the AC's given/when list, so a camera turn and a mixed follower set (both in FOL-04-AC3) were never taken, and `IceController.stats().peakFrameMs` was not read before Studio was handed over. The runner and ice-LOD clips were framed by the movement code rather than aimed, so the visual reviewer could not judge them. **Fix.** The items are listed in HANDOFF and the FOL-04 block reason for the next slot. **Rule.** Before leaving Studio, tick every given/when phrase of the AC and every coordinator side request against a recorded number or clip; aim the camera at the subject (Scriptable, clear sight line) for every clip meant for a verdict.
## 2026-12-04 — Codex audits A and B, fix agent (A3, A5, A7, A8, A9, A11, B5, B7, B10, B13, B14, B17, B18)

- **Mistake (A3).** `Wallet.add` wrote Coins, then raised on a malformed `stats.coinsEarned`, and analytics ran inside the same call. A coin-pack `apply` that raises leaves the receipt pending, so the pack could pay twice. **Fix.** Check everything first, then write Coins and the counter together, then run analytics and sync in a `pcall`. **Rule.** In an all-or-nothing grant, commit last and never let an after-commit side effect raise.
- **Mistake (A7).** `Migrate.sanitize` iterated `exhibit` as a table, so a scalar kicked the player on every join. **Fix.** `repairExhibit` checks the container's type, then its keys, ids and duplicates, before any repair that reads it. **Rule.** Normalise a saved container's type before iterating it, and before the repairs that depend on it.
- **Mistake (B5).** `FollowerController.holdOwn` only defers rebuilds, and the FTUE hold began with a chase. An instant release has no chase, so the follower was drawn before the hold started. **Rule.** A hold that only defers must be on before the data it holds can arrive; derive it from state, not from the event that usually comes first.
- **Mistake (B7).** The popup tests checked the card against the rail and the touch keep boxes, the rects the placer already avoided, so a card over the Coins pill passed. **Rule.** Test a placement against every fixed HUD element on the frame, not only the placer's avoid list.
- **Mistake (B14).** A layout fix for an owner complaint (six actions in one row on short pages) drifted from GAME_SPEC §8 without a revision. **Rule.** When a layout fix departs from the spec, keep the spec with another layout (here, a scrolling page) or revise the spec in the same change.
- **Mistake (B17).** The material audit looped over the areas it found, so an empty World passed. **Rule.** An audit first asserts the population it expects (areas, roles, counts above zero); nothing to check is a failure, not a pass.
- **Note (A9).** Rejection hooks now get a count, so a hook that logs per call must add `count` entries (capped at its ring size). Engine tests that read a refusal log right after a burst call `Guard.flushDrops(p)` first.

## 2026-12-04 — Followers/QA agent, offline round (rev 72, audit B6, B8, B11, B15a)

- **Mistake.** The coordinator said "merge main first"; I merged only before the docs commit, after four code commits. It merged cleanly this time, but a conflict in GAME_SPEC or features.json would have landed on finished work. **Rule.** `git merge main` is the first command of every round, before any edit (AGENT-RULES), and again before the final commit.
- **Mistake.** A `python -c "..."` patch in Bash carried Markdown backticks inside double quotes; the shell ran them as command substitutions and wrote a mangled HANDOFF (restored from HEAD). **Rule.** Patch text with backticks from a script file (here under the ignored `build/`) or a single-quoted heredoc, never inside a double-quoted shell argument.
- **Note.** Text width at a floor can be measured offline: the fonts Studio ships (`%LOCALAPPDATA%/Roblox/Versions/*/content/fonts`) carry advance widths (hmtx), so a layout spec can check each label against measured widths instead of an em guess. That showed "Tomorrow" (84 px at 18 px) could never fit a 76 px landscape tile.

## 2026-12-04 — SHP-02 / SHP-03 shop and VIP daily

- **Mistake: paid offers inside a progression panel.** The feature text said "offers next to the beam
  upgrades", so the Shop put a "Faster thawing" section with Wide Beam and Double Heat ("Soon") under
  Beam Width in Upgrades. The owner: "що це за wide beam і double heat? нахрена це тут." (what are
  these, why the hell are they here). A placeholder pass card in a Coin panel reads as clutter and as
  a sales pitch. **Rule.** Shop offers never go inside another panel; Upgrades holds only Coin
  upgrades. Contextual offers are world prompts at the thing itself (locked pedestal, kiosk) or the one
  dismissible Starter Pack chip. Read "next to" in a plan as a question for the owner, not a layout.
- **"Exact amount shown" needs the server to round, not the label.** `Format.short` truncates (41,234
  -> "41.2K"), so a coin pack or a VIP reward computed to the Coin could never be shown exactly. **Rule.**
  Amounts a card promises are rounded on the server to what the short format shows exactly
  (`DailyLogic.nice`), and a test parses the shown text back. That test compares with a relative
  tolerance: `4.1 * 1e9 ~= 4.1e9` in floating point, which first looked like a display bug.
- **A pass can look owned during a free trial.** Since 2026-12-02 `UserOwnsGamePassAsync` is true for a
  trial; the passes guide says to check `GetPassOwnershipAsync(...).Owned` before saved rewards (the
  VIP daily Coins), but the engine API reference does not list that method yet. **Rule.** Check once
  that the method exists, call it through an `any` cast, treat an error or an answer without a boolean
  `Owned` as no answer and fall back to the pass check (no retry of an error that cannot change), and
  keep trials off for passes with saved rewards until the method is confirmed in Studio.
- **The centre column is not always there.** On a narrow desktop window (560 x 800) the chat and the
  player list leave the HUD centre column 94 px wide, on a Fire HD 10 273 px; a card placed "under the
  toasts" in that column had no room for a single line. **Rule.** A new HUD card is laid out by a pure
  function tested on all 13 HUD frames, and falls back to the open area under the chat and the player
  list (clear of the rail and the touch controls) when the centre column is too narrow
  (`Logic/NotesLayout.zoneCard`).

## 2026-12-04 — TRD-02 trade journal (Trade agent)

- **Mistake (protocol).** The journal checked "did a player leave?" before the pendingTrade save
  step's fault hook, so a leave during that save went on to a `committed` decision for a player whose
  session had ended. The failure-injection spec (leave at every step) caught it. **Rule.** In a commit
  protocol, re-check every precondition after each yielding step and immediately before the
  irreversible write, and give every step its own injection point in the tests.

## 2026-12-04 — Feel layer audio search

- **Lesson.** The toolbox search returns music remixes and meme or game rips for plain words ("pop", "yip", "chime") unless the query sets `audioTypes=SoundEffect` (or `Music`), and it answers HTTP 429 after a burst. **Rule.** Filter by audio type, match relevance on the asset name only, block IP and meme words at word level (a substring block on "eat" dropped every "creature"), throttle with backoff and cache responses on disk; keep candidate sets disjoint across roles so two actions never share one sound by accident.
- **Lesson.** luau-lsp over-narrows a string-literal union through early returns (`kind ~= "reveal"` then `kind == "idle"` reported as an impossible comparison) even through a `local kind: string`. **Rule.** Compare through a small helper function (no refinement) instead of casting around it.

## 2026-12-04 — TRC-02 thaw rev 69 (P0 thaw agent)

- **Mistake (sim).** The chaos gate passed on the default seed with WARMUP 0.12, but 1.0 % of blocks
  melted out on seeds 2 and 3, and the gate is < 1 %. **Rule.** When a gate's margin is under a
  factor of 2, run it on at least three seeds before tuning stops. Record the seeds in DECISIONS.
- **Mistake (sim).** The first `--layouts` table showed every block at the top of its class range.
  Lune's xorshift `Random.new(seed)` gives near-zero first draws for small seeds. **Rule.** In offline
  sims, draw per-case seeds from one seeded stream (`seeds:NextInteger(1, 2^31 - 1)`), never from
  `Random.new(1..n)`.
- **Mistake (test).** The honest-hand spec built the server state with the widest contact, but the
  real server clamps the client's reported contact to that bound. The test failed on an agreement the
  game never needs. **Rule.** A test of server agreement must take the server's exact input path
  (the same clamp, the same state). Copy it from the handler, not from the constant.
- **Mistake (model).** A warm-up that reset on every line change left 0.3 % of honest touch traces
  stuck at line roots. Only the 300-block gate showed it. **Rule.** Keep 300 blocks per cell for the
  honest gates; any per-contact timer needs a junction case in TracePath.

## 2026-12-04 — CAT-04 escape styles, ZON-08 slick ice (Runners agent)

- **Mistake (zigzag cuts).** A Zigzagger's cut only checked the clearance a body needs for one step,
  then held that heading for 0.4 s, so cuts into 2-stud gaps pinned runners against walls (catch_sim:
  58 stuck, 950 ticks inside an obstacle). The unit tests passed because their fields were open.
  **Rule.** A trick that commits to a heading for longer than a tick checks its whole run (distance
  at its speed plus a body) and where it ends, and the sim's stuck and inside counts gate it.
- **Mistake (invisible ice).** The slick sheets were laid out from the IceField attributes on the
  server and every client, so the mechanic was live in Polar before the world builder drew any ice.
  **Rule.** Gameplay that depends on a world feature another owner builds is gated on that feature
  existing (here, parts in the zone's `Slick` folder), never only on the data it is derived from.
- **Note (shared fields).** Filling Config/Pets `twist` broke a Field Notes fixture that assumed no
  species had one (Amber's first species became a Digger). Before filling a field reserved for later,
  grep its readers and their tests.

## 2026-12-04 — Aurora Night sky, rounds 4 and 5

- **Mistake.** I tuned the aurora's geometry (ribbons, folds, elevations) against my own checks before looking at the target image. Round 4 met every geometric rule but did not look like the reference at all: hard comb-edged neon bands instead of a soft glow. **Rule.** For a look request, open the reference first and list its visual qualities (softness, edges, brightness ratio, colour order). Then write checks for those qualities, not only for geometry.
- **Mistake.** A built-in texture turned over did not give the reference's look; its hard rays read as teeth. **Rule.** Check the texture's character (soft or sharp edges, streak width) against the reference before building geometry around it.
- **Note.** A Beam's texture top follows the attachment's +Y axis (FaceCamera off). Verified in Studio with two beams side by side, one with Y up and one with Y down.
- **Note.** Under the night light, part colours render far darker than their Color. A night cloud needs about #8C92B4 to read as dim slate (#3F4253) on screen.
- **Note.** Rojo serves main's checkout, so worktree changes reach Studio only through an rbxm patch. Restore main's modules (and delete the new ones) before releasing Studio.
- **Note.** An unscoped `sed` once changed the same field in every curtain; scope edits by line number or use a keyed script.

## 2026-12-04 — Aurora Night sky, round 6 (the owner's pillar design)

- **Mistake.** The first pillar layout passed the coverage spec (two of three distance rings in every octant), but the offline preview showed a sparse sky. Lines started on the rim and walked inward, so they radiated from the middle in a pinwheel. Crossings became blobs, and some runs were a regular A-B-A-B sawtooth. **Rule.** Render a top-down map and player-eye views before trusting a coverage number. Put the regular patterns the owner forbids into the spec: a pinwheel hub, A-B-A-B zigzags, symmetric outlines.
- **Mistake.** Clouds grown cell by cell on a 40-stud grid were never symmetric, yet still read as Tetris pieces. **Rule.** "Not symmetric" is not the same as "not a recognisable game piece". Overlapping boxes of mixed sizes on their own height steps read as irregular blobs.
- **Note.** An offline Blender preview can be built from the same layout data (`tools/sim/aurora_stats.luau --json`, `tools/aurora_preview.py`). It lets a layout iterate while Studio is held by another agent.
- **Note.** Long one-line Bash commands fail in a session with a bloated env file. Short commands, `git add --pathspec-from-file` and `git commit -F` still work.
## 2026-12-04 — ALB-01 rev 81 Bestiary research (Bestiary research agent)

- **Near miss (UI).** The obvious place for an unfound species' dark silhouette was the existing dark
  "?" tile and panel; a dark shape there is under 4.5:1 and would not read. **Rule.** Any silhouette
  or dark icon gets its backdrop chosen by a contrast test (`BestiaryLayout.contrast`), not by eye.
- **Process.** With a reserved spec revision lower than the counter on main, `game-plan guard`
  against HEAD always reports "changed without a bump", because the counter must not go down.
  **Rule.** Run `guard --base <the commit before the counter passed your number>` and say so in the
  report; never raise the counter past the coordinator's number to silence it.

## 2026-12-04 — Pet meta agent (ECO-03, TAL-01, SKL-01, HDL-01, HDL-02)

- **Mistake (ECO-03 model).** The follower planner priced a pet already following at zero, and priced
  every huddle member against the same displaced pet. Zone 2 slipped to 6.1 min and the Daily ratio
  to 0.850 before the fix. **Rule.** A follower's cost is the exhibit income it keeps off show, counted
  for every follower; members of a group are priced together against distinct displaced pets.
- **Mistake (pet meta, 2026-12-04).** The huddle catalogue was first written to `Config/Huddles` in ReplicatedStorage, the path GAME_SPEC names, so every client would hold all 18 hidden huddles, which R37 forbids. **Rule.** Data a client must not see lives under ServerScriptService; clients get only per-player views built on the server (`HuddleLogic.view`), and pure logic takes such catalogues as a parameter.
## 2026-12-04 — ANM-01 pet animation

- **Mistake.** Python's text-mode write on Windows saved a Luau file with CRLF line ends; the repo is
  LF (`.gitattributes eol=lf`). **Rule.** Write files from scripts in binary (`open(p, 'wb')` with
  `.encode('utf-8')`) or with the editor tools.
- **Mistake.** The first "no limb crosses the body" check used box penetration depth, which flagged
  every leg whose top sits inside the body when it swung (the hidden root moving), and the fit then
  froze the legs. **Fix.** `PetRig.cross`: boxes apart at rest by their overlap, boxes that overlap at
  rest by how deep a corner that showed at rest goes in. **Rule.** Measure what can be seen.
- **Mistake.** `PetAnim.rank` sorts the slot array, and `drop` removed the slot at the record's list
  index, the wrong one after the first sort. **Rule.** When another function sorts an array, find its
  elements by identity, never by a parallel index.
- **Note.** Lune's Vector3/CFrame are host userdata: a 15-axis box test costs about 60 µs there, far
  more than in the engine, so offline times are a relative proxy only, and pairwise spec checks need
  prefilters (rig cache per species, only the pairs that touch at rest) or a spec runs for minutes.

## 2026-12-04 night — sky round 7

- **Mistake.** The square sun and moon were built as Neon parts 3000 studs out and judged only in the
  aurora weather. In Clear, the most common weather, the frosty haze (Atmosphere Density 0.46) hides
  anything that far, so the owner's request was invisible. **Rule.** Before calling a sky element done,
  look at it in the default weather by day and at night. The haze, not the element, decides how far out
  it can sit.
- **Mistake.** The cloud field put its clump centres at a random distance from the centre, and the
  field turned round a lagged player. From the hub the clouds sat at the edges and the middle looked
  empty. **Rule.** Fill a field the camera moves through uniformly by area (and across its wrap seams),
  then test the density of the middle.
- **Mistake.** Clouds were drawn as overlapping boxes of different sizes with a thickness. Through 75 %
  transparency the overlaps and inner walls showed as layers, which the owner asked never to see.
  **Rule.** A see-through shape is drawn as non-overlapping pieces on one plane, and a test proves
  that no two pieces overlap. "One layer" means nothing stacked above or below, NOT zero thickness: the
  owner then asked for depth (12 studs; one closed mesh per cloud). Ask what a spatial word excludes before
  reading it as a geometric limit.

## 2026-12-04 — Field Notes zone card (spec revision 85)

- **Mistake.** Field Notes showed as a 6 s card in the centre column over the player on every first
  zone entry, and their list hid as the third tab of the Pets card. The owner: "why is this thing in
  the centre of the screen, and why is there no separate menu for it?" A pure layout test on 13 frames
  proved the card fit; it did not ask whether a card belonged there at all. **Rule.** Information the
  player did not ask for never opens over the play area. It gets a quiet cue on a button (a count
  badge) and a menu of its own; a feature is not a tab of an unrelated panel.
- **Mistake.** A later `setTabs` caller (Huddles) replaced the Pets card's group and silently dropped
  the Notes tab once a huddle was revealed. **Rule.** One tab group has one declared list
  (`HuddlesLayout.tabNames`), and a spec pins every tab in it.
- **Mistake.** Thaw playtests checked that a block thaws, not how: a share that summed to
  1.0000000000000007, an ease that pre-melted half of every line, a warm-up that a normal swipe never
  filled. Each passed its own unit test; the owner found them in one session. **Rule.** For a core
  mechanic, simulate the whole flow (client melt, the server's argument checks, re-syncs, timeouts) per
  rarity and size, as `trace_sim --only flow` does, and gate on how it plays (every block cracks, no
  refused report, nothing melted before the beam), not only on the end state.

## 2026-12-05 — ANM-01 every animated pet collapsed in Studio (owner: "У МЕНЕ ПОЛАМАЛИСЬ УСІ ПЕТИ")

- **Mistake.** ANM-01 was merged on offline evidence only: the Lune specs posed every pet round
  `CFrame.identity` and never ran the controller's write, and no one played it in Studio. In the
  engine every animated pet's parts fell onto its pivot's vertical axis (a Hootlet follower: 31 parts
  at X = Z = 0) or flew off. **Cause.** `PetAnimController.write` set `Body.PivotOffset =
  out[body]:Inverse() * GetPivot()`, and the next frame read `GetPivot()` back. The engine's
  `CFrame:Inverse()` transposes the rotation (exact only when it is orthonormal) and `BasePart.CFrame`
  orthonormalizes while `PivotOffset` does not, so each frame multiplied the pivot read back (`G`) by
  `G^T * G`: its error from orthonormal doubled every frame, from rounding to collapse in about 20
  frames (offline emulation: 2e-5 at frame 1, 0.97 at frame 16). Yaw-only turns
  keep the vertical axis exact, so only X and Z collapsed. Lune's `Inverse` is a true matrix inverse,
  so the loop was stable offline. **Fix.** `PetAnim.bodyOffset`: the body's pose (pivot space, from the
  rig) inverted, never derived from anything read back; `PetAnim.pivotFrom`: the read-back pivot is
  the last one written while it matches it, else taken orthonormalized; the offset is set after the
  BulkMoveTo. `tests/EnginePivot` emulates the engine's pivot semantics, and `PetAnim.spec` runs the
  controller's frame (PivotTo, update, write, GetPivot) for every species.
  **Rule.** A feature that writes Instances every frame is not done until it has run in the engine
  (a Studio check or an engine spec). Offline mocks reproduce maths, not engine semantics: when an
  engine API is in the loop (CFrame properties, pivots, physics), name the engine facts the code
  relies on and make the mock reproduce them, proven by a test that the mock fails the old code.
- **Rule.** Never feed a value the engine reads back (GetPivot, Position, CFrame) into the same value
  next frame; compute it from your own state, or keep your own copy and compare.

## 2026-12-05 — TRC-02 Studio gate: one pass at the closing pace left dashed remnants

- **Mistake.** The pass gates modelled one steady hand (even speed, even frames, on the centre line).
  Every steady gate passed, yet in Studio one pass at 1.0 x left Epic and Divine Core lines at
  0.95-0.99. Real hands vary speed, frame time, whole-px pointer and wander, and a frame's stroke cuts
  the line's bends: a model of it opened only 2 % of lines at 1.0 x.
  **Fix.** `tests/TraceHand.pass` (seeded noise, the same offline and in Studio) and a trace_sim
  `pass` gate across rarities and classes; the finish rule closes a line left with only slivers.
  **Rule.** A feel threshold ("at the pace X it works") is gated with a realistic input model (noise,
  frame jitter, pixel snapping), not only the ideal one; report how far the result sits from the
  threshold on both sides.
- **Mistake.** The 8 px line floor used the face centre's px per stud straight on; the focus camera
  sees the face obliquely and its far part deeper (6.9 px in Studio). **Rule.** A screen-size floor is
  measured with the real camera projection at the thinnest place, per drawn piece.
- **Mistake (thaw round 6, S4-S6).** Three client-side guesses: BandClear copied the engine's
  "drawn" rule (MaxDistance from the camera) and the engine measured from elsewhere, so a label stayed
  over the face; the focus took ReservedBy as "the server has answered", but on a re-entry the
  attribute was already set and the first report raced the server's melt (one `drift` per re-entry);
  the QA probe judged a frame against the state after it, so a layer burst read as an off-line melt.
  **Rule.** Do not re-implement an engine rule you cannot check; make the decision safe whatever the
  engine does (hiding an undrawn label costs nothing). Gate client actions on the reply to this
  request, not on a state that may predate it. A per-frame probe compares against the state the
  frame began with.
- **Mistake (thaw round 7, S7-S8).** Two fixes keyed on the active state only: the heater fade
  counted the traced line, so at rest (nothing traced) it never faded over a fresh line; the closed-line
  fix hid the named part (the hit glow) and left the beam's own end, which is what read as the white
  piece. **Rule.** A "nothing may cover X" rule is checked in every state, idle included, against
  everything X must show. Judge an acceptance criterion by what is on screen, not by which part was
  named in the last finding.
- **Mistake (thaw round 8, S9).** The occluder fade found candidates with a spatial query and dropped
  invisible parts, so an ice block (an invisible CanQuery hitbox plus drawn parts with CanQuery false)
  was invisible to it twice over; the offline tests used plain opaque boxes and never built a block.
  **Rule.** A query only sees what CanQuery and its filters let through: list every kind of object that
  can stand in the view and check how each one is found (tag, registry, model), and test with the real
  structure (hitbox and drawn model) rather than a stand-in box.

## 2026-12-05: engine specs must run inside the game's module state

- Requiring `ServerStorage.Tests.TestRunner` from Studio MCP `execute_luau` (Server) runs the specs with a separate module cache.
  - `PlayerData.get(player)` is nil there, and the live systems are not the ones the game uses, so about 54 engine tests failed falsely.
  - Fix: `ServerStorage.QA:Invoke("runTests", nil, match?)` runs them in the server's own context.
- An `execute_luau` call that reports "Target is not reachable" may still have run.
  - Never re-issue a test run without first checking a result attribute.
  - Do not stack runs.

## 2026-12-05: a merge gate must run every sim, not only the specs

- The pet meta round 2 merge moved `FROZEN_GROUND` into `Config/Biomes` and used `Enum.Material` at module load. Lint, types and the DOM spec set passed, but the merge gate skipped `catch_sim`. The Lune module env had no `Enum`, so `catch_sim` crashed and nobody saw it until the next merge.
- Fix: `tools/sim/lune_env.luau` now exposes `Enum` (ea4d95c).
- Rule: every merge gate runs `rbx-check`, `trace_sim --check`, `catch_sim --runs 30 --check`, `economy_sim --check`, `game-plan validate` and the DOM set, and reads each result line.

## 2026-12-05 — spec revision 87: world markers the owner never asked for

- **Mistake.** When the Keen nose column failed on the phone, iteration 3 invented a new kind of
  marker (a screen-space map pin) instead of fixing the existing mark or asking. It was not in the
  spec, and the owner's first look was "What is this thing? Remove it." **Rule.** A new marker type on
  the play area (a pin, an icon, a badge, an arrow) is a design change: put it to the owner first, or
  stay inside the form that is already approved. A failed visual is not a licence to add a new one.
- **Mistake.** CNT-02 put the evolution star badge over every follower's name tag and on every exhibit
  pedestal, and the pen's focus card listed "N stars". The owner: "why do you show the pet's evolution
  number next to its name? I didn't ask for that." It broke the owner's standing rule (one place per
  stat, no stat clutter) because the AC said "the same star badge in all five views". **Rule.** A stat
  shows where the player manages it (stars: the Pets panel, evolve, trade); before an AC copies a stat
  into a world view, check it against the minimal-player-text rule and ask.

## 2026-12-05: a ground decor rule does not carry over to the sky

- The cloud layout used the decor rule "organic clumps with clearings". The owner saw clusters, not
  random clouds. The random rank for weather shares made part skies clump further by chance.
- Fix (spec rev 88): an even random scatter (progressive Poisson-disc darts). The rank follows placement
  order, so every share is an even prefix. `tests/Sky.spec` checks Clark-Evans >= 1.3, NN CV >= 0.1,
  spread directions and no holes, per share.
- Rule: before applying a studio placement rule, check its scope. Clumps are for ground decor. A
  random sky must be measured as random and even (nearest-neighbour statistics), and so must every
  subset that a setting shows.

## 2026-12-05 — spec revision 89: the owner rejected the form, not the marker

- **Mistake.** Rev 87 read "What is this thing? Remove it." as "no marker at all" and left the Keen
  nose outline alone. The owner then: "let it be above the block, just don't stuff it into the UI/UX".
  The objection was to a screen-space (UI) pin, not to marking the block. **Rule.** When the owner
  rejects something, name what was rejected (its form, its place, its function) and keep the part they
  still want; if that is unclear, ask in one plain question before deleting the function.
- **Rule.** A world marker that must clear a pixel-sized BillboardGui (the block's chip) climbs the
  screen as the camera nears it; measure its screen rows at the default pitch, not only its px size,
  and record where it meets the HUD or the screen edge (PET-META rev 89 table).

## 2026-12-05: pet animation checked one sample per plan missed most defects

- ANM-01's spec checked one species per plan, at one update rate, from a pet's first second. The owner then saw the night kitsune's chained tails and the squirrel's arms through its body. The full audit (120 species x 17 states x 60/30/10 Hz, started at the age a pet really has) found 110 species with pops, 102 strobing at the 10 Hz tier, 18 floating and 17 with limb ends out of the body.
- Two root causes hid from the old spec. Clocks written as rate x age jump by the rate change x minutes on screen when the rate blends, which only shows late in a pet's life. The squirrel's arm was a static model fault (the shoulder corner outside the body at rest), not the pose.
- Rule: animation checks run every species and state at every update tier, from a realistic age, and check the rest pose before the motion (`tests/PetAnimAudit.spec.luau`, `tools/pet-audit/anim_audit.luau`). Phases are integrated (rate x dt), never rate x time.

## 2026-12-05: a model branch built before the animation audit failed it after the merge

- The pet likeness rounds (rev 84) ran on branches cut before the pet animation audit landed; their checks (PetBuilder.spec, renders) passed, yet six rebuilt species failed the audit after the merge. Two were static faults no render showed: the seraph owl stood on a wing tip with its talons 0.5 studs in the air, and the monkey's shoulders poked out of its flanks.
- Part names are rig semantics, not labels: `Paw` reads as a foot on a leg, `Leg` as a bar that swings about a hip (a lying sphinx's flat forepaws swung up and down), `Foot` as a flat foot that lifts. Name a part for how it should move.
- Rule: a branch that changes pet models runs `PetAnimAudit.spec` after `git merge main`, before it reports; fix the model, never the audit's limits.

## 2026-12-05: Overdrive build (layout frames, flag-driven specs, offline services)

- A tablet's logical frame can be a phone's: the Fire HD 10 runs at UIScale 1.2, so its frame is 798 x 450 and HudLayout counts it compact (toasts at the bottom) while the tablet player list still reaches 225 px down. The first Overdrive placement met the player list there, and a bottom toast on the 560 px desktop window.
- Rule: place a new HUD control against the full device list in logical px with every keep box (EXIT, thumbstick, jump, chat, player list, top band with chips, bottom toast), give the placement ordered fallbacks, and check them in a spec, not by eye on one phone (`tests/Overdrive.spec.luau`).
- `tests/Notes.spec` hard-coded which mechanics were unbuilt, so building one (flipping its `MECHANICS` flag, as the round asked) failed another feature's spec. Rule: a spec that checks "not built yet" derives that set from the flag it guards, never from a copy of it.
- An engine spec that calls `game:GetService("Workspace")` at load fails offline ("not emulated") instead of skipping. Rule: engine specs ask for Workspace inside the test, after the Play check.

## 2026-12-05: audio proving in Studio (AUD-01, PSND-01)

- **Mistake.** The loudness probe assumed `PlaybackLoudness` scales with `Sound.Volume` and compared voices played at Volume 1 with the catch pop played at its bank volume 0.55. Studio shows it does not: the pop read 222 at Volume 1, 0.3 and 0.05. The first gains would have let voices peak at 1.45 x the pop. **Fix.** `apply_feel_bank.py --loudness` scales the pop's raw peak by its bank volume. **Rule.** Treat `PlaybackLoudness` as the clip's raw level; multiply by every Volume and SoundGroup gain yourself.
- **Note.** The robloxstudio-qa `eval_client_runtime` shares the game's client `require` cache (unlike the built-in `execute_luau` Client bridge). Writing proven entries into the live `SoundBank` / `PetVoices.clips` tables let the game play an unmerged bank for a Play tour without touching any script; Stop discards it.
- **Note.** A Sound pool created at play time is missed by a `DescendantAdded` + `Played` observer (deferred signals connect after the first `Play`). Detect plays by the `IsPlaying` rising edge on Heartbeat instead.
- **Note.** In this session the Studio client ran at 15 FPS idle with or without probes (window not focused), so FPS read there is not a device number.

## 2026-12-05: co-thaw and Core Ice (ZON-07, COR-01)

- A shared block with players of different speeds cannot share one `TraceLogic.State`: `need` and the warm-up clock are per beam. One state per player over the same layers, with the advanced lines copied across after each replay, keeps the rev 69 replay unchanged; an optional field (`blocked`) that is nil on solo paths kept trace_sim green.
- A speed comparison in a melt test saturates: each spot's melt is capped at 1, so a hold long enough to close the fast player's spot makes 2x speed look like 1x. **Rule.** Compare speeds on holds short of closing any spot (here 0.75 s at 1 s and 2 s per spot), and assert the ratio, not only that both moved.
- An engine spec that requires a server system (`Systems/QA`, which touches Workspace) before its `RunService:IsRunning()` skip fails to load offline ("service Workspace is not emulated offline") instead of skipping. **Rule.** Skip first, then require server modules or call helpers that do.
- `pcall(f)` where `f` returns nothing is a luau-lsp error in strict mode ("Function only returns 1 value, but 2 are required"); wrap it, `pcall(function() f() end)`.

## 2026-12-05: seam mechanics build round (Seams agent)

- **Mistake avoided late.** The ZON-02 ring generator passed its own tests at 3-7 unit lengths, but rev
  69 lines are 1.0-2.1 units, so the game never draws a ring. Only a count of rings in real layouts
  (`Seams.spec`, `trace_sim --styles`) showed it. **Rule.** A new generator or style is not built until
  a test counts it in the game's real output, not only in hand-picked inputs.
- **Mistake.** R14's dwell budget was a formula (base less modelled moves) that nobody had measured
  end to end since rev 69; the first gate (ICE-07) found Small blocks 21 % over their 3 s because the
  first line's warm-up was not in the budget. **Rule.** Every time a formula promises, there is a sim
  gate that measures it with the game's own melt, and it runs in `--check`, so a melt change that
  breaks the promise fails at once.
- **Mistake.** A background merge gate read the worktree while I kept editing it; its spec run showed
  four "new failures" (a require of a module not written yet, a stale caller list) that were mid-edit
  states. **Rule.** Run the gate on a committed state and do not edit the files it reads until it ends;
  re-run any failure on its own before treating it as real.
- **Mistake.** ZON-05 flipped `Notes.MECHANICS.shell` to true and ran only the Luau specs and
  trace_sim; `economy_model.test.mjs` named `shell` as "the mechanic still waiting" and failed until the
  final merge gate. **Rule.** After each feature commit run the whole merge gate (every sim and node
  test), not the specs near the change; a test of "some flag still off" picks the flag from the data.

## 2026-12-05: a timer counted from the wrong event (Spawns agent, WTH-02)

- The zone respawn waited out the cracked block's 2.5 s linger and only then started the 6 s
  respawn, so a slot refilled 8.5-9.5 s after its crack; WTH-02-AC1 measures from the crack. Nothing
  had tested the time from the crack, only that a refill happened.
- Rule: a timing rule is tested from the event the spec names, end to end (crack to new block), not
  from the internal step that starts the timer.

## 2026-12-05: a new floor in a built zone meets the old ground layers (Spawns agent, ZON-08)

- The Polar slick sheets passed their own layout tests, but in the built world two ground patch discs
  sat 0.02 studs from a lobe's top (CoplanarLint) and a cluster's snow drift stood on a sheet: the
  decor centre kept its pad, its members did not.
- Rule: anything flat added to a built area runs the whole World.spec (CoplanarLint, decor checks),
  and a keep-off rule is checked on every placed model's footprint, not only on cluster centres.

## 2026-12-05: a signature change in one branch breaks a caller another branch added (integration)

- Spawns made `IceLogic.rollClass` return `(Roll, fell)`; Co-thaw, built in parallel, called
  `pcall(IceLogic.rollClass, ...)`, whose second value then became the tier string. Each branch passed
  its own rbx-check; only the merge showed the type error. Also, Seams' `MECHANICS.sanctum = { "rite" }`
  would have wiped the co-thaw entries Co-thaw appended to the same table had the assignment landed
  after the append (both sides merged without a conflict in that order would still pass rbx-check).
- Rule: after each merge run rbx-check and both features' specs before the next merge; when resolving
  a registry table, put plain assignments before appends to the same keys.

## 2026-12-05: a regenerated report is diffed line by line, not only gated

- Hooks agent, ECO-01-AC3: an edit whose match ended in a space ("(gate): ") lost that space, so the
  regenerated `docs/ECONOMY_SIM.md` read "(gate):none." `--check` still passed; only the diff of lines
  outside the new walking section showed it.
- Rule: after regenerating a generated report, list every changed line outside the part you meant to
  change and explain or fix each one before committing.

## 2026-12-05: a ViewportFrame does not draw GuiObjects inside it

- Wishlist agent, Studio round on main 14678a3: the trade preview's star badge was parented inside the
  ViewportFrame and showed as an empty gold plate; the colours were 12:1, contrast was not the cause.
  The Roblox docs list "Nested GuiObjects aren't supported" for ViewportFrame.
- Rule: never parent 2D UI (badges, labels, overlays) inside a ViewportFrame; put it in a holder Frame
  beside the viewport with a higher ZIndex (`PetDisplay.dress`), and keep a test that the viewport has
  no GuiObject descendants. Collection cards and the Bestiary preview still do this for the twinkle
  (open item in `docs/notes/WISHLIST.md`).

## 2026-12-05: match generated part names by pattern, not by the first name

- Night eyes looked for a part named "Eye", but the pet kit names repeats "Eye", "Eye2", ... so one eye
  glowed. Rule: when code finds parts the builder names, match the builder's naming scheme
  (`SpeciesConditions.isEyePart`) and test it on real built species, counting the parts found.

## 2026-12-05: Fixes R4 (Studio round 4 on main 3d95b25)

- **Mistake.** A layout test pinned the chip gap to the layout's own constant (`near(gap, CHIP_GAP)`), so the
  6 px `CHIP_GAP` passed on all 13 frames while the rule is 12 px. **Rule.** A spec that guards an owner
  rule compares with the rule's literal number (12 px), not with the constant it is meant to check.
- **Mistake.** Two client paths voiced one event: the reveal waited 0.15 s and StateSync (Sync's 0.15 s
  throttle) brought the auto place in the same frame. Per-kind limits could not see it. **Rule.** When one
  server action reaches the client by two events, key the cue by the thing it is about (the pet's uid) and
  claim it on the first event, before any delay.
- **Mistake.** The pedestal fit bounded a pet's length by the pedestal spacing (4.2), not by the 3.2-stud
  top it stands on, and its test checked the same 4.2. **Rule.** Fit a model to the surface that carries it
  (footprint, turned by its idle motion) and test every species' real part corners, not one stand-in box.
- **Note.** Pooled Sounds built at a clip's raw gain read above the cap in a Studio sweep, though every play
  set the level; build pooled Sounds silent so an idle copy never reads (or plays) above its level.
- **Note.** A toast or banner released as a card starts its close slide draws under the card for the
  slide (0.18-0.3 s). Release on the slide's end and gate "is something drawn there" on the slide, not on
  the card's open state.

## 2026-12-05: more levels on the same price curve shift more than travel (spec rev 100)

- Speed levels agent: Speed 0-30 became 0-48 with the price curve sampled 1.6 times as densely, so the
  same Coins buy 1.6 times as many levels. Every rule that compared Boots levels with a zone gear (catch
  factor, the zone's walk ceiling, the catch sim's bot) would read the player as 1.6 times their gear
  until Boots was divided by levels-per-gear. Rule: when a level track is re-sampled, grep every place
  that compares its level with another scale and convert there, in one helper.
- Runner speed barely moves a ring-dominated chase: scaling runners with the faster walk (+0.2 or +0.3 a
  zone) mostly made them pile into obstacles (15-49 stuck runners in catch_sim) while chase times hardly
  changed. The lever that kept chases rising with the zone was the ring's run-up allowance, which the spec
  already scaled by zone. Rule: tune the term that dominates the measured time, and run the full sim's
  stuck/inside counts, not only the medians, before choosing.

## 2026-12-05: a clean auto-merge can define a function twice (integration pass 3)

- **Mistake caught.** Two branches each rewrote `AlbumLogic.chanceLine` at different places in the file
  (one added the rare rest, one the condition words). Git merged both without a conflict, Luau accepts a
  second `function M.f` and the later one wins, so the RAR-01 rest silently vanished from the Bestiary;
  rbx-check passed. Only a spec of the losing branch (BestiaryResearch's suffix check) showed it.
  **Rule.** After every merge, scan for duplicate `function M.name(` definitions per file, and run the
  specs of both branches, not only the conflicted files.
- **Note.** A ViewportFrame draws no nested GuiObjects: the same mistake (twinkle inside the viewport) sat
  in three views after it was fixed in a fourth. Fix the helper so the wrong use errors, not each caller.

## 2026-12-05: a pet that "runs in circles" had no line to hold

- The owner saw fleeing wild pets wind big circles. Every steering term looked sensible on its own, and the
  catch-time gates were green, because they measured how long a chase took, not what the path looked like.
  The runner's keep term pulled towards its current heading, so any steady sideways pull (room sampled far
  ahead in a small leash, an owner cutting inside the turn) became a steady turn. Re-weighting terms did not
  help; holding a line and re-picking it only on events (spent, blocked, owner ahead) did.
- Measure the path, not only the outcome: loops of the heading (a ratchet, so zigzags never count), orbits
  round the block and the owner, edge time, per style x zone x chaser profile (close, direct, behind,
  standing, cutting), on chases of the length a player makes. Short zone 1-2 chases hid the bug entirely.
- A fix at one place moved the failure elsewhere each round (edge pinning, a hairpin into a wall, 180-degree
  sway, zigzags bending round the edge, a fixture's vault rate): run every spec that drives the steering
  after each change, and look at a tick-by-tick trace (`catch_sim --debug`) before tuning a number.
- Rule: a behaviour the owner can see (circling, stop-go, jitter) gets its own sim gate that fails on the
  old code before the fix lands (`catch_sim --loops --check`).

## 2026-12-05: QA fixes round (CAT-03-AC8 start and hops, stale tests)

- **Mistake.** The AC8 draw cap took half the ping as the owner's trip. That holds for a symmetric clean link, but under Studio's 25 + 150 ms jitter a pose took about the whole ping to arrive (the ordered stream holds early packets behind late ones). The model also left out the chase start and owner hops, which are exactly where the late flags remained. **Fix.** The client measures the pose trip (`SnapshotLogic.tripStep`) and the cap uses it, with UP_MARGIN 0.2 for the server's staler view of an owner in the air. **Rule.** A lag model is calibrated against the Studio numbers for every phase of the action (start, steady, hop), not only the steady middle. A protocol assumption (ping/2) is measured on the client when it can be.
- **Mistake.** Tests forced an escape with `outFor = 999`, but the look-back still saw the runner beside its owner, so the chase never ended. It re-froze after cleanup and broke the next run. **Rule.** A test that forces an outcome ends it through the system's own stop path (`Catch.stop`, QA `catchStop`), not by setting a counter.
- **Note.** Several Studio-only failures (RunnerGround seed 3, Slick sizes) came from Studio's Random giving other seeds than Lune's xorshift. Test properties over many seeds offline (25 to 4,000), not one fixed seed, and keep a check about the code under test (drift vs flat ground) rather than an absolute that steering alone can break.

## 2026-12-05: Studio round 5 fixes (lint box, stale state, beacon)

- **Mistake.** PlacementLint measured ground height from `Model:GetBoundingBox()`, whose box follows the
  pivot's whole rotation. The engine gave a slick sheet (cylinders turned 90 degrees about Z) a turned
  pivot, so flat sheets read "sunk 14-20 studs"; the offline DOM boxes an unset pivot on world axes and
  passed. **Rule.** A geometric check reads the parts in an upright frame, never a box whose orientation
  depends on how the engine picks a pivot; the offline test sets the pivot the engine would.
- **Mistake.** The client merged each state snapshot into its mirror, so a key the server stopped sending
  (`slickAccel` after storing the Sure-foot pet, also `vipDaily`, `festivalUntil`) never went away.
  **Rule.** A message that is the whole snapshot replaces the mirror; deltas need explicit removals.
- **Mistake.** The rare beacon was gold with additive blending at Brightness 2: on a bright, hazy sky that
  is white (a channel clips, bloom adds), and a fixed 2.6-stud width is 3-4 px at 150-190 studs on a
  phone. **Rule.** A world marker meant to be seen far off keeps a minimum angular width, normal blending
  at Brightness <= 1 for its hue, and a darker same-hue rim for bright backdrops; a spec checks its pixel
  width and contrast per rarity.
- **Note.** A count bound measured on one random stream (FollowLayout fit checks, 400 from a ~100
  sample) breaks in Studio, whose `Random` draws other sets. Measure the distribution over many seeds,
  and draw test sets from the spec's own stream so Studio and lune see the same sets.
- **Note.** An engine test that sends several reports numbers them from the server's cursor
  (`block.seq + 1`); a reused seq is refused as `args` and looks like a server bug.

## 2026-12-05: cloud layers, sizes and underside (rev 108)

- **Note.** "Small" by section count alone was impossible: with balance, no symmetry and one outline per
  cloud, MAX_SPAN 5 holds a single usable outline for each of 3, 4, 5 and 6 sections (4 of 7, 7 of 8). The
  first try put three clouds on the same L3 shape (`shape` gives up after 400 tries and keeps the last).
  **Rule.** Before sizing a class by a count, count the shapes it may use (enumerate them); here small
  clouds use smaller squares.
- **Note.** Layers that drift at different speeds cannot keep one even overlay: every relative offset
  comes round. The whole-sky Clark-Evans ratio fell from 1.6 (one layer) to about 1.2 (one main layer and a
  third), 1.16 (halves) and 1.07 (three thirds). **Rule.** Check an evenness rule per layer and over many
  moments, and say the trade-off to the owner instead of hiding it.
- **Note.** Mesh specs with exact tolerances (1e-6 studs, 1e-2 studs³) failed once squares were 25.2 or
  48.6 studs: the vertices are float32. **Rule.** Mesh checks use tolerances relative to the size.

## 2026-12-05: OVH-02 power modes (part B)

- **Mistake.** The baseline merge gate ran in the background while EconomyData was being edited, so its
  list of failures mixed half-done edits with real baseline failures. **Fix.** Run a baseline only on a
  clean tree (or before the first edit) and compare the final run spec by spec.
- **Mistake.** The first tool cluster layout passed every gap check yet failed the focus camera: on
  landscape phones the toast line pushed the cluster up and the Charge button went left of it, so the
  kept corner was 80 % of the half view. **Fix.** The layout test also checks the camera keep share
  (`PowerLayout.keep` against `FocusFrame.KEEP_MAX`), and the Charge button takes the corner under the
  cluster on short frames. A placement test should check what the placement costs the 3D view too.
- **Note.** While main's counter is below your revision, the guard needs the counter at your number; once
  main passes it (rev 111 landed before this rev 109), keep main's counter and run `guard --base <main
  before it passed>` (the rule at the 2026-12-04 process note above).

## 2026-12-05: wider cracks and "hits do not register" (spec rev 105)

- **Mistake.** The gamepad cursor was drawn with a hard-coded 36 px top-bar offset in a GUI under the top-bar
  inset, while the hit used viewport px. Under today's 58 px top bar the dot sat 22 px below where it hit,
  more than the whole half-corridor. **Rule.** Draw a pointer in the same coordinate space the hit test uses
  (viewport px = a DeviceSafeInsets GUI), never with a constant inset.
- **Mistake.** A flat slip grace (0.25 s off the line drains nothing) let strokes that only cross a line 4
  times a second add up to the warm-up. **Rule.** A forgiveness window scales with what was earned (the
  grace = the warm-up gathered), and every relaxation gets a test of the abuse it could open.
- **Note.** The owner's "segment" had three readings (spot, line, layer) with very different results (nearly
  all instant, class times cut by up to half, or only strong tools instant). Measure each reading against the
  design targets before picking, and record the pick as reversible.
- **Note.** Widening the hit corridor moves every abuse gate. Re-express a gate that no longer holds as the
  property it protects (scribbling is far slower than tracing) and record the numbers, instead of tuning
  the widening down until the old wording passes.
- **Note.** Python's text mode on Windows writes CRLF. Edit repo files with `newline=''` or in binary, and
  check `git ls-files --eol` before committing.

## 2026-12-05: overheat meter, part A (OVH-01, OVH-04, OVH-05)

- **Mistake.** Reading the AC's sweep numbers, I "fixed" the slip grace into the excursion's first 0.25 s,
  against R42's own words ("rev 105's slip grace still counts as on the line"). **Rule.** When an AC and a
  rule's text seem to differ, implement the rule's exact wording, test both readings, and record the
  question for the owner instead of picking by inference (DECISIONS rev 114).
- **Mistake.** The meter's per-frame feedback flags (slip, cost) were set and never cleared, so the beam
  would stay red after the first sweep. **Rule.** Every per-frame feedback flag gets a reset at the same
  place the frame's other feedback resets (`OverheatLogic.clearFeedback` beside `m.melting = false`).
- **Note.** Chaos at the server's widest corridor (a forged contact) is not a scribbling player: gate an
  abuse at the views real clients send (desktop, phone) and report the forged case separately; a forged
  client can always lift between lines, which R42 accepts.
- **Note.** A remote that gains arguments keeps them optional (`power` nil = the saved mode): an older
  client mid-session still traces, and the engine specs can call the handlers with the old shape.

## 2026-12-05: achievements core (ACH-01 part A)

- **Mistake.** `git rm` stages the deletion, so a later `git commit` of a few named files took the deleted
  `Systems/Notes.luau` with it while `init.server.luau` still required it (a commit that does not build).
  **Rule.** Delete with plain `rm` and stage a deletion only in the commit that also removes its last
  reader; check `git show --stat HEAD` after each commit.
- **Mistake.** The baseline merge gate ran in the same worktree while files were being edited, so its spec
  list mixed old and new code (Data.spec "failures" that were mid-edit states). **Rule.** Take the baseline
  before the first edit and wait for it, or run it on a separate checkout.
- **Note.** A Python heredoc that writes JS regexes needs a raw string: `'\b'` became a backspace byte and
  `'\n'` a real newline inside a regex literal, which parsed and silently matched nothing (0 rows). A parser
  test that asserts the row count (61) caught it.

## 2026-12-05: comet prize (rev 110): a new variant id has more readers than the roll

- **Mistake caught before commit.** `Data/Migrate` kept its own list of valid variant ids, so a saved
  Starfall pet would have been "repaired" to Normal on its next load; the Node play model read every
  `EconomyData.variants` entry, so the comet-only variant entered the ordinary roll there (checked first).
  **Fix:** `Migrate` reads `Economy.VARIANT_INCOME` (one list); `economy_model.loadData` splits `source`
  variants out (`D.cometVariants`); `Data.spec` loads a Starfall pet, `Soc02.spec` rolls 50k ordinary blocks.
- **Rule.** Before adding an id to a config list, grep for every other copy of that list (save repair, sims,
  UI orders, tests that count it) and give each a test with the new id.

## 2026-12-05: 16 players (spec rev 112, 16-players agent)

- The baseline merge gate ran in the background in the same worktree while the hub was being edited;
  its DOM specs loaded the half-edited HubLayout (16 bases, 10 awnings) and "failed" World.spec and
  Materials.spec, so the baseline compared nothing. Rule: run the baseline gate before the first edit
  and wait for it, or run it from a separate checkout of the base commit.
- A walk added beside another walk with the same outer edge (the promenade ending flush with the
  column walks at x 146) made coplanar side faces even on different layers. Rule: a new slab ends at
  least a stud inside the edges of the slabs it lies under or over; World.spec's CoplanarLint catches it.
- A flat cap from a pure number (25 silhouettes) would have cut what a 10-player server drew with Low
  effects (35). Rule: when a cap keeps "no more than before", test it against every mode of the old
  budget (Low and full effects), not only the headline one.
- A sed edit put backticks inside a JS template literal in `economy_sim.mjs`; the merge gate printed an
  empty `economy_sim:` line (its grep finds neither PASSED nor FAILED when node dies on a SyntaxError),
  which reads like a pass at a glance. Rule: after editing a sim, run `node --check` on it, and read a
  gate line with no verdict as a failure.

## 2026-12-05: integration pass 4 (seven branches)

- **Mistake caught by specs, not by git.** Rev 110 added a title (Starstruck) and rev 111, built in
  parallel, made "every title is the reward of exactly one achievement tier" an invariant. The two
  catalogues merged without a conflict marker (`Titles` and `UiText` only showed both blocks side by
  side); only `Achievements.spec` and `Titles.spec` caught the 51st title with no tier. **Rule.** When a
  revision adds to a catalogue that another revision in the same round constrains (titles, notes,
  remotes, analytics names), run both features' specs after the merge and reconcile in code, then note
  the stale counts for the next spec revision.
- **Mistake caught by a check.** A clean merge put GAME_SPEC's "Revision 112" paragraph after
  "Revision 114" (each branch appended at the end of the list). **Rule.** After every merge, list the
  revision lines (`grep -n "^Revision 1"`) and fix their order, not only after conflicted ones.
- **Note.** A renamed module path (`Systems/Notes` -> `Systems/Achievements`) left a branch built
  before it (overheat part A) flipping only the old `Config/Notes` flag; the newer contract says both
  flags flip together. After a rename merge, grep the old name in every merged branch's additions.

## 2026-12-06: beam and modes (spec rev 121)

- **Mistake (rev 69-105).** The beam's whole look, the ember, its light and the overheat tint followed
  per-frame hit flags (this frame melted or not). Those flags alternate on instant layers, at the traced
  edge and whenever the mouse reports moves less often than the screen draws, so the beam blinked while
  held and looked thin on every frame without a melt. **Fix.** One beam style per power mode; the ember and
  tint are held (0.15 s, 0.3 s) past the last frame that set them. **Rule.** A per-frame gameplay flag
  never drives a visual directly: hold it, or derive the look from a state that changes only on a player
  action (the mode).
- **Mistake (rev 105).** "Instant layers open at once" also opened them under every accidental contact
  (the entry click, crossings, a drag carried past the burst grace), which the owner saw as gaps in fresh
  seams. **Rule.** A rule that removes a dwell for weak ice still needs a minimum contact time; test it
  against clicks and crossings, not only against an honest trace.
- **Process.** A fresh worktree has no `ServerPackages` (gitignored), so `rbx-check` reported 33 "Unknown
  require ProfileStore" errors that are not real. Copy `ServerPackages` from the main checkout into the
  worktree (and into any exported baseline copy) before comparing gates.
- **Mistake (layout).** The first centred-cluster check tested the cluster's rects against a list that
  already held them, so every centred placement failed and the code fell back to the corner. **Rule.** When
  a placement "never happens", check that the collision list excludes the rects being placed.

## 2026-12-06: achievements panel and Style wardrobe (ACH-02 / STY-01, spec rev 117)

- **Mistake caught by the baseline gate.** The fresh worktree had no `ServerPackages/` (Wally output,
  gitignored), so the baseline `rbx-check` failed with 33 "Unknown require ProfileStore" errors that had
  nothing to do with the code. **Rule.** Before the baseline gate in a new worktree, copy or install the
  Wally folders (`ServerPackages/`, `Packages/`) and read the first error of a baseline FAIL before
  trusting the count.
- **Applied rule (integration 4).** The baseline DOM specs ran on a `git archive` copy of the base commit
  under `build/ach02/base-tree`, so edits in the worktree could not leak into the baseline.
- **Mistake caught by a spec.** Three header tabs "Zones | General | Secrets" did not fit the 320 px
  phone at the 18 px floor (231 of 220 px), and a 6-pip column on the right left 66 px for a row name.
  Both passed on the 667 px phone the layout was designed for. **Rule.** When a layout adds a column or a
  tab, run its spec on the narrowest frame (320 px) first; give every right column a minimum text width
  and a stacked fallback.
- **Note.** A rule written before a later revision moved its mechanic (rev 111 `pine.od` vs rev 109
  Overdrive in the Forge) stays wrong silently while its mechanic flag is off. When a revision moves where
  a mechanic opens, grep the achievements and titles that name it.

## 2026-12-05: variants visual only (spec rev 122, variant agent)

- **An average factor understates a multiplier's weight.** The variant factor averaged 1.128 per catch
  (−11.3 %), but Show best kept the multiplied pets on show, so without it zone 8 came 28 % later
  (7.99 → 10.24 h) and the prices had to fall 17–42 %, not 11 %. **Rule.** Measure a removed or added income
  factor with the gated sim column, never from its expectation per catch.
- **A price fit can have a cliff.** Zone 2 barely moved with the Thermal Blaster's price (the modelled player
  buys gear while it saves), and Amber at 1,200 or less flipped most runs to "Amber before the Blaster":
  the median jumped from 6.2 to 4.3 min with P25 3.4 and P75 6.4. **Rule.** When probing an early price,
  print P25 / P75 next to the median and keep a price whose distribution looks like the old one.
- **`game-plan guard` reopens a done feature whose AC text changes.** ZON-01-AC1 says "a player with 1,500
  Coins"; restating it for the 1,300 price would set ZON-01 back to todo. The AC still holds at the lower
  price, so it stays as written and only the tests' numbers change.

## 2026-12-06: runners in zones 7-8 (faster runners measured before shipping)

- **Mistake avoided.** The task assumed faster runners fix the loops; a five-value sweep of the runner's
  speed with the real gate showed the opposite (10 failing cells -> 16 -> 37). **Rule.** Before
  implementing an owner-chosen fix, sweep its knob through the gate it is meant to pass and report the
  measured direction; ship only what the numbers support and bring the evidence back for a new decision.
- **Mistake found.** A fixed 40 studs/s "respawn" threshold in the runner's owner-velocity read turned
  off the owner lead for every player above Speed 24 when rev 100 raised the walk to 64. **Rule.** When a
  revision raises a speed or size limit, grep for literal thresholds near that range (`> 40`, `< 30`) and
  derive them from the config.
- **Note.** A penalty capped at its weight (`math.min(over / q, 1)`) stops ranking options once every
  option is over the cap: measure it from the current state (here: from what the runner has already
  wound), not from a fixed free zone.
- **Note.** Experiment runs must disable experimental config defaults explicitly: one run read a
  prototype share left in `EconomyData.json` and looked like a different result. Keep prototype knobs
  at their neutral value in files and pass the value on the command line.
- **Note.** Python on Windows writes `\r\n` in text mode; a `write()` or `print()` into a tracked file
  converted it to CRLF. Open files with `newline=''` (or strip with `sed -i 's/\r$//'`) and check `file`.

## 2026-12-06: integration pass 5 (four branches)

- **Caught by a conflict, would have passed silently otherwise.** ACH-02 froze the carried notes' Coins
  per zone as literals in a spec (it removed the config they came from), and rev 122 refit every zone
  price in parallel. Here the two edits touched the same lines and conflicted; a literal elsewhere would
  have merged clean and failed only in the spec run, and a checklist literal (`ACH-02.md` "+30 Coins")
  would never fail. **Rule.** When a branch moves prices, grep the other merged branches' additions
  (specs, notes checklists, `ACHIEVEMENTS.md`) for amounts derived from prices and restate them.
- **Mistake (tooling).** `resolve-union.py` has no `ours` mode and silently unions on an unknown mode:
  `features.json` got two `"spec_revision"` keys, and `JSON.parse` accepts duplicate keys (last wins).
  Caught by reading the file. **Rule.** Resolve the plan counter with an exact pattern (keep HEAD's line)
  and grep `"spec_revision"` for a single hit after every merge.
- **Note.** `guard --base <main before the lowest new revision>` also checks main's own revision commits:
  rev 123 had restated UPG-01-AC1 (no heater opens note) while UPG-01 stayed done on old evidence, which
  only the guard against the pre-123 base shows. A revision that restates a done feature's criterion
  re-verifies it (new evidence or back to todo) in the same commit.
- **Note.** A branch tip can move while the pass runs (the runner branch merged main's new owner
  choice); record the tip actually merged in the notes table.

## 2026-12-06: one full gate per integration, not per agent (owner: "що в тебе всі агенти чекають")

Each feature agent ran the full merge gate (DOM specs ~970 tests + catch_sim 30 runs per zone, 30-60 min
alone); four or five ran at once on one CPU and every agent sat an hour waiting after its code was done.
Rule: feature agents run rbx-check, their own specs and the sim their change touches; the full merge gate
runs once per integration branch. Brief new agents accordingly.

## 2026-12-06 — Owner look fixes (spec rev 115: thin seams, longer lines, head fade, weather HUD, Synergy card)

- **Mistake (spec).** Rev 105 met "hits are not registered" by drawing every line 22 px wide so the
  corridor could stay at drawn + 2 px; the owner then saw fat, out-of-scale lines. **Rule.** Keep what
  the player sees and what the server accepts as two numbers: the drawn width follows the art (in
  proportion to the face), the hit corridor follows the hand (`HIT_PX`), and gates that measure "beside
  the line" measure from the corridor's edge.
- **Caught by a gate.** Undoubling the count (fewer, longer lines over the same length) changed thaw
  times although the line length and dwell budget were the same: R14 charges a hand move per line, so
  with half the lines the kitted top player cracked a Divine Core in 37.4 s, under the 45 s +- 15 %
  gate. **Rule.** A layout change that alters the line count reruns `trace_sim --check` times (not only
  layout specs) and tunes the rarity factor in its own commit.
- **Mistake (layout).** A layout rule checked in one metric (face units) passed in the spec and failed on
  real faces whose trace-face scale is smaller. **Rule.** Check spacing rules in the smallest metric any
  real block of the zone is drawn at; keep that metric a literal per-zone table (deterministic layouts)
  and let a spec prove it is at most every real face's scale.
- **Near miss (UI).** One added text line made the Synergy card a row taller and broke the "one gap from
  Coins" rule on the 280 px Android frames, then on the iPad when moved beside the tiles. **Rule.** When
  a card gains a line, run its layout spec over every HUD frame first and look for a row it can share
  (the name beside the title) before adding height.
- **Process.** `lune_env` does not install Roblox datatypes (`Font`, `UDim2`, ...); a probe that requires
  a UI layout module fails in `Theme` until it copies them into `env.globals` as `run_specs.luau` does.
  Pure rules that a spec file mixes with engine-bound ones (Weather.spec needs Workspace) go in their own
  pure spec so they run offline.
- **Process.** `game-plan guard --base <before the reserved number>` reported an error on UPG-01, which
  this branch never touched; it came from main (rev 123 changed a done feature's acceptance). **Rule.**
  Before acting on a guard error, `git diff <base> HEAD -- design/features.json` to see whether main
  already carries it, and report it instead of fixing another revision's plan.

## 2026-12-05: gamepad hints (spec rev 120, gamepad hints agent)

- **Mistake in the design, caught by the owner.** The Menu action was bound to Y only, with no glyph
  anywhere, so the owner looked for the menu on the D-pad, R1 and L1 and never found it. **Rule.** Every
  gamepad action that is not the genre's obvious button (R2 to fire, A to confirm, B to back) gets the pad's
  own glyph where it acts, and the common "menu" presses (D-pad, shoulders) lead to the menu when they have
  nothing else to do.
- **Check before binding.** Binding the D-pad as an input action could have taken it from Roblox's
  selection navigation, which no offline check can show. **Rule.** Keys that Roblox's own UI navigation
  uses are watched (UserInputService), not bound, and act on release so the same press is not used twice.
- **Note.** Corner glyphs need a check against what is already in the corner: the rail button's badge
  dot sits top-right (Y goes top-left), and a 24 px glyph would cover half of a 48 px Close X, so the B art
  replaces the X there instead.

## 2026-12-06: rev 116 runners in zones 7-8 (bigger chase space)

- **Mistake caught by the sim.** Scaling the chase space (leash 45 -> 108) but not the re-freeze distance
  (60 studs) made a standing owner's pet re-freeze 5 s after the crack instead of about 20. **Rule.** When a
  space or speed is scaled, list every distance the mechanism reads (steering, leash, give-up, re-freeze)
  and scale them together or say why one stays; measure the timing that a player feels, not only the gate.
- **Near miss.** A speed knob that passed the loop gate (1.3) put a catch-time median exactly on its limit
  (13.8 of 13.8 s). **Rule.** Sweep a speed knob through the catch-time gate too and keep a margin.
- **Note.** A test guard in studs that stands for a time (how far a pet is drawn off its path on a jittery
  link) breaks when the speed rises; express it in seconds of the pet's run and keep the old floor.

## 2026-12-06: integration pass 6 (three branches)

- **Mistake avoided (spec conflict).** The gamepad branch merged an older main, so its side of the
  GAME_SPEC conflict carried the pre-117 Achievements panel text and the pre-121 Mode control text
  (48 px buttons, `1` `2` `3` glyphs). Taking the branch's side for its rev 120 lines would have silently
  reverted two later revisions. **Rule.** In a spec conflict, find the newest revision that touched each
  bullet on either side; keep that text and add only the other revision's delta.
- **Note (tooling).** The shared merge gate prints only "check FAILED" for catch_sim; the failing cells
  had to be re-read by hand. Integration 6's copy (`build/int6/merge-gate.sh` in worktree
  `agent-abdb8c195ce308439`, gitignored) keeps the full trace_sim and catch_sim output beside it and
  lists every failing cell; fold that into `Sandbox/thaw-a-pet/merge-gate.sh` for the next integration.

## 2026-12-06: spec rev 124, Heat is access only and the false overheat (heat-access agent)

- **Mistake (UI, rev 114).** The overheat bar hid the moment the client's own prediction filled
  (`not mt.over`) and the server's notice then cleared the meter and flashed the bar empty. The one
  moment the bar mattered, it showed nothing, and the owner read the overheat as a random kick-out.
  **Rule.** A failure meter shows its full state at the failure, at least until the failure's own
  feedback ends; never hide or reset it on the frame it fills.
- **Mistake (protocol).** A report the server took and then refused (range, face, movement) sent no
  re-sync, while the client kept its samples; the meters drifted apart (up to 8.4 % in the pipeline fuzz)
  until a later report's drift check, and that later report could overheat first. **Rule.** Every server
  path that drops samples the client already applied re-syncs the client when the dropped report carried
  any.
- **Rule (server-authoritative failure).** When the server alone decides a failure the client predicts,
  it checks what the client last showed and gives one bounded grace when the two disagree (rev 124: hold
  at 95 % for 0.75 s, once per attempt). Bounded so a client that lies gains at most the grace.
- **Note (method).** The false overheat could not be replayed from the owner's session (no samples were
  logged). `tools/sim/trace_pipe.luau` models the whole client/server pipeline offline with latency,
  jitter, hitches, refusals and rate limits; a deliberate divergence (`blind`, `mute`) proves the gate
  can see the failure class. Build such a pipeline model before guessing at a desync.

## 2026-12-06: OVH-03 tool stats (overheat part C)

- **Mistake avoided late.** I edited `EconomyData.json` while the baseline gate was still running in
  the same worktree, so the "baseline" would have measured half-changed files. Stopped it, restored the
  file and re-ran the baseline in a separate detached worktree (`git worktree add --detach`). **Rule.**
  Take the baseline in its own clean worktree before the first edit, never in the tree being changed.
- **Mistake caught by the type hook.** Moving the pets' caps from `overheat.petCaps` to `talents.caps`
  (one source) left `OverheatLogic.stats` reading the deleted key. **Rule.** Before deleting or moving a
  config key, grep it in `src`, `tests` and `tools/sim` and move every reader in the same change.
- **Test that enumerated unreachable states.** TAL-01-AC5 drew every skill line with "(max)" whatever
  its strength; Frost aura's cap line ("... cooling +20% (max)") is 41 characters but no Frost aura
  species can reach the cap. The spec now draws "(max)" for a skill only where `skillLine` says it is at
  the limit, as `BonusLogic.compute` does, and the longest reachable line is recorded (35). **Rule.**
  Length and layout tests enumerate the states the code can produce, and note the unreachable worst
  case so a later species or rarity re-checks it.
- **Note.** An offline spec cannot require a server system that loads `ServerPackages` (ProfileStore)
  through `PlayerData`; check such a system by its source text, as the SkillFx specs do. A fresh
  worktree also needs the gitignored `ServerPackages` copied in, or luau-lsp reports 33 unknown
  requires.
- **Mistake caught on resume (paused WIP).** The paused branch had grown `Logic/OverheatLogic` (row
  helpers, `fromSources`) and moved its `petCaps` key, while another agent was fixing a false overheat in
  that same file; the merge would have collided in the meter's module for no reason. The resume moved the
  part C code into its own `Logic/ToolStatsLogic`, restored `OverheatLogic` to main byte for byte and kept
  `overheat.petCaps` (a spec checks it equals `talents.caps`). **Rule.** Before resuming a paused branch,
  diff it against main per file and against the file-ownership list; anything that touches a file another
  live agent owns moves behind a hook or into a module of your own.
- **Note.** The new type solver rejects a table assigned to an annotated optional when a loop variable
  has been narrowed (`st ~= "max"` made `st` read as `"max" | string`); cast the fields (`st :: string`).
- **Mistake avoided (a failing gate is not always a price problem).** The tool rows failed G2 (Daily
  day 7 / session 0.849 > 0.83) with every §1 window met. A rows-only retune failed too (0.865) and the
  full refit to main's pacing passed G2 but broke the first-claim gate. Running the gate's own number
  per variant (rows on / off, overheats on / off) and tracing the worst seeds showed the cause: income
  fell 17 % inside the session when the follower refresh swapped two Income huddles, a flip-flop the
  model already had on main (7 flips on 12 seeds) that the rows' extra pen trips exposed. Fixing the
  model (huddle gain on the same baseline as its cost, best net first) passed every gate with the draft
  prices. **Rule.** Before retuning prices for a max-over-seeds gate, trace the worst seeds and check
  whether the outlier is a model artefact.

## 2026-12-06: secrets (spec rev 119, SEC-01 / SEC-02)

- **Mistake (in the paused WIP).** Walk-in hideouts were sized for the default rig (5.4 studs inside, a 5.6
  gap with caps at 5.6 over it). The game keeps each player's own avatar, and tall avatars catch their head.
  **Fix.** 7+ studs of headroom and 3.6 x 7 openings; World.spec measures the headroom over each hideout's
  spot. **Rule.** Anything a player must walk into is sized for the tallest avatar the game allows, not the
  default rig, and a spec measures it.
- **Mistake (in the paused WIP).** A prompt on the ice inside the well's walls: `RequiresLineOfSight` casts
  from the camera to the centre of the prompt's parent and excludes only that part, so the prop's own rim
  could hide the prompt. **Rule.** A prompt's part stands proud of its own prop; read the engine doc for what
  a check excludes before relying on it.
- **Near miss.** A placement search that raises "no room" passes offline and can still stop the world build
  in Studio, because the offline Random is not Roblox's and the surrounding decor lands elsewhere. **Rule.**
  A builder that places into existing decor needs a deterministic fallback (here: replace ordinary decor in
  the footprint) and a warning, never an error on layout luck; the spec asserts the fallback was not needed
  offline (`Missing_<area>` = 0).
- **Test mistake.** `{ zones = nil }` as an override table changes nothing (a nil field is absent), so the
  "locked zone" case ran with every zone open (the spec failed and showed it). **Rule.** Override with a value
  (`{}`), never nil.
- **Note.** "No secret marker in the Workspace" also covers build counters: they live on the server-only
  anchors folder, and World.spec scans every Workspace name and attribute for "secret" / "sec.".

## 2026-12-06: a pinned row costs every form its height (FOL-05 quick follow)

A strip pinned above a panel body takes its band from the pane / page decision as well as from the list: the
Average Windows laptop body lost the pane once the 60 px band was counted. **Rule.** Measure a new pinned row on
the real body sizes of every HUD frame (`tests/QuickFollow.spec` DEVICES) before choosing its place, feed the
reduced height to `CollectionLayout.choose`, and look for space it can share (the count line beside the tiles)
before taking a whole row.

## 2026-12-06: the pet in the ice changed shape on approach (spec rev 127, silhouette agent)

- **A level of detail that changes the outline is a visible bug, not an optimisation.** Codex audit 3.2
  added a far tier (the body plan's generic 6-9-part silhouette beyond 90 studs) to save parts; the 12-04
  fix stretched it to the pet's box, which made the size match and hid that the outline still did not.
  Translucent ice shows every swap. **Rule.** A cheaper far model must be the same shape at its switch
  distance (outline within a pixel there), or there is no far model; a matching box is not a matching
  silhouette.
- **Measure what the cheap tier buys before keeping it.** The tier halved the ice parts of a zone (363-464
  vs 818-992 on arrival), but the client already draws up to 109 full pet models in the hub, and the burst
  the audit was about is solved by the build queue alone (44 parts a block, 48 a frame). An outline-safe
  reduction would save only a third (parts within 0.1 stud of the rest), so the right call was one shape.
  **Rule.** Price a level of detail against the existing draw caps and the queue, and against the
  shape-preserving alternative, before adding a second model.
- **Test the code path, not a copy of it.** The old spec rebuilt "exactly as IceController draws it" by
  hand. The pet builder now lives in `Shared/IcePet` (no camera input), the spec compares its model with the
  thawed runner part for part for every species, size and look, and an offline source check fails if
  IceController draws a pet any other way.

## 2026-12-06: integration pass 7 (five branches)

- **Caught by a conflict (a relative change).** Rev 124 scaled the Legendary..Divine thaw factors by 0.8
  on its old base (Divine 8.5 -> 6.8) while rev 115 had raised Divine to 9.2 on main. Taking either side's
  number would have dropped the other revision's intent. **Fix.** Re-apply the branch's scale to main's
  current values (9.2 -> 7.36) and re-measure (Divine core 46.1 s with the kit, gate PASS). **Rule.** A
  revision that scales a table records the scale and the reason beside the result, so a merge can re-apply
  it; the merger re-measures, it never copies the branch's measured times.
- **Mistake caught late (reading output).** After merging main, rbx-check printed PASS and I read only
  its last three lines; main's Ember commit had left an unused `Rarities` require (a selene warning) that
  only the gate's full summary line showed. **Rule.** Read the `lint/types` line of every rbx-check, not
  only PASS: a warning is a defect to fix or report.
- **Caught by the full gate only.** Rev 119's secret props passed World.spec, PlacementLint and the secrets
  specs on their branch, but took the hub to 9 materials and the Sanctuary to 10 (`Materials.spec`, limit
  8), a spec the branch never ran. The gate's one-line summary also showed only the hub; the Sanctuary sat
  on the next line of the same error. **Rule.** A branch that adds world parts runs Materials.spec with
  World.spec; a reviewer reads a failing spec's whole message, not its first line.
- **Note (main moves with code).** The brief said main was Integration 6 plus docs; by the gate it held
  two code commits (Minecart Rat helmet, Ember odds). Check `git log HEAD..main` right before the gate and
  merge main first, so the gate covers what the coordinator fast-forwards.
- **Note (sim order).** Since OVH-03 `economy_sim --check` stops at once without
  `tools/sim/out/overheat_rates.json`, which `trace_sim` (`--check` or `--only overheat`) writes; in a fresh
  worktree run trace_sim first (the merge gate already does). The file is measured output, not gitignored:
  never commit it.
## 2026-12-06: spec rev 125 thaw feel (thaw-feel agent)

- **Mistake (feel).** Two "safety" timers stacked into dead time the owner felt as lag: a 0.4 s warm-up
  on every stroke and a 2 s walk-leg timeout when the thaw spot was blocked. **Rule.** Every guard that
  delays the player's first visible response needs a budget (here: tracing within 0.3 s of the click)
  and a spec that measures the worst path, not the happy one.
- **Mistake (rule shape).** R42 "only moving time counts" was a fairness rule that made a held miss free;
  the owner read the red beam without a filling bar as "it does not register". **Rule.** Feedback and
  cost must agree: if the beam shows a miss, the meter moves.
- **Mistake (camera).** Focus cut to a provisional framing, then framed again after the walk and the
  stance turn. **Rule.** Frame once, blended from where the camera is; allow one bounded reframe only
  when the character really ended somewhere else.
- **Note (method).** Faster cost curves change the sims' repro gates too (the pipe divergence stopped
  reproducing at the old factor): re-check that every "repro" gate still fails without its fix.

## 2026-12-06: rev 128 no pet sales (Starter Pack and Thaw Charge removed)

- **Mistake caught before commit.** The retired-receipt path logged `PurchaseRetired`, but
  `Analytics.custom` refuses any name missing from `Analytics.CUSTOM`, so the event would never have
  reached the dashboard and no test failed. **Rule.** A new analytics event goes into the whitelist in the
  same change, with a check that reads it (NoPetSales.spec reads both the whitelist and the call).
- **Near miss (silent argument shift).** `Ice.crack` and `Pets.grant` lost their `bound` argument. Tests
  require modules `:: any`, so `rbx-check` passes stale calls: `Ice.crack(p, b, nil, nil, "catch")` would
  have run with mode nil, not "catch", and no error. **Rule.** After removing a positional parameter, grep
  every call site in `src` and `tests` and fix each one; the type check does not see test callers.
- **Note (Roblox).** A retired developer product must stay known to ProcessReceipt: `NotProcessedYet`
  never refunds and retries at every join and purchase (MarketplaceService.ProcessReceipt docs). Resolve
  it once with nothing granted, saved like any receipt, and tell the buyer.
- **Note (tooling).** Cutting a test out by "the next `end`" stopped at a nested block's `end` twice;
  cut from a test's header to the next test's header (or the file's last `end`), then run the spec.
## 2026-12-06: base synergies (spec rev 129)

- **Mistake (economy model).** The first model of base synergies kept an active base synergy on show for
  good, as the server's Show best does. The modelled player then kept three Pine commons (Masked Bandits)
  on show into the Sanctuary, and the free profile's zone 8 slipped from 7.89 h to 10.40 h (G1 MISS).
  **Rule.** When a rule makes the game keep something automatically, model the player who undoes it by
  hand once it stops paying (here: store the members when the synergy gains less than the income its
  slots keep off show). Then read the pacing table before suspecting the prices.
- **Note.** A synergy that acts on show costs exhibit income, which a follow synergy never does
  (followers earn nothing, R40). Low-rarity base synergies are worth it early and become a trade-off
  later; the tab's "n/m on base" plus the player's income/s is what tells them.
## 2026-12-06: spec revision 130 (Ember pit, exhibit size, serpent jaw)

- **Mistake caught by a probe.** Reading a zone's "side" from the landmark's bounding box put Amber's Ember pit on
  the path side: its rail tunnel stretches the landmark's box across the zone. **Rule.** Derive a layout side from
  the thing it must avoid (here Path1's direction), and let a world test check the result against the built world.
- **Mistakes caught by review and a test.** The first exhibit rooms let the back row reach the back wall, where
  the pen's future decor slots stand (caught reading Config/Style), and measured the tag's clearance from the
  bobbing head while the tag rule (tagHeights) measures from the resting one (caught by ExhibitSize.spec).
  **Rule.** When a room is cut from a shared space, list every neighbour (other slots, steps, walls, decor slots,
  tags, ceiling), use the neighbour's own rule, and test the rooms against the built pens too.
- **Note (trade-off).** "Real relative size" with one base scale cannot keep both a 1.6-stud tiny pet readable and
  a 15.6-stud huge pet uncapped in a 5-stud slot; say so with the numbers (probe at several scales) instead of
  promising that only the rarest are capped.
- **Note (tooling).** Pets01.spec and Exhibit.spec do not load in the offline runner (HttpService); a temporary
  stub runner proved the changed tests, but the stub's constant GUID breaks an unrelated uid test. Record such runs
  as offline evidence and leave the full suite to Studio.

## 2026-12-06: rev 131 join loading cover (JOIN-01)

- **Mistake (owner screenshot).** Every Studio check started after the game had settled, so nobody saw the
  first two seconds of a join: Coins "0" from the label's initial text, and Home / Settings / Daily laid out
  on the `TopbarSafeInsets` ScreenGui while it still had the whole screen's size (Roblox's top bar had not
  measured itself), centred at (h - 48) / 2 over the rail. The layout code was right for every size it was
  tested with; the size it got first was not one of them. **Rule.** A layout driven by a dynamic inset
  (`TopbarSafeInsets`, `GuiService.TopbarInset`, safe areas) must reject a provisional size, not trust the
  first one: check that the area is where it can be (the strip above the safe frame) before laying out.
- **Rule.** UI that shows a server value starts hidden or empty until the value arrives; never seed a label
  with a plausible default ("0", "Level 1") that a player can read as real.
- **Rule.** Every Studio checklist for HUD work includes a join recorded from the first frame (video or a
  contact sheet), on the phone preset and a desktop window, not only screenshots after the game settles.
- **Note.** The join cover's rules live in ReplicatedFirst (it runs before ReplicatedStorage replicates), so
  its palette is a copy of the Theme kept equal by a spec, not a require.

## 2026-12-06: integration pass 8 (five branches)

- **Caught by the type checker only (a removed field).** Rev 128 removed `bound` and `paid` from
  `Rewards.Prize`; SEC-01 (rev 119), merged into main after rev 128 had branched, read both in
  `Systems/Catch.luau`. Git merged clean; only luau-lsp failed. **Rule.** When a branch removes a field, a
  key or a function, grep the integration tree (not the branch) for its readers right after the merge, and
  run rbx-check after every merge, not once at the gate.
- **Mistake avoided (duplicate decision).** The thaw-feel branch had merged rev 124 on its own base, so its
  copy of "Spec revision 124" sat at another place in DECISIONS than Integration 7's; git unioned both into
  two entries (one with an extra note). **Rule.** After every doc union, `grep "^## " <file> | sort | uniq
  -d` must print nothing; keep the superset entry.
- **Note (refit order).** A branch's price refit made against an older main is not wrong by itself: check
  the merged tree first (`economy_sim --check`) and refit only on a failure. Here rev 129's prices passed
  on the merged tree (zone 8 8.57 h), so no second refit moved the prices again.
- **Note (re-measure).** Rev 125 changed no rarity factor, but its 0.12 s warm-up took 1-2 s off every
  block (Divine core 46.1 -> 44.4 s with the kit): a feel change moves the spec's measured times too, so
  the merger re-runs `trace_sim --times` after any Trace constant change.

## 2026-12-08: rev 132 pet sounds trimmed to Follow / Base (PSND-01)

- **Mistake caught before Studio.** Put on base (rev 129, `HuddleBase`) had its only base sound from the pet
  voice layer: that remote sends no exhibit Notify, and the voice controller diffed the synced exhibit. Deleting
  the voices would have left the action silent. **Rule.** Before deleting a feedback layer, list every action it
  sounded and check each one keeps a cue from what remains (a Notify, a state diff); add the missing trigger at
  the source (here `Exhibit.tellSet`), not a second diff.
- **Mistake (hidden de-duplication).** "One sound for Follow them" held only because every new follower fired
  `pet_follow` at the same delay and the 0.2 s cooldown dropped the rest; a quick-follow swap popped and puffed at
  once. **Rule.** "Once per action" is decided in pure logic per state change (`FeedbackLogic.followCue`) and
  pinned by a spec, never left to a cooldown's timing.
- **Note.** A generator that wrote two files (SoundBank feel block and PetVoices clips) was cut to one; running
  `apply_feel_bank.py manifest art/audio/feel_manifest.json` and seeing no diff in `Config/SoundBank` proved the
  cut kept its output byte for byte.
## 2026-12-08: spec revision 133 (pet builds, Active on top)

- **Mistake caught (a header action moves the pane rule).** One more single-mode list action wraps the header
  on the laptop body, and `CollectionLayout.choose` measures the pane with that header: the Average Windows full
  body flipped from pane to page in `tests/PetsPanel.spec` (the real panel, under the strip, was already a page
  since rev 126). **Rule.** Any change to `SINGLE_ACTIONS` / `RELEASE_ACTIONS` or a header width reruns
  PetsPanel, QuickFollow and TradeHooks specs, and the result is stated in DECISIONS, not discovered at the gate.
- **Mistake caught (shortest phone body).** The Builds step's two-column form (204 px) did not fit the 184 px
  Galaxy A06 / A16 bodies; the spec's "no scrolling on a HUD frame" check found it before Studio. A third form
  (a side column for the tick and Close, 144 px) fixed it. **Rule.** Every overlay step is checked on the 13
  HUD frames for "no scrolling", including the 184 px bodies, not only the 667 phone.
- **Note (schema pins).** A schema bump touches every spec that pins `Migrate.CURRENT` / `Template.version`
  (Data, Achievements, AchievementsEngine, Spark here): `grep -rn "CURRENT).toBe\|version).toBe" tests/`
  before running the suite.
## 2026-12-08: spec revision 136 economy pass (thaw x2, rarity factor, Epic+ income, one refit)

- **Mistake (scripted edit hit the wrong array).** A regex meant for `tool.prices` matched the first
  `"prices": [` in EconomyData, which was `follow.prices`, and wrote the tool prices over the follow slots.
  Caught in the price diff and restored. **Rule.** A scripted JSON edit anchors on the owning key (parse and
  write the object, or match `"tool": { ... "prices"`), and the diff of every price array is read before a
  sim uses the file.
- **Mistake (line endings).** A Python text-mode write turned GAME_SPEC.md into CRLF on Windows (a whole-file
  diff). **Rule.** Scripted doc edits read and write bytes (`open(p, "rb")` / `"wb"`) or use the Edit tool;
  check `file design/GAME_SPEC.md` says no CRLF before committing.
- **Mistake avoided (a sim gate that only looked green).** trace_sim's flow and segment cells built their
  states without the game's tool, so a power-gated rule (instant from P 30, brittle from P 100) was never
  exercised there. Attaching the tool turned the carried-drag gate red on the P = 200 cells: brittle ice
  closes a line after BRITTLE_CONTACT, which the gate had not been told about. **Rule.** A rule keyed on a
  state field (here `Tool.weak`, the band) must be set in every sim state the same way the game sets it;
  when it turns a gate red, the gate learns the documented rule, it is not loosened.
- **Note (first-session price after slower blocks).** Doubling the class seconds moved zone 2 to the top of
  its window (6.1 min); the refit's curve fits zones 3-8 only, so Amber and Coral are checked by hand with
  the first-claim table (a Daily claim at 10 min is the case that breaks Coral first).
- **Note (G4 after an income raise).** A rarity income raise lifts the x24 stress tail more than the free
  pacing (2.50e16 kept playing at Aurora 750T); the late heaters that no free run reaches are the lever, not
  the zones.
## 2026-12-08: ICE-06 shared blocks with reservation (offline)

- **Audit before build.** A plan feature still `todo` can be mostly built: R5's reservation came in with
  rev 24, 69, 93 and 106 under other features. The gaps were narrow (death, respawn and zone releases; the
  refusal order; the cue). **Rule.** Before building a plan feature, grep the spec rule and the systems for
  it and list "existed vs missing" in the feature note first.
- **The refusal order is player-facing.** `canTrace` checked reach and Heat before the reservation, so a B
  20 studs away was told "Move a little closer" about a block A held, and the client (which checks the
  reservation first) and the server disagreed. **Rule.** When a handler has several refusals, order them
  by what the player can do about it, and keep the client's pre-check in the same order.
- **Sims read constants from source text.** `trace_sim.luau` parses `Ice.RESERVE_TIMEOUT = 8` out of
  Ice.luau; replacing the literal with `ReserveLogic.TIMEOUT` would have failed its assert. **Rule.** Grep
  `tools/` for a constant's name before moving it; keep the literal and mirror it, with a spec that checks
  both are equal.
## 2026-12-08: rev 134 Forge railway yard and collapsed mine

- **Mistake (colour without the palette).** I picked timber browns, a rust roof and an obsidian black by
  colour, but MAT-01 folds and lifts them after the build: Basalt becomes the palette rock lifted 50 %
  towards pale grey, Metal and CorrodedMetal become SmoothPlastic, Wood is lifted 0.6 (every wood comes out
  the same tone) and TP_Brick tiles at 1 stud. Review round 1 saw "the same brick texture everywhere" and a
  flat orange roof. **Rule.** Before choosing a material for a look, read `Config/MaterialPalette` (fold,
  lift, StudsPerTile) and decide per role: textured palette material, or painted SmoothPlastic with a reason.
- **Mistake (painted rock).** Switching the big crag masses to painted SmoothPlastic made them a flat void
  (round 2). **Rule.** Large rock stays on the textured palette material; break its outline with boulders,
  snow and a silhouette prop instead of a darker flat colour.
- **Mistake (roll after the mirror).** The Forge layout is built in a local frame and mirrored to the
  path's side (`W`). The tipped cart's roll was applied inside `oreCart`, after `W`, so on the mirrored side
  its open tub faced away from the yard. **Rule.** Any rotation applied after a mirror takes the side's sign
  (`tip * d`); check the result in the mirrored layout (Studio's Forge has d = -1), not only the offline one.
- **Note (Studio vs offline layout).** Offline `World.spec` passed while Studio failed twice: PlacementLint
  "even" on five spires and a slag pebble 0.25 studs outside the footprint, both after `settle()` nudges that
  only happen with Roblox's Random. **Rule.** Keep landmark props 5 studs inside the footprint radius and
  spread clumps with clearly different neighbour gaps; run the Studio build before calling a layout done.
- **Note (long Studio calls).** A strict world rebuild or a World.spec run drops the execute_luau connection.
  Run it in `task.spawn`, write the result to an attribute on the temporary patch folder and poll the
  attribute; the build itself finishes.

## 2026-12-08: Integration 9 review fixes (ICE-06, rev 136, spec rev 139)

- **Mistake (an unprotected server loop).** The ICE-06 sweep and the zone refill ran in one `while true`
  loop with no `pcall`: one runtime error in either would have stopped every reservation release and every
  refill for the server's life. **Rule.** Every long-lived server loop wraps each independent step in its
  own `pcall` with a `warn`, and a loop over many records isolates each record (`Ice.sweep`'s
  `sweepBlock`), as `CoreIce.step` already did.
- **Mistake (a literal that depended on tuned numbers).** The re-frozen block's 90 s was right for rev 69's
  thaw times; rev 136 doubled the class seconds and raised the rarity factor, and nobody re-checked the
  literal, so a Divine in a Titan block (108 s of dwell) could never be finished. **Rule.** A time limit on
  an action derives from the action's own formula (here `EconomyLogic.refreezeSeconds` from R14) and has a
  sim gate across the content matrix (`trace_sim --only refreeze`), so the next economy pass trips it.
- **Mistake (fail open on a missing input).** `TraceLogic.instant` allowed instant layers when a melt had no
  tool, and a malformed `instantFrom` would have opened them for every tool. **Rule.** A permissive rule
  needs its input present and valid; missing or malformed means the strict side, and the tests that want
  the permissive side set it explicitly.
- **Mistake (a reply without its subject).** The client's TraceBegin refusal handler ended whatever focus
  was open, so a late refusal of block A could end focus on block B. **Rule.** An asynchronous refusal names
  what it refuses (`reject.blockId`), and the client acts only when it matches.
## 2026-12-08: rev 135 Polar Observatory, a walk-in building

- **Mistake (repeated: wood texture on small parts).** Rev 134's lesson said timber read as brick, and I
  still built the furniture, door leaves and gables in Wood; review round 1 saw "red brick" desks and doors.
  **Rule.** Wood (TP_Wood, lifted 0.6) only on large planes (floors, decks); furniture and anything under
  about 3 studs a side is painted SmoothPlastic, with grooves or straps where it must read as planks.
- **Mistake (the landmark is not alone in its footprint).** World/Biome adds ice slabs round every
  landmark after the builder runs, clear only of `Architectural` boxes, and its dressing clusters stop 10
  studs outside the radius. A building with a door got slabs against its porch and rock clusters on its
  walk. **Rule.** A landmark players enter sets `EncaseFrom` / `EncaseAway` / `Approach` (world/Biome) and
  the review checks the views from the path, not only the landmark.
- **Note (interiors and weather).** Particle snow is emitted round the camera and falls through roofs, so
  every walk-in space needs the `Indoor` tag (`IndoorRadius`, `IndoorTop`) or it snows indoors. Frost caps
  (`Scenery.frostCaps`) also land on indoor furniture unless the model carries `Indoor`.
- **Note (night in Edit).** An Edit-mode shot at ClockTime 21 shows day lighting: the night look is applied
  by the client's WeatherController in Play. Judge warm interior lights at night in Play, not in Edit.
- **Note (symmetric sectors).** Keeping slabs "behind" a landmark with a sector centred on its back put
  one slab on each side, a mirrored pair. Offset any keep-out sector from the axis of symmetry.
- **Note (Luau compile limits are not in rbx-check).** The Play walk found the client bootstrap stopped at
  CollectionController: "Out of local registers ... exceeded limit 200" (more than 200 locals in one
  function or chunk), on main and on Integration 9. luau-lsp and StyLua pass such a file; only the compiler
  sees it. **Rule.** When a module grows by hundreds of lines, compile it (`luau.compile` in lune) or
  start Play and read the console before calling it done.

## 2026-12-08: rev 137 Sanctuary as a woodland in a holy bloom

- **Mistake (a square ring turned against a square crown).** The first halo was a square turned 45
  degrees to the crown block at 1.18 x its half size; the crown's corners (half x 1.41) poked through the
  bars, and the review saw planks stabbing out of every tree. **Rule.** A frame round a square block is
  aligned with it, or clears its half diagonal; check corner distances, not face distances.
- **Mistake (decals lifted over every disc float above the snow).** To avoid sharing a plane with the
  thaw patches (tops 0.06 to 0.34) the ground veins were put at 0.37 and 0.405; where no patch lay under
  them they hung 0.25 over the snow and read as ropes. **Rule.** A flat ground mark goes in the slot
  between the snow (0) and the lowest patch (0.06), at 0.03; patches simply cover it. Overlap between
  neighbouring strips is removed by mitring the polyline at each bend, not by alternating heights.
- **Note (the cold grade shifts warm pastels).** Under the zone's cold grade a pale gold on a texture
  (Marble folded to TP_Sandstone) read as sand, and a cool pink as lilac. Use smooth, deeper golds and a
  warm rose, and judge colours in a screenshot of the zone, not by hex.
- **Note (pale silhouettes lose their meaning).** A willow (flat crown, square foot, straight strands)
  read as a tree in green and as a table or pavilion once gilded white. When a transformation recolours
  a prop, re-check its silhouette: break flat slabs, replace square feet with roots.
- **Note (Studio patch swaps).** Moving a patch folder's children out leaves an empty folder of the same
  name; the next import then sat beside it and `FindFirstChild` found the empty one. Destroy the patch
  folder after the swap. Long builds and test runs in `execute_luau` drop the connection: run them in
  `task.spawn` and read the result from an attribute.
- **Mistake (scatter helpers that know nothing about the building they surround).** The landmark's
  `ringOf`/`groveOf` drew radii from 34 studs, inside the 80 x 52 bottom terrace, so lilies and a rowan
  stood in the terrace walls; cluster companions 3 studs apart cut into each other once a lily grew to
  three spread stems. Nothing caught it because PlacementLint does not lint clipping. **Rule.** A scatter
  round architecture takes a keep-out predicate built from the architecture's footprint, companion gaps
  scale with the companions' footprints, and a spec asserts the footprints never overlap (offline boxes
  are enough to catch it before Studio).
## 2026-12-08: CollectionController past the 200-local limit (client bootstrap stopped)

- **Mistake (a module that type-checks but does not compile).** Rev 126 (quick follow) and rev 133
  (Builds step) each added module-level locals to CollectionController until its main chunk held more
  than 200 (Luau's limit per function): "Out of local registers when trying to allocate refresh". StyLua,
  selene, luau-lsp, the Lune specs and rbx-check all passed; Roblox refused to load the module, and the
  client loaded its controllers in one unprotected loop, so nothing after it ran (no HUD, no weather).
  **Rule.** `node tools/rbx-check.mjs` now compiles every file in src/, world/ and tests/ at levels 1
  and 2 (`tools/compile-check.luau`, Lune) and fails on any compile error; it warns when a main chunk
  has fewer than 40 locals free. A big UI module keeps its state and its instance references in tables
  (`st`, `ui`) and builds its parts in per-section functions, not in a hundred module locals.
- **Rule (one broken controller must not take the client down).** `init.client.luau` loads, inits and
  starts each controller under `xpcall`, warns with the controller's name and a traceback, and skips the
  later steps of a controller that failed.

## 2026-12-08: out of the world (spec rev 141, owner question on cheat-proof limits)

- **Mistake (a collision is not a server limit).** The 2026-12-04 boundary walls closed every area for
  honest players, and R13 returned anyone found in a locked zone. Between the two, the server's rule
  treated "outside every zone" as allowed, which also covered everything past the walls, above them and
  under the ground. Noclip and fly exploits ignore collisions, so the edge of the map was only a client
  physics limit.
  **Rule.** A server position rule lists where a player may be (the lobby, the zones, the gate
  passages, a height band) and treats everything else as outside. It never treats "not in any forbidden
  box" as allowed. The shapes come from shared data that the world builder also uses
  (`Logic/WorldLimits` feeds `world/Bounds`), never from Workspace parts. A spec checks the built world's
  walkways, anchors and landmarks against them.
- **Rule (grace after server moves).** Any "returned after N seconds outside" clock starts no earlier
  than the server's last move of that character (`Movement.movedAt`). Then a spawn, a return or a QA
  teleport can never trigger its own correction.
## 2026-12-08: hub pens over a neighbour's apron (spec rev 142)

- **Mistake (gaps between boxes, not between frontages).** Rev 112 added a south row of six pens and checked
  only that no two kerbs came within 12 studs. The row was wider than the space between the column walks,
  so its end pens stood in the column walks' line and their aprons (the walk in front) covered pens 5 and
  10; the owner saw one pen's yard running into the next one's free space. The corner views were in the
  checklist but no spec measured frontage. **Rule.** A pen, stall or any building that opens onto a walk owns
  its plate (everything of it on the ground) and its apron (the free ground in front); a layout spec checks
  that no plate or apron reaches into another's, that row neighbours keep one equal gap and that a row's end
  keeps at least that gap on its open side, and a builder spec checks the built object stays inside its plate
  (`tests/HubPens.spec`, `tools/sim/hub_pens_probe.luau`).
## 2026-12-08: the observatory dome's panels overlapped (spec rev 140)

- **Mistake (a curved surface from rectangles sized to its widest edge).** Rev 135 built each dome ring
  from rectangles as wide as the ring's foot and ran each ring 0.3 studs into the next to hide the seam.
  On a sphere a facet narrows towards the top, so every rectangle stuck out past its neighbours as a
  triangle at its top corners, and the overrun put two panels in the same place at every ring joint:
  the owner saw "textures overlapping on the roof". CoplanarLint did not catch it: the panels crossed at
  an angle (not coplanar) and the lint skips wedges. **Rule.** Build a faceted dome or cone from exact
  facets: compute the ring points on the surface, make each facet the trapezoid between them (a
  rectangle as wide as the narrow edge plus two right-angled wedges out to the wide edge's corners) and
  extrude it inwards only, so convex joints meet edge to edge outside and cross only inside the shell.
  Never hide a seam by overlapping two visible panels.
- **Mistake (decor generated on top of fixed furniture).** The exit gates' lamp posts stood 4 studs in
  front of the end wall, and the wall's random foot ledges reach 4.65 out of its face, so 7 of 87
  lanterns stood inside a ledge or its snow. **Rule.** Furniture placed next to a generated band (ledges,
  drifts, rocks) stands outside the band's maximum reach, and `tests/World.spec` checks every lantern
  against every other visible part (oriented boxes): a new placement rule cannot sink one again.

## 2026-12-08: Sanctum round 2 (spec rev 143)

- **Mistake (a hill that read as the pyramid it replaced).** The first source hill put matching rock tiers
  either side of a straight central flight: every mass had a near-flat top, the two sides fell in the same
  steps, and the visual review read it as a ziggurat, the very thing the owner had rejected. **Rule.** A
  natural mound needs asymmetry you can see from the overview: different masses on each side, hard tilts so
  tops slope, a silhouette that rises above the walkable top somewhere (a crag, split halves), and a flight
  that climbs at a slant. Check the overview and a side view before the detail.
- **Mistake (floating parts that read as a bug).** Dark rock chunks hanging over the cleft read as tumbling
  debris. **Rule.** Anything that floats on purpose must be unmistakably magical: bright, translucent or
  glowing, clustered round the thing that lifts it (the light column), above the eye line of the focal
  object. Mark the model (`Floating`) so ConnectLint skips it and nothing else.
- **Mistake (scale of a hero object judged by its numbers).** A 42-stud "huge" heart tree stood no taller
  than the gate beside it. **Rule.** Size a hero against its neighbours in the same view (gate, crystals),
  not in isolation: it must clearly be the largest thing of its kind in the frame.
- **Mistake (snow caps on rounded crowns).** The freeze pass lays a cap 2 % wider than the highest block; on
  a lump crown the top lump is small, so the cap read as a lid. **Rule.** Snow on a rounded shape lies inset
  and thin; only flat-topped architecture gets an overhanging cap.
- **Note (counting dominance).** Making the pockets dense flipped the rev 137 test "hallowed props outnumber
  wild ones" although the bloom still covers most of the zone; dominance is now measured by area.
- **Note (tools).** luau-lsp reports a module-level `type` declared twice in one file as type errors at
  every use, not as a redefinition: grep the file for `^type <Name>` before adding one. StyLua needed two
  passes on a nested `table.insert` table. A long `World.ensure` in Studio `execute_luau` dropped the MCP
  connection although it finished: run long builds in `task.spawn` and poll an attribute. The sanctum's
  material fold turns Rock into Sandstone, so a test checks the folded material, not the builder's.
- **Mistake (gold that is not gold).** Light gold, a little see-through and reflective, read khaki or cream
  under the zone's blue haze: the transparency showed the snow behind it and the reflectance took the
  sky's blue. **Rule.** A colour that carries a zone's identity is saturated, opaque and matte; judge it
  in the zone's own haze at mid distance, not on a swatch.
- **Mistake (glowing lines on the ground).** Straight Neon vein segments and a white crack on the plateau
  read as road markings. **Rule.** Ground decoration that must read as organic is never Neon and never
  straight: thin, wandering, painted. Glow belongs to a few points (cores, buds), not to long strips.
- **Mistake (a hero with a mirrored crown).** Equal rim lumps on evenly turned boughs read as a cross from
  every side. **Rule.** The organic-placement rule applies inside one hero prop too: uneven sizes, reaches,
  heights and headings.
- **Note (three iterations).** The third review left medium items (khaki trunks, a cube-like hill up close,
  sparse snow away from the landmark); they are recorded as open, not fixed blind after the last review.
## 2026-12-08: flat Neon ingots and rails under the rubble (spec rev 144)

- **Mistake (a solid prop made of Neon).** The Forge's cast ingots, its runner channel and the brazier's
  coals were whole Neon blocks. Neon renders one flat colour with no light and shade, so a bar of it reads
  as a sticker ("make the ingots prettier, some shading"). **Rule.** Neon is for the glowing part only (a
  core, a gap, a seam), set into or under a shaded body: metal props are SmoothPlastic or Metal with a
  little reflectance and a darker bevel, hot metal is a Neon core under darker crust.
- **Mistake (a line ending inside a heap).** The railway's first point sat under the scree, so the rail
  ends read as rubble lying on them. **Rule.** Where a generated line meets a heap or a wall, end it
  short with an end piece (a stop, a post) and test the gap (`tests/World.spec`: rail ends 1+ stud
  outside every rubble box, the stop 0.5+).
## 2026-12-08: a new species touched a dozen hard-coded counts; wings rooted in the body barely beat (spec rev 145)

- **Mistake (the catalogue size spelled out everywhere).** Adding the 121st species (Glimmeye) broke count
  checks in nine specs (Catalog, Album, PetAnim, PetAnimAudit, PetMeta, Conditions, Cnt02, Arc01,
  IceSilhouette) and the economy sim's catalogue reader, plus player text ("Find all 15 species of a zone")
  and comments. **Rule.** When a species is added, search the specs, `tools/sim` and `UiText` for the old
  totals (120, 15 a zone, the tier and talent totals, the conditioned count) before running anything, and
  write new player text without the number ("every species of a zone").
- **Mistake (a trailing comment on a config line a tool parses).** `tools/sim/petmeta_catalog.mjs` reads
  `Talents.BY_SPECIES` with a line pattern ending in `",`; a `-- rev 145` comment after the new entry made
  the sim report the species as having no talent. **Rule.** In config tables read by `tools/sim` (Talents,
  Pets, Abilities, Huddles), put comments on the line above an entry, never after it.
- **Mistake (wing panels starting inside the body).** Round 2 rooted the eye pet's wings 0.15 studs inside
  the body; the animator's fit test stops a wing where it would cross the body deeper than at rest, so the
  flyer beat reached only about 16 degrees and the judge saw "barely flapping". Hinged on the body's back
  face with every panel starting at the hinge (only the root edge in the body), the same wings beat about
  38 degrees. **Rule.** Measure a new wing's beat (pose export, `tools/pet-audit/anim_audit.luau`) against
  a species of the same family before the visual round; set wing panels from the body's surface out.

## 2026-12-08: Amber Quarry rock hill and the bigger adit (spec rev 146)

- **Mistake (a stepped quarry read as a temple again).** The first bench layout put level tiers either
  side of a central zigzag stair: review 1 read a ziggurat, the very lesson of rev 143. **Rule.** Before
  detail, check the overview for parallel tiers and a central axis; break them with natural rock that
  reaches over the bench ends, tiers of different heights and headings, and stairs that climb at a slant.
- **Mistake (a focal object judged without a scale reference).** The summit adit passed three review
  rounds at 1.2 avatars high; the owner's first look said "let's make this bigger". **Rule.** Every review
  set of a landmark includes a view with an avatar or an R15 scale dummy next to the focal object; a
  walk-in mouth is at least two avatars high and the rock round it rises at least 1.5 times the mouth.
- **Mistake (dressing moved onto a secret's spot).** Moving the summit snow and a rock clump west put
  them in the cairn's search window: "no room for cairn", Missing_amber 1. Secrets search with
  world-axis boxes, so parts in a turned frame block more than their footprint. **Rule.** After moving
  landmark dressing, read `SecretAnchors` `Missing_<zone>` (and run Secrets/World specs) before the review.
- **Mistake (a pathfinder success that was not a climb).** `character_navigation` to a landing reported
  success with the character on the ground under it, and found no route to some treads. **Rule.** After
  each leg, check the root's height and the part under it; climb tread by tread or with `Humanoid:MoveTo`
  legs, with jumping disabled and a per-frame rise log.
- **Mistake (an empty capture).** Captures of a minimized Studio come back as a dark-grey viewport.
  **Rule.** Restore the window without focus (`build/studio-window.ps1 behind`) and minimize it again at
  the end.
- **Mistake (big leaning blocks sank the model).** SpatialAudit's sink tolerance is 1.5 studs on a
  model's lowest point, so a large block tilted at the ground pushes a corner too deep. **Rule.** Near-level
  bases buried about a stud; tilted masses settle on them or on level tops (`settle`), and rocks on the
  ground lean little.
- **Note (amber and strata).** Short strata pieces read as bricks and randomly turned Neon cubes as
  stickers. Continuous layers and matte half-sunk chunks round one Neon core are better; the last review
  still read the recessed bands as courses and a few nodules as cards (open).
- **Note (patch order).** Build the rbxm before importing it; a parallel build and import can load the old
  file.

## 2026-12-08: overheat never counted on cleared ice; the worn beam look read as default (spec rev 149)

- **Mistake (closed lines counted as the corridor).** Rev 106 defined the corridor as any drawn line,
  "open or closed", and `TraceLogic.meltAt` called `OverheatLogic.inside` whenever `nearest()` found a
  line, closed ones included. A beam held on a section the player had already cleared never heated, and
  the miss disc and the hum stayed quiet. No spec or sim held still on cleared ice: the bots always aim
  at an open spot. **Rule.** For a "free" zone in a cost rule, give a spec and a sim case for each kind
  of spot the player can rest on: open, closed, dim, someone else's, bare. Gate the expected cost of
  each one.
- **Mistake (a warning colour laid over a cosmetic).** The R42 tint lerped every beam's colours to
  #FF4A1C: the edge all the way while a sweep cost, half way on a slip, held 0.3 s. On a worn look, slips,
  misses and the overheat itself all showed the default-looking orange beam, so the owner read it as "the
  colour applies late, not always, and turns default on overheat". The attribute and cache were right;
  the tint, layered on top, hid the look. **Rule.** A bought or earned cosmetic is never overridden by
  a feedback effect. Warn with a separate element (disc, light, sound, bar), and test the cosmetic under
  every feedback state (`BeamLogic.colors`).

## 2026-12-08: the Pets panel grew into a heap (spec rev 152)

- **Mistake (no element budget per view).** Revisions 37, 50, 60, 96 and 126 each added honest elements to the
  Pets panel (three filter buttons and a count line, a rename plate, place badges and a longer count line, a Trades
  button, the Following strip and a follow toggle on every card) and each passed its own screenshot. Nobody judged
  the whole panel, so it ended "in a heap" (owner). Fix: rev 152 groups by purpose (strip + list actions, one
  toolbar, cards, detail) and moves secondary state behind a tap (the Filter popover) or into the mode that needs it
  (lock and Spark on cards in release mode only). Rule: a UI change that adds an element to an existing panel lists
  what the panel shows at once before and after, and the screenshot review judges the whole panel, not the new part.
- **Note (layout tests pinned structure, not intent).** The old specs asserted the count line's place on every
  frame, so moving one element broke many tests at once. Pin outcomes (no overlap, 12 px gaps, the pane shows,
  48 px targets) rather than which element sits where.

## 2026-12-08: the Scar's pool still reads as a floor after three rounds (spec rev 153)

- **Mistake (colour tweaks for a technique problem).** The owner asked for a liquid. Rounds 1-3 changed the melt's and
  skin's colours, transparency and glints; each review still saw "a flat yellow floor". In Studio the Neon melt renders
  mustard under the zone's grade and a 0.78 skin shows no gloss in daylight, so no colour could fix it. **Rule.** When
  the owner asks for a material look ("make it look like a liquid"), trial the technique in a scratch scene from the
  review cameras before building geometry, and change technique, not colour, after one failed round.
- **Mistake (bending the design to pass an audit).** SpatialAudit flagged the half-sunk core as sunk 3.5; the fix
  raised the core, and the review then saw it resting on the pool. **Rule.** When a check fails on geometry the spec
  asks for, waive it on the part with the reason (`AuditIgnore`, `LogicOk`) instead of changing the design.
- **Mistake (hex matched, screen not).** The wall creep used the Scar's ground colours exactly; under the Polar grade
  they read khaki and light grey. **Rule.** "The same colour as X" means the same on screen in the target zone; test a
  hue range against the source colour, not the hex.
- **Bug (ancestor walk skipped levels).** `Hazards.zoneOf` stepped with `a.Parent:FindFirstAncestorWhichIsA("Model")`,
  which skips the parent, so `HazardDeath` logged zone `?`. Only the Studio playtest showed it. **Rule.** Read the
  logged fields of a new analytics event in a playtest, not only that it fires.

## 2026-12-09: power icons failed an independent review after a self-check (spec rev 157)

- **Mistake (self-check after the review limit).** Round 2's fixes shipped on the agent's own reading of one
  render; a fresh reviewer then read Low as a cloud and Overdrive as a red leaf. **Rule.** A fix after the last
  review round is unverified: say so in the handoff, and give the next round greyscale silhouettes at 1x and 2x,
  where shape alone has to carry each icon.
- **Mistake (outline ate the tips).** Teardrop tongues with an outline grown by a rounded corner lose about half
  of a 90-degree tip at 56 px, so pointed flames read as round lobes. **Rule.** Pointed UI-primitive tips need a
  mitre point (`PowerIcons` `tipPoint`); judge sharpness in the silhouette, not in the colour render.
- **Note (primitive limits).** Rotated rounded boxes can't make a corner sharper than 90 degrees, and a tongue
  leaning more than about 25 degrees turns into a box or flag. Taller tongues come from a capsule under the tip
  (`flick`), not from a bigger lean.
## 2026-12-09: a running press was refused in silence and the thaw "threw me out" (spec rev 160)

- **Bug (a lag allowance fixed for the reach, not for the face).** Rev 125 gave the reach check a walk-speed
  slack because the server sees a running character about 0.25 s behind its client. The TraceBegin face check
  in the same handler kept a fixed 0.45 score slack, which on a thin block is under a stud. A press while
  running past a corner sent the face the client stood before and the server refused it at its older
  position. **Rule.** When a check gets a latency allowance, give it to every position check in the same
  handler; measure the lag in Studio (client and server os.clock() share one clock in a solo test).
- **Bug (a quiet reason that nobody hears).** Guard's QUIET reasons skip the client's `reject`, which is right
  for toasts but wrong for a request the client waits on: the unconfirmed focus melted locally for 5 s
  (every line of an easy block) and then dropped. **Rule.** A request whose client waits for an answer must
  get every refusal, quiet or not; quiet only means no toast and no sound.
- **Bug (the focus put the player where the next face wins).** The thaw spot stands 2.8 studs past the
  face's side edge, where the neighbouring face scores higher, so any fresh press from there (after an
  overheat or an idle release) turned the thaw to another face. **Rule.** Check that the positions a
  system moves the player to pass that system's own pickers and server checks.

## 2026-12-09: rev 160's lag allowance reached the begin, not the updates (spec rev 160b)

- **Bug (an allowance given to one request of a flow).** Rev 160 gave TraceBegin's face check the walk
  speed's lag and noted that the update path "still needs the player within FACE_BEHIND". The updates that
  follow a running press are checked at the same lagging position, so 40-60 % of those presses had their
  first updates refused `face` (Studio batch F-a). Rev 160's rule said "every position check in the same
  handler"; the miss was in the next handler. **Rule.** When a position check gets a latency allowance,
  list every server check of that position across the whole flow (begin, update, end) and give each the
  allowance or a reason why not; bound it where it could open a cheat (here: only while the server sees the
  character move, gone after it stood before the face).
- **Bug (a refusal outside the handler).** A report dropped by Guard's rate limit, a handler error or bad
  arguments never reached the code that sends the server's melt back, so its melt stayed on the client
  whenever the share differed by less than the 1 % re-sync gap. **Rule.** Every refusal of a request the
  client has already applied locally must end in the authoritative state reaching the client, including
  the refusals raised before the handler runs; mirror it in the offline pipeline (`trace_pipe`) and gate it.

## 2026-12-09: rev 161's side cracks passed the data check and were invisible on screen (spec rev 161c)

- **Bug (an effect judged by counts, not pixels).** BeamQA `paint` reported every side crack "shown" (its
  part's transparency below 1), so the Studio batch passed it, while the shots showed nothing: the cracks
  were dark hairlines that faded to 0.78 see-through the moment their sample closed, which at play pace is a
  fraction of a second under the ember. **Rule.** A visual effect is verified by a still at the play camera
  after the action, on the lightest and the darkest surface it appears on, not by a "shown" flag; an effect
  that fades with the state it decorates needs a shot of that faded state.

## 2026-12-09: rev 125's "no walk" left the character between the camera and the face (spec rev 161g)

- **Bug (a shortcut that removed what an invariant stood on).** Rev 125 skipped the walk to the thaw spot for a
  player already within reach of the face, so the thaw starts at once. The walk was what kept the character
  beside the face, and the focus camera's framing (character beside, never over the face) holds only there. The
  no-walk zone covered the whole front of the face, its own spec asserted "no walk ... in front of the face",
  and the body fade (0.7) hid the symptom from the data checks. For three days the character stood between the
  camera and the seams until the owner asked where the step aside had gone. **Rule.** When a change skips a step
  that an invariant depends on, run the invariant's spec on the new inputs (here: frame the "here" positions,
  not only the thaw spot), and do not count a mitigation (a fade) as the invariant holding.
## 2026-12-09: the Honey Queen's wings ran through its body and every wing check passed (pet art fix)

- **Bug (a wing rooted inside the body).** The bee's wings were rooted 0.12 studs under the abdomen's top at
  x 0.3 and hung back and down, so their inner panels ran up to 0.49 studs deep through the abdomen and its
  stripes; the flap swept that cut line across the back. The night moth (0.30 deep) and the starlight moth
  (0.07) had the same fault. **Rule.** A wing's root sits on the body's surface (a hair deep), at the
  shoulder, with the wing hanging out and away from it, and the hinge the flap turns it about is that seat.
- **Bug (checks keyed on the wrong thing).** PetBuilder.spec picked winged insects by the recipe option
  `p.wings`, so the bee (`p.bee`) skipped every wing check; the animation audit measures how much deeper a
  part goes than at rest, so a wing buried at rest passed every frame. **Rule.** Pick what a check covers
  from the built model (its rig groups) or every option that builds the thing, and pair every "no worse
  than rest" motion check with an absolute rest check (PetAnimAudit AUD-6).

## 2026-12-09: a second Rojo project gets false type errors from the first one's sourcemap (spec rev 164)

- **Bug (tooling, not code).** The admin place (`admin.project.json`) maps `src/server/Data` to
  `ServerScriptService.GameData`, but the editor hook regenerates `sourcemap.json` from `default.project.json`
  after every Write or Edit, so luau-lsp reported every admin `require` as unknown; `rbx-check` only covers
  `src`, `tests` and `world`, so it would not have caught a real admin error either. **Rule.** A second Rojo
  project gets its own sourcemap (`admin.sourcemap.json`, git-ignored) and its own check script
  (`tools/admin-check.mjs`: StyLua, selene, luau-lsp, compile, Rojo build); judge its files only by that
  script, never by the hook's diagnostics.

## 2026-12-09: the lava fall read as furniture twice, and the icicle root as a seam (Forge round 3, build 42)

- **Bug 1 (look).** Round 1 of the Forge lava fall (see-through orange ribbons) read as an orange glass
  cabinet; round 2 (opaque dark stepped crust tongues, Neon only in thin seams) read as a black stepped
  cabinet with orange lines. Both passed every lint. Big flat dark steps with thin bright lines read as
  furniture, whatever they are called. **Rule.** A material reads by its largest visible surface at player
  distance: make the molten lava the dominant bright area and the crust a broken minority (separate plates
  of uneven size and tilt, glow between them), give the flow a ragged outline that narrows to its source and
  widens into a pool, and let no large flat rectangle face the camera. Judge it from eye level at 25 and 60
  studs (`sec.lavaFall:eye25`, `:far60`), not only close up.
- **Bug 2 (render).** The Forge icicles' amber collar (see-through, 0.04 wider than its see-through icicle)
  showed only as a thin tan outline in Studio: Roblox sorts transparent parts per part, so the icicle drew
  over the collar and only its rim showed. **Rule.** A part that wraps another see-through part is opaque
  (or the inner one is); never rely on the draw order of two see-through parts.
- **Bug 3 (tooling).** Python's text-mode `open(..., "w")` on Windows wrote whole Luau files with CRLF
  endings, and `rbx-check` failed StyLua on four files. **Rule.** Script edits on Windows write with
  `newline="\n"` (or use the Edit tool); re-run StyLua before the check.
## 2026-12-09: an area check cannot see a mirrored piece; a texture's look depends on the part's size (Studio review 2)

- **Bug (P09).** `Props.octagonRing` placed each mitre triangle mirrored. It overlapped its neighbour at the
  inner corner and left a notch at the outer one, and the spec passed because it summed areas, which a
  mirror keeps. **Rule.** Test a tiling by sampling points: exactly one piece over every point inside the
  band and none outside it (`RoundShapes.spec`); run the new test against the old code and see it fail.
- **Bug (TP_Wood).** One MaterialVariant on every Wood part: its tile (4 staggered boards per 3 studs) reads
  as planks on a wide deck and as red brick on a post, a sign or a sleeper. **Rule.** Before a role binds a
  texture to a base material, look at the map itself and at its smallest and largest faces in the game;
  limit the variant by part shape (`MaterialPalette.variantFor`) when one tile size cannot serve both ends.
- **Bug (crater ejecta, 2026-12-09).** A first ejecta layout read as a round blob with thin outer streaks,
  and the owner had already rejected thin "worms" and veins; a later scripted edit on Windows rewrote an LF
  Luau file with CRLF line endings (Python text mode, and a new file from the Write tool). **Rule.** Build
  rays and streaks from cells that each lie in a full 2 x 2 square (test it on the built parts), check the
  top view against the reference before tuning details, and edit repo files in bytes mode (or convert to LF
  before `git add`).

- **Bug (hub path seams, 2026-12-09).** The hub's walks were slabs a layer step (0.04) apart, each running on
  under the next so no gap showed; every covering slab's outline then showed as a seam with the texture
  shifted, and an earlier fix (kerb ring and joint bands laid over the court's butt joints) added more
  outlines. **Rule.** One walk surface is one top: join pieces edge to edge at the same height on a shared
  grid (sides whole texture tiles), never overlap or stack paving to hide a joint; a deliberate level change
  is a clear step (0.3+). `world/SurfaceLint.luau` fails the build on a hub overlap under 0.3 studs.

- **Bug (pet eye style, 2026-12-10).** The owner saw the eyes as not one style. Measured: eye height ran
  0.23 to 0.51 of the face, and the z-fight guard in `Kit.add` had quietly grown 9 eyes wider or taller, 14
  highlights out past the eye's edge and the snail's eye out of its cube. A first fix that also moved each
  frame off the head's top step changed 26 more pets, and the guard then grew marks and smile ends built
  after the eyes into them. **Rule.** A part whose outline is its look (an eye) keeps its drawn size: move it
  clear of flush faces (`Kit.snug`), never let the guard resize it; size eyes from one band of the face
  (`Features.eyeHeight`); after any face change, diff every later part's size (`eyes.py`, part diffs), not
  only the parts you touched.
## 2026-12-10: a part-saving pitched box made walkable ramps onto six fins (Heartwood beauty, build 69)

- **What happened.** To save parts, each fin shoulder (an upright body plus a slope wedge) became one box
  pitched along the fin. `Heartwood.climb` then reached six fins on foot. The pitched box's faces were no longer
  sheer, and with `MaxSlopeAngle` at 89 every slope on one part is walkable. Separately, Python's text mode on
  Windows rewrote four LF files as CRLF (`.gitattributes` is `eol=lf`), and StyLua flagged every line.
- **Rule.**
  - Anything a player could reach from the snow keeps sheer, upright sides. Run the climb check after any change
    to the fin geometry, not only at the end.
  - Edit files from Python with `newline=''`, or convert them back to LF before running the checks.

## 2026-12-10: the offline climb model said 0 while real jumps landed on the fins (Studio B69)

- **What happened.** `Heartwood.climb` floods standing spots with a plain jump height. In Studio, 8 of 63 running jumps at the fin tips ended on a fin. The narrow tips are made of overlapping pieces, and the collision solver pops a character up past a jump.
- **Fix.** A pop margin near every tip in the model, invisible solid guards over the tips, and a spec that switches the guards off and expects the model to find the way up (a mutation check, so the model cannot quietly be too kind).
- **Rule.** A movement model must reproduce a known real failure before its "0 reached" means anything. Keep a mutation test next to every "unreachable" spec.

## 2026-12-10: a lint pass that moves faces split a prop (Studio B69 floating Frost)

- **What happened.** `CoplanarLint.resolveDecor` pulled a frost cap's underside up and its stone's top down, 0.07 apart. Each move was small and legal on its own, but together they split the prop.
- **Rule.** A fixer that moves geometry checks the invariants of the other lints (ConnectLint's pieces) before it moves anything. Reproduce Studio-only layout failures offline with `LUNE_RANDOM_SALT` streams.

## 2026-12-15: Studio suite on dev (five-star forms, rev 211, timeouts, QA silence)

- **Content changes left their pins behind.** The 2026-12-14 five-star forms and rev 211's guardians broke nine expectations (part budgets, owl width, AuroraFin, Heartwood 152/107, tool talents 17) that nobody ran in Studio. Rule: a change that adds parts, species or talents runs the specs that name them (grep the species id) in the same commit.
- **A spec can time out from its total, not one loop.** FocusFrame, PetBuilder and SkyKeepClear each ran 30-40 s without yielding; Studio stops the thread after about 10 s and the run never returns. Long specs use `tests/Breath.luau`.
- **A timeout hides failures behind it.** SkyKeepClear check 1 fails in Studio once the spec can finish: the engine's Random builds a wider crown than Lune's, so offline passed. Geometry envelopes must pass in Studio, not only offline.
- **An attribute on a service does not replicate.** `ReplicatedFirst:SetAttribute("ScratchSilence")` was visible to the server only, so the client guard never ran. Flags the client needs are child Instances.
