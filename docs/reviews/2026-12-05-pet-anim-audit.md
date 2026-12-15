# Pet animation audit: every species, every state (2026-12-05)

Branch `worktree-agent-a1f56ce3bd0a5636b` (off `main` c2e5620). Owner: "check the animation of every
pet; some have problems (the black kitsune's tail)", then "the squirrel's arms: the upper ends go
through the body". Offline only (Lune, the real PetBuilder, PetRig and PetAnim code; Blender contact
sheets); no Studio session, so the Studio checklist below is still to run. Decisions:
`design/DECISIONS.md` "pet animation audit".

Commits: edffa83 (sitter shoulders, finding 2), 1def709 (rig, pose and fit: findings 1-9),
c6a65c1 (audit spec and tools), 7ec59e6 (root end 0.005 inside the body: float-noise fix).

## Method

- `tools/pet-audit/anim_audit.luau`: all 120 species x 17 states (idle, walk, run, sprint, start/stop
  after 5 minutes on screen, celebrate, celebrate while walking, reveal, view, show, chase, thaw-free,
  slide, hold, Low effects, huge run, huge celebrate) at 60, 30 and 10 Hz (the 10 Hz far tier), each
  state started at the age a pet really has (followers 300 s, runners 20 s). Metrics and limits:
  `tests/PetAnimAudit.luau` (NaN, fly-off, sink, float, detach, tear, cross into body or head,
  tangle between moving groups, root end poking out of the body, held item dropped, pops, strobing at
  the update rate; rig: group kinds, mirrored pairs, root ends at rest).
- Old code for the before run: the four changed modules from c2e5620 loaded in place of the new ones
  (`anim_audit.luau ... module=file`), same audit code and limits.
- Contact sheets: `tools/pet-audit/anim_render.py` + `anim_sheet.py`, 5 frames across one cycle of
  idle, walk, run and celebrate; views side, front, top and the card's three-quarter view.
- Media: `C:/Noctivane/Sandbox/thaw-a-pet/pet-anim-audit-2026-12-05/` (`REPORT.md` holds the full
  species x state tables before and after). In `sheets/`: before/after boards
  `acorn_squeak-idle-before-after.png` and `acorn_squeak-walk-before-after.png` (front, side, 3/4),
  `nightveil_kitsune-walk-before-after.png` and `-celebrate-` (top, side, 3/4), and per-species
  contact sheets (before block left, after block right) for 24 species.

## Findings and resolution

Cells are species x state x rate (60/30/10 Hz); rig cells are per species.

