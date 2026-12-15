# Build round 2026-12-05 evening: implement every unbuilt feature

Owner: `design/owner-input/2026-12-05-implement-remaining.md` ("implement first, polish later").
Working rules: `docs/notes/AGENT-RULES.md` "Working rules" still apply (worktree, merge main before you
start and before your last commit, never touch main, no push, no `game-plan start/done`, no Studio MCP, no
owner questions, Conventional Commits with NO Co-Authored-By trailer, never `git add -A`). Its file
ownership table is replaced by the one below.

"Implement" means: the code exists and is wired end to end (server rules, remotes through `Net/Guard`,
data through `Data/Template`/`Data/Migrate`, client UI or world object, analytics names, Field Notes
flags and title `LIVE` flags for the mechanic), pure logic has Lune specs, engine behaviour has engine
specs (run later in Studio), `node tools/rbx-check.mjs` passes and the merge gate shows no new failures.
Visual polish, feel tuning and taste calls are out of scope: use plain, readable placeholders that follow
the UI rules (48 px targets, 12 px gaps, text >= 18 px on phones, minimal player text, `UiSizes`
tokens, `UI/Dialog` chrome) and the world rules (organic decor, `PlacementLint`).

Merge gate (run it in your worktree before reporting; adapt the `cd` path):
`bash C:/Noctivane/Sandbox/thaw-a-pet/merge-gate.sh <label>` runs rbx-check, plan validate, trace_sim,
catch_sim, economy_sim, economy_model and the DOM spec set against `dom-baseline-625f26a.txt`. Copy the
script, change its `cd` line to your worktree, and run the copy. Copy `ServerPackages` from the main
checkout if your worktree lacks it.

## Agents and file ownership

| Agent | Features | Owns |
|---|---|---|
| Seams | ZON-02 ring seam style, ZON-05 Coral shell, ZON-09 rite seams + per-player Sun Gate, ICE-07 class-time test, ANA-01 `ThawRejected` caller | seam generation in `Logic/IceLogic` (`SEAM_STYLES`, layouts), stage and refusal rules in `Logic/TraceLogic`, seam drawing in `Controllers/BeamController` and `Controllers/IceController`, `Config/Biomes` seam styles, `world/Landmarks` Sun Gate, refusal reasons `shell`/`rite` in `Systems/Ice` |
| Co-thaw | ZON-07 co-thaw and Grotto glow, COR-01 Core Ice | the reservation model in `Systems/Ice` (one owner plus helpers, many contributors), new `Systems/CoThaw`/`Systems/CoreIce` (names yours), the hub crater block, the Helpers setting (`Systems/Settings`, `SettingsController`), the `coreIce` chip driver through `HudController.setChip`, `Titles.LIVE.core`/`cothaw` |
| Spawns | RAR-01 rare rest, SOC-02 comets, WTH-02 weather effects, ZON-08 slick sheets in the world | `Logic/IceSpawnLogic`, `IceLogic.rollClass`/variant roll, fill/respawn paths in `Systems/Ice`, new `Config/RareWindows`, `Logic/RareLogic`, new `Systems/Comets`, `Systems/Weather` consumers, `world/Biome` sheets, `Titles.LIVE.comet`, the Bestiary rest line, the weather cycle in `tools/sim/economy_model.mjs` |
| Overdrive | ZON-06 Overdrive and Forge warm vents, QLT-03 + SHP-02 Thaw Charge use path | the speed path in `Systems/Ice` (`speedFor`/`thawFor`, one multiplier hook), new `Systems/Overdrive`, `Purchases.useCharge`/`CHARGE_READY`, `ShopAction("charge")`, the Overdrive and Charge controls (`InputController` binding, HUD button), Forge warm vent props in `world/` |
| Hooks | TRD-01 Collection Trades button + Bestiary wishlist toggle, AUD-01 other players' beams (`BeamSync`, max 3 at 25 %) and an event-theme music role, ECO-01 median Boots column | `CollectionController`, `BestiaryController` (hooks only), new `Controllers/OtherBeamsController` and a server relay (new module), `Config/FeedbackBank` event role, `tools/sim/economy_sim.mjs` report |

`Systems/Ice` is shared by four agents: keep your edits in it to small hooks that call your own new
modules, in the functions your row names. Shared registries (`Config/UiText`, `Config/EconomyData.json`,
`Server/Analytics` allowlist, `Net` remote list, `Net/Guard` specs, `Data/Template`, `Config/Titles`,
`Systems/Notes` `MECHANICS`): add entries in your own named block at the end of a list; never reorder or
rewrite others' entries. Flip a Field Notes `MECHANICS` flag when its mechanic is built: Seams `dig`,
`shell`, `rite`, `ray`; Spawns `slide`, `slick`; Overdrive `overdrive`, `warm`.

Spec revisions only if a requirement must change; reserved numbers: Seams 92, Co-thaw 93, Spawns 94,
Overdrive 95, Hooks 96 (header and `spec_revision` stay at the highest number on main).

Deliverables per feature: `docs/notes/<ID>.md` (what was built, the Studio checklist with exact engine
specs to run and what to look at on desktop and a 667x375 phone, and ready-to-paste
`--evidence "<AC-ID>=..."` lines for the offline ACs), one `design/PROGRESS.md` line, `docs/LESSONS.md`
for real lessons. Report under 400 words: `## Status`, `## Changes`, `## Verification`, `## Issues`,
`## Next Step`.
