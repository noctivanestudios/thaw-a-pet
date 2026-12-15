# ANM-01 Pet animations (GAME_SPEC §7 Pet animation, §13; spec rev 61, rig wording rev 78)

Branch `worktree-agent-a9e4aa3c6dbc3d12b`. Built and verified offline only; the Studio steps below are
still to run (Rojo serves main, so this code reaches Studio after the merge). Decisions in
`design/DECISIONS.md` (revision 78 and "ANM-01 build calls").

## What was built

- `Logic/PetRig` (pure): reads a PetBuilder model (`describe`: parts in pivot space at model scale 1, the
  builder's `RigWingL`/`RigWingR` pivots) and derives the rig groups from the Kit's part names and how
  the parts touch: body, each head, legs (a leg bar under a hip swings; a flat foot lifts), arms and
  tentacles, wings (PetBuilder's `Rig` marks first), paired fins and flippers, tail links chained from
  the body outwards (fin lobes, flukes and feather fans are one link), snake segments; every other part
  joins the group it overlaps most (eyes to the head, the acorn to the arm). Pivots, swing axes, gait
  phases (diagonal pairs, tripods), and a lift table per swinging leg so a foot never digs in. Nothing
  depends on a species id, so rebuilt species keep working (likeness review).
- `Logic/PetAnim` (pure): families in the §7 order (counts: quadruped 69, heavy 15, slime 11, bird 10,
  swimmer 6, snake 6, flyer 3), rates from ground speed over body length, idle below 0.5 studs/s blended
  in, per-family poses (§7 table), the happy reaction, runner modes (hold, slide), Low effects /
  Reduced Motion bob (at most 0.05 studs), and `fit`: once per rig it narrows every wing, fin, arm, leg,
  tail and head motion so nothing goes more than 2 % of the pet's height deeper into the body, head or
  the other wing than at rest, and nothing dips under the floor line. Squash keeps the box volume and
  lifts a widened tilted part back over the floor. `rank`: the drawing budget.
- `Controllers/PetAnimController`: finds pets by attributes in `Workspace.Followers`, `Exhibits`,
  `Runners` and the PlayerGui previews (reveal card, Pets detail, Bestiary; not grid cards); one rig per
  species built within 2 ms a frame; tiers every 0.25 s (24 nearest on screen within 60 studs every
  frame, others on screen within 120 at 10 Hz, none beyond or off screen); one `Workspace:BulkMoveTo`
  per frame; keeps `Body.PivotOffset` so other controllers' `PivotTo` / `GetPivot` / `ScaleTo` work
  unchanged; happy reaction on a newly owned follower, a new exhibit pet and the reveal card;
  `react(model)`, `budget()`; Studio QA BindableFunction `PetAnimQA` ("budget", "react", "pets");
  MicroProfiler label `PetAnim`; sets attribute `PetAnim` on every model it animates.
- `tests/PetAnim.spec.luau` (pure, Lune) and `tools/sim/pet_anim_probe.luau` (cost proxy).

## Hooks needed in other agents' files (coordinator adds after the merge)

- **FollowerController line 1390 on main d675bcb (the `local at = ...` hop line in the follow step)** (Followers/QA): drop the walking hop on animated pets, which now
  step, hop or float themselves:
  `local at = Vector3.new(pos.X, y + math.abs(math.sin(pet.hop)) * (if model:GetAttribute("PetAnim") then 0 else HOP_HEIGHT), pos.Z)`
  Without it the follower hop (0.3 studs) adds to the family motion; the spec keeps it within R28 either way.
- **Runners (rev 73, merged)**: `PetAnim.STATE_MODE` maps CatchLogic.state: freezing and dig hold, vault and
  slide take the stretched slide pose, every other state runs. No hook needed.

## Verification (offline, after `git merge main`)

- `lune run tools/sim/run_specs.luau PetAnim.spec`: passed 10, failed 0 (1 min 54 s). Families: quadruped
  69, bird 10, flyer 3, slime 11, snake 6, heavy 15, swimmer 6. All 120 species x 10 s at 0, 3, 12 and
  25 studs/s plus the happy reaction and a slide: worst drift of a group off its parent 0.6 % of the
  pet's height (limit 4 %), worst sink 0.002 studs (limit 0.1), highest lowest point 1.12 studs (limit
  1.6 minus the follower's 0.3 hop). One species per plan at scale 1 and 2.6: deepest crossing into the
  body or head 3.8 % of the height (amber_beetle, head over a leg; limit 5 %). Rest pose equals the
  built model within 0.001 studs at scale 1 and 2.6; wings and fins mirrored within 0.001, legs half a
  cycle apart; slime volume within 15 % (stretch >= 1.2, landing <= 0.82); Low / Reduced Motion: one
  rigid bob <= 0.05 studs; at most 40 parts and 24 groups per pet; rank keeps 24 full, the rest 10 Hz or
  held.
- `lune run tools/sim/pet_anim_probe.luau` (210 pets: 12 players x 5 followers, 10 runners, 140 exhibit
  pets; 20 s camera walk at 60 FPS; Lune CPU, a relative proxy, Lune's CFrame maths is far slower than
  the engine's): full tier median 8, P95 14, max 16 (cap 24); 10 Hz tier median 27, max 49; parts
  written per frame median 281, P95 478, max 597; pose maths median 0.42 ms, P95 0.95 ms, max 1.75 ms;
  rig build + fit on first sight median 53 ms, max 152 ms in Lune (spread over frames in 2 ms slices
  by the controller).
- `node tools/rbx-check.mjs`: PASS (StyLua, selene, luau-lsp strict, Rojo build).
- `node tools/game-plan.mjs validate` ok (85 features), `guard` ok.

## Review (roblox-reviewer, read-only, PetAnimController + PetAnim compose) and resolution

1. Lost test only checked `Parent` (an unparented folder or gui kept animating; BulkMoveTo might throw):
   fixed: lost = not a descendant of its root (Workspace / PlayerGui) on AncestryChanged; a removed part
   restores the model and captures it again; BulkMoveTo in pcall with a one-by-one fallback.
2. Any preview without `LookView` was taken for the reveal card (Bestiary list icons, Shop card) and
   previews animated while hidden: fixed: only `detail`/`bestiary`/`reveal` views and the reveal card
   (a pet in a WorldModel with no LookView); a preview animates only while its ViewportFrame and every
   GuiObject above it are visible and its gui is enabled.
3. 10 Hz pets resumed in lockstep after a camera turn: fixed: each keeps its own stagger.
4. On-screen test used the pivot (feet): fixed: the pet's middle with half its size as a margin.
5. Exhibit keys were recorded only after the warm-up: fixed (recorded always, react only when warm).
6. A rig error left a dead record; `PetRig.build` did not pause: fixed (dropped on error, re-checked
   after the rig; `build` pauses between rows).
7. Slime group offsets were computed and unused: confirmed intended (the slime squashes as one body);
   `pose` now stops before the groups when squashing.
8. `FocusClear` (Followers/QA) uses `GetBoundingBox` on drawn pets; the box follows Body's turn, which
   now tilts a few degrees: not fixed (not this agent's file); watch for fade flicker in Studio.

## Studio checklist (after the merge; desktop frame and phone frame, Device Simulator)

Setup: QA grants one species per family, smallest and largest size class: quadruped `firefly_beetle` /
`dawnmane_qilin`, heavy `pebbleback` / `lanternwhale`, slime `puddlehop` / `comet_seal`, bird `reedling`
/ `solar_phoenix`, swimmer `stripefin` / `hammerhead_pup`, snake `wiggle_grub` / `star_koi_dragon`,
flyer `pine_bat` / `ice_wyvern` (plus `manta_glider`, the ray). Command bar:
`game.Players.LocalPlayer.PlayerScripts.PetAnimQA:Invoke("budget")` and `("pets")`.

1. Followers: five followers of one family; walk 5 s, turn on the spot, stand 5 s. Aim a Scriptable
   camera at the pets from the side and three-quarter front (clear sight line). `video_capture` 5 s +
   screenshot per family, desktop and phone. Look for: legs alternate and stay planted, no foot or
   tail in the floor (> 0.1 stud), wings flap without passing through the body or head, slime
   squash/stretch, snake wave, swimmer tail beat, flyer float; nothing detaches; the idle plays when
   standing; after the FollowerController hook no double hop.
2. Runners: start a chase per family; clip the run, a Dig and a Slide where the species has them
   (motion holds while dug in, belly pose while sliding) and a re-freeze (motion fades out as the ice
   grows, the pose is the static one inside the block).
3. Exhibit: one pet per family on a pedestal, 5 s idle clip (no walking, small idle, with the pen bob).
4. Previews: reveal card (happy hop at ~0.35 s, then idle while it turns), Pets detail, Bestiary.
5. Low effects on, then Reduced Motion on (Roblox settings): only a small bob remains, no limbs.
6. Budget (AC5): full server or the QA bot crowd, low-end phone profile; MicroProfiler label
   `PetAnim` median and P95 over 300 frames, `PetAnimQA:Invoke("budget")` (full <= 24, slow, held,
   medianMs, p95Ms), FPS >= 30. Record the numbers for LAUNCH-02.
7. Console: no errors or warnings from PetAnimController; `budget().rigMs / rigs` (first-sight rig cost).

Visual verdict (opus/high, coordinator): per family, the clip files listed in the AC4 evidence.

## Evidence lines (ready to paste)

```
--evidence "ANM-01-AC1=tests/PetAnim.spec (lune run tools/sim/run_specs.luau PetAnim.spec, passed 10/0): 120 species each in one family in the §7 order; all 25 plans in the table; counts quadruped 69, bird 10, flyer 3, slime 11, snake 6, heavy 15, swimmer 6; fails on a plan missing from the table"
--evidence "ANM-01-AC2=tests/PetAnim.spec: all 120 species at scale 1 and 2.6, every part in a rig group (Logic/PetRig, spec rev 78), family groups present, part count = PartCount <= 40, rest pose from the rig equals the built model within 0.001 studs"
--evidence "ANM-01-AC3=tests/PetAnim.spec: rates rise with speed, idle below 0.5 studs/s; slime volume within 15 %; lowest point <= 1.12 studs (R28 1.6 minus follower hop), Flyer runner adds 0 to the server's lift; group drift off its parent <= 0.6 % of height (limit 4 %), crossing into body/head <= 3.8 % (limit 5 %), sink <= 0.002 studs; Low/Reduced Motion one bob <= 0.05 studs"
--evidence "ANM-01-AC4=<Studio: clip and screenshot files per family, desktop and phone; opus/high verdict per family>"
--evidence "ANM-01-AC5=<Studio: PetAnimQA budget() full/slow/held, MicroProfiler PetAnim median/P95 ms, FPS on the low-end phone profile; offline proxy tools/sim/pet_anim_probe.luau: full median 8 max 16, pose maths median 0.42 ms P95 0.95 ms Lune CPU>"
```