| # | Defect class | Before | After | Root cause | Fix |
|---|---|---|---|---|---|
| 1 | Kitsune tails chained (asym, pairs, tear, pierce) | nightveil_kitsune: 10 asym, 4 pair, 1 tear, 14 pierce cells (Tail5 swung 0.197 vs Tail4 0.114; Tail2 out of the body by 0.164 of the height) | 0 | PetRig's tail walk hung each link from the last link it touched; the five tails touch at their base, so each hung from its neighbour and the outer ones swung on top of four others | A link set into the body that starts within half the last link's reach of that link's root is a tail of its own on the body; side-by-side tails sway together, each `TAIL_FAN` (0.35 rad of the wag) behind its left neighbour; mirrored tails share the narrower range |
| 2 | Squirrel and sitter arms through the body (pierce, pairs) | 8 sitter species with arms (acorn_squeak, elderbark_bear, masked_raccoon, forge_golem_pup, eclipse_owlbear, golden_monkey, moon_rabbit, polar_cub): 17 pierce cells each, worst 0.064 of the height; acorn_squeak and moon_rabbit arms not mirrored | 0 | Static model: `Plans.sitter` put the shoulder at 0.42 of the body's width, so the arm bar's root-end corner sat 0.044 of the height outside the body's side (visible from every view); the swing added to it. The acorn in one paw also set that arm's pivot and axis | `Kit.seat` moves the shoulder toward the centre line until the bar's root-end corners are inside the body (0.04 margin); arm pivot and axis come from the arm's own parts; two arms holding one thing swing together, so the acorn stays held (drop 0) |
| 3 | Wing feathers and heavy leg tops out of the body in motion (pierce) | seraph_owl Feather7 0.196, solar_phoenix, starlight_moth, obsidian_drake, spore_dragon | 0 | `PetAnim.fit` checked only how deep a moving part goes into the body, not whether its root end leaves it; heavy bodies rolled over their legs without a check | The fit rejects a range where a limb bar's root-end corner leaves the body more than at rest (+0.01); heavy sway is fitted to the legs (`rig.sway`) |
| 4 | Pops from clocks (a jump 3x the frames round it) | 286/339/191 cells, 110 species (gilled_hellbender tail 1.87 of the height when celebrate started while walking) | 0/0/107 cells, 47 species (10 Hz only) | Wag, bob and flap angles were rate x age with a blended rate: when the blend moved (start/stop, celebrate), the angle jumped by the rate change x minutes on screen. Also hard switches: slide on/off, a flyer's beat at move 0.5, the penguin waddle side | Integrated clocks (`st.wag`, `st.bob`, `st.flap`) advanced by rate x dt; slide is a 0.2 s ramp with smoothstep; the flyer beat blends 0.55..1; the waddle side follows the lap count |
| 5 | Strobing at the 10 Hz far tier (alias) | 975 cells, 102 species | 0 | Motions faster than about 0.4 cycles per update (wag, flutter, the run cycle) read as noise or backwards | The gait cycle is capped at 0.35 cycles per update; faster motions (wag, flutter, head nod) fade out between 0.25 and 0.4 cycles per update (`PetAnim.keep`) |
| 6 | Floating (float) | 66/66/65 cells, 18 species (reef_turtle, beluga, tusk_narwhal, manta_glider, the slide for gecko, crane, moth) | 0 | The roll lift used the body's full width (a rolled swimmer rose off the floor); the slide raised the body by a fixed amount | The lift comes from the lower outline of the upper body; the slide lowers the body by the lowest foot's rise at that frame |
| 7 | Tangles between moving groups | 27 cells, 4 species (grotto_hydra Leg4/Tail3 0.148, spark_gecko, pinch_crab, lava_crab) | 0 | The fit tested each group alone against the body | Tails are fitted against the swinging legs at their extremes; a leg against its same-side neighbours that swing in the opposite phase |
| 8 | Parts in the wrong group (kinds) | 4 species: tidestar and star_mammoth (eyes, ears on the body under a nodding head), arctic_kit (muzzle), polar_cub (scarf on a leg) | 0 | The deepest overlap picked the group | A face part touching a head rides the head; a worn part (scarf, collar, saddle, core) on a limb rides the body |
| 9 | Off-centre pivot (pairs) | dream_tapir, forge_golem_pup | 0 | Side tests used x = 0, but a prop off to one side moves the model's pivot | Sides and wing/fin pivots measured from the body's centre line (`rig.mid`) |

Penguin plan (snow_penguin, puffin_scout): the waddle leaned to one side only
(`sin(phase / 2)` of a phase that wraps every hop is never negative); it now changes side every hop
(the lap count; AUD-5).

## Open (not fixed here)

- Static root ends of tails and feathers just outside the body at rest (modelling, not animation; the
  motion adds at most 0.01): gilled_hellbender Tail 0.099 of the height, scaleroll Tail 0.057,
  cinder_griffin Feather 0.046, acorn_squeak Tail 0.030, masked_raccoon Tail 0.020. Listed in
  `KNOWN_PIERCE` (PetAnimAudit.spec) so they cannot grow. Next: look at them in the Studio pass; a fix
  would be in the PetParts plans (lizard tail, ball, griffin wing), like the sitter arm.
- 10 Hz tier pops: 107 cells, 47 species, 67 of them slimes (the hop's landing sampled about three
  times a cycle). Only pets 60-120 studs away or past the 24 nearest update at 10 Hz.
