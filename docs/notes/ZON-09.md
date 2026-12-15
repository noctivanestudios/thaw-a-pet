# ZON-09 — Sanctuary rite seams and the Sun Gate (R34, spec rev 92)

Seams agent, build round 2026-12-05, branch `worktree-agent-a6efee427feefee8c`, offline (no Studio).

## Rule as built (rev 92: R34 against rev 69 layers and lines)

- **Which blocks.** `IceLogic.isRite(biome, class)`: a zone with the "rite" mechanic (Config/Biomes
  `MECHANICS.sanctum`) and Large, Titan or Core. `Thaw.rite`.
- **Lit lines.** `TraceLogic.setLit(state, n)`: the first n open lines of the current layer, in layout
  order, take the beam; the others are dim. n = `IceLogic.riteLit(twin, helpers)` = 1 per working beam
  (each player 1, a Twin Beam owner 2, each co-thaw helper 1), at least 1. A dim line is not there for
  the beam (`nearest` skips it), Twin Beam's second spot goes only to another lit line, and when a lit
  line closes the next open line lights. The next layer lights the same way after its burst.
- **Server.** `Systems/Ice.onBegin` sets the lit count with the reservation (the holder's beams).
  `onUpdate` replays the report as always (a dim line melts nothing) and refuses a report whose
  positioned samples all lie on dim lines and melted nothing (`TraceLogic.unlitOnly`) with reason `rite`
  (Guard QUIET: no toast). The lit count travels in the trace snapshot (`traceSync`).
- **Co-thaw hook (owned by the Co-thaw agent).** When a helper joins or leaves a rite block, call
  `TraceLogic.setLit(block.melt, IceLogic.riteLit(twin, helpers))` and re-sync the holders; the client
  takes `lit` from the snapshot and redraws. Done in the build round integration: `Ice.relightRite`
  (from `beginShared` and `dropHelper`) sets the count on every participant's melt and syncs them;
  `tests/Integration.spec`.
- **Work and time.** Lighting removes no line and changes no width, need or base time. The specs'
  honest hand traces a rite block (1 lit) in exactly the time it takes with every line lit (6.79 s
  both, Sanctuary Large Epic).
- **Client.** `BeamController.paintLine` draws a dim line as a faint thin trace (core 0.85, rim 0.7
  transparent; placeholder look) and redraws a line when it lights; the chip's mark says "Rite"
  (`IceController.markOf`, R2).
- **Sun Gate.** `world/Landmarks` builds 8 rays (one per biome, `Biomes.list` order; attribute
  `SunRay` = index, tag `SunRay`, sub-model `Architectural = "Sun Gate rays"`), dim gold foil.
  `Controllers/SunGateController` lights ray k (neon gold) while the player's own Bestiary has every
  species of biome k (`SunGateLogic.lit` on the replicated `album`; no remote; repainted only when the
  lit set changes or a ray streams in). Sunkeeper stays the title rule `biomes >= 8` (R23).
- **Field Notes.** `Systems/Seams`: catch flag `rite` for a prize from a rite block; after a grant
  without paid provenance (`record.bd`, as Titles) and while "Light a Sun Gate ray" is not done and at
  least one ray is lit, `Notes.record{ kind = "ray" }` (NoteLogic counts it once the Sanctuary is
  unlocked). `Notes.MECHANICS.rite = true`, `ray = true`. The Notes.record callers gate in Notes.spec
  lists Systems/Seams (no remote).

## Evidence (offline)

- `lune run tools/sim/run_specs.luau SeamMechanics.spec`: passed 5, failed 0, skipped 1 (engine).
  - AC1: isRite over every zone x class (Sanctuary Large/Titan/Core only); riteLit 1/2/2/3 for
    (no twin), (twin), (1 helper), (twin + helper); 1 beam: line 1 lit, 2-3 dim; 40 samples held on
    line 2 melt nothing and `unlitOnly` is true (false on line 1); closing line 1 lights line 2, line 3
    stays dim; the snapshot carries `lit`; 2 beams: the second spot melts line 2 while lines 1 and 2
    are open, line 3 untouched; 3 beams: line 3 lit; honest hand 6.79 s lit vs 6.79 s all lit.
  - AC3: fixture albums with 0, 3 (biomes 1, 4, 7) and 8 complete biomes (and one biome a species
    short): exactly those rays lit, `SunGateLogic.count` = `TitleLogic.biomesComplete` = 0/3/8;
    Sunkeeper earned only at 8 (`TitleLogic.earned`), rule kind "biomes" count 8.
- `World.spec` (`--dom`): 31 passed (PlacementLint passes with the 8 rays).
- `Notes.spec` 14 passed. `node tools/rbx-check.mjs`: 0 errors, 0 warnings.

## Studio checklist (coordinator)

1. Engine: `QA:Invoke("runTests", uid, "SeamMechanics")`: the forged TraceUpdate on an unlit line of a
   Sanctuary Large is refused with `rite`, progress 0, the block not cracked, no prize (AC2).
2. AC4 phone playtest in the Sanctuary: `thawBlock(uid, "large")`: the lit line stands out from the
   dim ones; closing it lights the next, easy to find; the chip says Rite. With Twin Beam
   (a profile with the twinBeam ability) two lines are lit.
3. Sun Gate from the zone entry: with a fresh profile no ray lit; `discover(uid, "birch", 15)` (ALB-01 QA)
   lights ray 1 without a rejoin; screenshots near and from the entry.
4. Field Notes: "Thaw a rite block" completes on a rite catch in the Sanctuary; "Light a Sun Gate ray"
   on the next catch once a ray is lit and the Sanctuary is unlocked.

## Ready-to-paste evidence

- `--evidence "ZON-09-AC1=SeamMechanics.spec (lune, <commit>): rite = Sanctuary Large/Titan/Core only; lit = beams (1/2/3), layout order, next lights on close; unlit samples melt nothing (unlitOnly); same lines/need/base, honest hand 6.79 s lit = 6.79 s all lit"`
- `--evidence "ZON-09-AC2=SeamMechanics.spec engine in Play (<commit>): forged TraceUpdate on an unlit line -> false, rite; progress 0; not cracked; no prize"`
- `--evidence "ZON-09-AC3=SeamMechanics.spec (lune, <commit>): albums 0/3/8 complete -> exactly those rays lit (SunGateLogic, client from the replicated album, no remote); TitleLogic.biomesComplete 0/3/8; Sunkeeper earned at 8 only by the biomes rule"`
- `--evidence "ZON-09-AC4=Studio <devices> (<commit>): lit seam vs dim seams, next lit seam, Gate rays visible from the entry, both Sanctuary notes live (screenshots <paths>)"`
