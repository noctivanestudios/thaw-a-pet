# ZON-05 — Coral shell blocks (R29, spec rev 92)

Seams agent, build round 2026-12-05, branch `worktree-agent-a6efee427feefee8c`, offline (no Studio).

## Rule as built (rev 92: R29 against rev 69 layers and lines)

- **Roll.** `IceLogic.rollShell(biome, class, rng)`: a zone with the "shell" mechanic (Config/Biomes
  `MECHANICS.coral`) and a Medium-or-larger class: shell with chance 0.25, one draw; otherwise false,
  no draw. `Systems/Ice.spawnBlock` draws it for zone slots (`kind == "biome"`) from its own stream
  (`shellRng`), so placement and Spark draws are unchanged; it lands in `roll.sh`, which the prize keeps.
  `spawnRefrozen` sets `sh = false`: a re-frozen block is plain. QA blocks keep what the roll says.
- **Stages.** `IceLogic.stages(layout, shell)`: n = every line of the layout; the first ceil(n/2) in
  layout order are the shell; the layer holding the cut is split there (shell part first). The staged
  layers are traced as ordinary layers (TraceLogic), so the inner lines are not drawn or melted until the
  shell's last layer bursts, and Twin Beam's spill stays in the stage (it only reaches lines of the
  current layer). `Thaw.staged` and `Thaw.shell` (how many staged layers are the shell's).
- **Work and time.** Line width and seconds per spot come from the plain layout (R14 on the unsplit
  layout), so the work (seconds per spot over the same lines) and the R14 base time are the plain
  block's exactly. The split adds one stage change: the 0.4 s burst, "no extra work" (R29). Measured
  with the specs' honest hand: at most 0.33 s more than the plain block (7.2 % of the shortest).
- **Server.** `Systems/Ice.onUpdate`: a report for a later layer while the shell stands is refused with
  reason `shell` (Guard QUIET: no toast; the client is re-synced as for `layer`).
- **Client.** The chip's mark "Shell" next to the class badge (`IceController.markOf`, R2; `UiText.seams`),
  18 px bold in a pill one 12 px gap from the badge; the chip widens by the tag. When the shell's last
  line closes, 8 thin ice plates fly off the face and fade in 0.4 s (`BeamController.shellBurst`,
  placeholder look) on top of the usual layer burst.
- **Field Note.** `Systems/Seams.flags` sets `shell` on the catch event of a prize with `roll.sh`;
  `Notes.MECHANICS.shell = true` ("Crack a shell block" is live).
- **QA.** `shellBlock(userId, classId?)` spawns a shell block (default Medium) 7 studs in front of the
  player (`Systems/Seams`, Studio + allowlist).

## Evidence (offline)

- `lune run tools/sim/run_specs.luau SeamMechanics.spec`: passed 5, failed 0, skipped 1 (engine).
  - AC1: 1e5 rolls per class in Coral with a seeded Random: Medium/Large/Titan/Core within 25 % +- 0.5 %;
    Small 0; 2000 rolls per other zone and class: 0.
  - Staged layout for every Coral class >= Medium, every rarity it rolls, 12 seeds: the same seams in
    layout order, the shell's whole layers hold exactly ceil(n/2) lines, need/width/base/thickness equal
    to the plain block's, traced length equal.
  - AC2 (unit): an honest hand, with and without Twin Beam, on 4 classes x 6 seeds: no inner line has any
    melt while the shell stands; every block completes; the shell block takes at most 0.33 s longer.
- `Notes.spec` 14 passed (shell note live; the Notes.record callers gate includes Systems/Seams).
- `node tools/rbx-check.mjs`: 0 errors, 0 warnings.

## Studio checklist (coordinator)

1. Engine: `QA:Invoke("runTests", uid, "SeamMechanics")`: the engine test passes (a forged report on
   an inner line refused with `shell`, progress 0; after the shell, an inner report is taken; a
   re-frozen block of a shell prize has no Shell attribute).
2. AC3 phone playtest in Coral (667 x 375 and a portrait phone): `shellBlock(uid)` (and a natural
   one: `blocks("coral")`, look for the `Shell` attribute). Check: the chip says Shell beside the class
   badge, 12 px gap, nothing clipped; tracing the shell shows only shell lines; the 0.4 s plate burst
   plays; the inner face's lines read clearly. The Field Notes panel lists "Crack a shell block"; a
   shell catch completes it once (toast, `notes(uid)`).
3. Screenshots of the chip and of the burst in a visual-review subagent (opus, high).

## Ready-to-paste evidence

- `--evidence "ZON-05-AC1=SeamMechanics.spec (lune, <commit>): 1e5 seeded Coral rolls per class, Medium-Core 25 % +- 0.5 %, Small 0, other zones 0; re-frozen roll sh=false (Ice.spawnRefrozen); flag in roll.sh kept by the prize"`
- `--evidence "ZON-05-AC2=SeamMechanics.spec unit (lune) + engine in Play (<commit>): inner report refused shell, progress 0, taken after the shell; staged layout = same seams, need/width/base equal (exact), honest hand <= +0.33 s (the burst); Twin Beam never touches an inner line"`
- `--evidence "ZON-05-AC3=Studio <devices> (<commit>): Shell chip mark, inner lines hidden until the 0.4 s burst, inner face readable, Coral note 'Crack a shell block' completed once (screenshots <paths>)"`