- Contact-sheet review (23 sheets, opus visual reviewer, after blocks): no high-severity defect and no
  regression. Low notes, the same before the fix, left for polish: pinch_crab's claws stack in the
  walk and run side view; fernfox's tail folds onto the rump at one celebrate frame; wiggle_grub's
  celebrate barely differs from its idle. The kitsune fan was judged a little stiff at a 0.12 rad
  offset; the final offset is 0.35 rad (kitsune re-audited clean).
- The offline builds are not bit-equal to Studio: plain Lune and the `--dom` shim differ by about
  1e-5 studs, and pale_cavefish's LongFin3 even comes out at a different thickness and group (tail in
  plain Lune, body under `--dom`). The root-end check now needs an end 0.005 inside the body, so such
  noise cannot flip it (gilled_hellbender's SkinFold, a flap lying on the flank, failed AUD-1 under
  `--dom` only); fit ranges are unchanged by that. The pale_cavefish difference is in PetBuilder, not
  this branch: check its long fins in the Studio pass.

## Cost

- Per update: unchanged groups and parts written (ANM-01 cost test passes); the new clocks are three
  numbers per pet.
- `PetAnim.fit`, once per species on the client, spread over frames by PetAnimController's rig budget:
  Lune, all 120 species, mean 80 ms vs 66 ms before (+21 %), worst species 243 ms vs 193 ms; the
  longest step between pauses (what one frame can pay) 33.5 ms vs 37.9 ms before.

## Gates

Merge gate (`merge-gate.sh` copied to the media folder with `cd` to this worktree; log `raw/gate.log`):
- `node tools/rbx-check.mjs --fix`: PASS (StyLua, selene, luau-lsp 0 errors 0 warnings, Rojo build).
- `game-plan validate`: ok, 86 features. `trace_sim --check`: PASS every gate. `catch_sim --runs 30
  --check`: PASSED. `economy_sim --check`: PASSED. `economy_model`: 24 pass, 0 fail.
- All specs `--dom`: 630 passed, 38 failed, 93 skipped. Against the 625f26a baseline (37 names): the
  baseline's `CNT-02-AC1 build ... sparkle; the UI star badge` is now named `... sparkle and star
  badge` (same test; it fails the same way with main's four modules restored, so not this branch);
  the one new failure was `PetAnimAudit.spec` AUD-1 under `--dom` (the float-noise root end above),
  fixed afterwards.
- After that fix: `rbx-check` PASS; `PetAnimAudit.spec` + `PetAnim.spec` without the DOM shim 20
  passed, 0 failed; `PetAnimAudit.spec --dom` 5 passed, 0 failed; fit ranges of all 120 species equal
  before and after the fix in both modes (so the other DOM specs see the same motion).
- Full audit, before and after (`REPORT.md`): table at the top of this file.

## Studio checklist (next session; one agent drives Studio)

Record video (desktop 1920x1080 and phone 667x375 in the Device Simulator) for each species below:
follow idle 3 s, follow walk and run 4 s, celebrate (catch or level-up), and the runner slide if it
runs. Judge from the front, side and three-quarter view.

- nightveil_kitsune: five tails fan from one base and sway together with a small offset; none
  crosses another or the body.
- acorn_squeak: shoulders inside the body from every view; the acorn stays between both paws while
  walking; arms swing together. Also elderbark_bear, golden_monkey, moon_rabbit, polar_cub.
- seraph_owl, solar_phoenix: no feather root out of the back while flapping.
- grotto_hydra, pinch_crab: legs and tails do not cross while walking.
- reef_turtle, beluga: the body stays on the ground while swaying.
- snow_penguin: waddle leans both ways.
- Any follower after 5 minutes on screen: starting and stopping, celebrate while walking: no jump.
- A slime 80 studs away (10 Hz tier): judge whether the hop looks choppy.

## Tests

- `tests/PetAnimAudit.spec.luau` (Lune and Studio): AUD-1 rig for all 120 species; AUD-2 every
  species in 9 states at 30 Hz with every audit metric; AUD-3 the 10 Hz tier and the wag clock late in
  a pet's life; AUD-4 the kitsune fan and the old chained rig failing the mirror checks; AUD-5 the
  penguin waddle and the slide ease.
- The before run (old modules, same audit) fails every class above; the after run passes all but the
  open items.
