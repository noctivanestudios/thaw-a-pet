# Parallel build rules (coordinator, 2026-12-04 late)

Every build agent reads this first. Owner sources: `design/owner-input/2026-12-04-thaw-p0.md` (P0),
`2026-12-04-build-all.md`, `2026-12-04-blocky-style.md`.

## Working rules

- You work in your own git worktree. `git merge main` before you start and again before your final commit.
  Never edit the main checkout, never merge into main, never push. The coordinator merges.
- Read `C:/Noctivane/AGENTS.md`, the repo `AGENTS.md`, `docs/ARCHITECTURE.md` (extension points: use them),
  `docs/LESSONS.md`, the GAME_SPEC sections and the `design/features.json` acceptance criteria of your
  features (`node tools/game-plan.mjs` prints them with `next`; or read the JSON).
- Plan status: do NOT run `game-plan start` or `done` (only one feature may be in progress and the
  coordinator sequences them). Put ready-to-paste `--evidence` lines per AC in your notes file.
- Requirements change only through a spec revision, and only with the number the coordinator gave you
  (GAME_SPEC header line + revision line, DECISIONS section, features.json `spec_revision`;
  `game-plan validate` and `guard`). Implementing the current spec needs no revision.
- Server-authoritative: the client sends intent only. Every remote goes through `Net/Guard` arg specs and
  rate limits; ownership, state, distance and cooldown re-checked on the server. DataStore changes only
  through `Data/Template` defaults or a `Data/Migrate` step (a failed load is never a new player).
  Coins only through `Wallet`. Analytics names only from the `Analytics` allowlist (max 20 economy types).
- UI: 48 px touch targets, 12 px gaps (owner checks gaps between buttons every time), text >= 18 px on
  phones, no overlap with Roblox reserved zones, `Logic/UiSizes` tokens, `UI/Dialog` chrome, minimal player
  text (owner cuts explainers and stat clutter; action-named buttons), no middle dot (glyph lint).
- Original content only: no names, art, sounds or designs copied from existing games. External assets:
  free Creator Store or CC0 with commercial use, no scripts inside, recorded in `docs/ASSET_LOG.md`. No paid
  services, no uploads without the coordinator.
- Tests: pure specs under Lune (`lune run tools/sim/run_specs.luau Name.spec`; "passed 0" means nothing
  ran), engine specs for anything that needs services (they run later in Studio). Values that pass through
  Vector2/Vector3/CFrame are float32 in the engine. `node tools/rbx-check.mjs` must PASS. Long output via
  `C:/Noctivane/Tools/ContextEconomy/run-summarized.sh -l <label> -- <cmd>`. Copy `ServerPackages` from the
  main checkout if it is missing in your worktree.
- Commits: Conventional Commits, small and early (a session can lose its shell), NO Co-Authored-By
  trailer, never `git add -A` (stage your files by name).
- Studio: do not use Studio MCP tools. Rojo serves main; your code reaches Studio only after the merge.
  Write the exact Studio checklist (engine tests to run, what to look at, devices) in your notes file;
  the coordinator schedules Studio phases one agent at a time.
- Do not ask the owner; make reversible calls and record them in DECISIONS with the reason.
- Docs: `docs/notes/<FEATURE>.md`, one PROGRESS line per feature, LESSONS entries for real lessons.
- Report to the coordinator under 400 words: `## Status`, `## Changes`, `## Verification`, `## Issues`,
  `## Next Step`.

## File ownership (do not edit files owned by another agent; ask through your report)

| Agent | Owns |
|---|---|
| P0 thaw (rev 69) | Config/Trace, Logic/TraceLogic, Logic/ThawAssist, Controllers/BeamController, Systems/Ice, Logic/IceLogic, Logic/IceSpawnLogic, Logic/FocusFrame, Controllers/InputController, Controllers/IceController, Logic/IceLodLogic, EconomyLogic tolerance/thaw parts, the beam Upgrades row text, thaw sounds and thaw VFX |
| Aurora/sky | Effects/Aurora, Controllers/WeatherController, Config/WeatherData, Config/AuroraData, Logic/AuroraLogic, sky, clouds, sun and moon |
| Followers/QA | Controllers/FollowerController, Logic/FollowFormation, Logic/FollowSize, UI/FocusClear, Logic/DailyLayout, Controllers/DailyController, Logic/BestiaryLayout |
| Runners (rev 73) | Systems/Catch, Logic/CatchLogic, Config/Archetypes, Controllers/CatchController, Logic/MarkerLogic, Systems/Movement (slick ice), tools/sim/catch_sim |
| Trade | new Systems/Trade*, Logic/TradeLogic, Controllers/TradeController, trade journal in Data |
| Shop | new Controllers/ShopController, Systems/Purchases, Systems/Receipts, `Products.luau`, festival/VIP systems |
| Pet meta | tools/sim economy model for ECO-03, new Talents/Skills/Huddles modules and their UI |
| Pet animation | new Logic/PetAnim, Controllers/PetAnimController |
| Field Notes + night species | new Systems/FieldNotes, Logic/NotesLogic, Controllers/NotesController, species conditions |
| Assets restyle (rev 74) | `world/` builders and props, `src/shared/HeaterModels` (grip numbers frozen), `materials/`, `Config/MaterialPalette` |
| Feel (audio + VFX) | new Controllers/Feedback*, Config/FeedbackBank, music, `Config/SoundBank` entries outside the thaw ones |

Shared registries (`Config/Modifiers`, `Config/Abilities`, `Config/UiText`, `Config/EconomyData.json`,
`Server/Analytics`, `Net/Guard` specs, `Data/Template`): add your entries in your own clearly named
block at the end of a list; never reorder or rewrite others' entries. Hooks into another agent's file:
prefer listening to existing remotes, attributes and signals; otherwise name the one-line hook you need
in your report and the coordinator adds it after the merge.

Features that change the thaw (ZON-02 seam levers, ZON-05, ZON-06, ZON-07, ZON-09, COR-01, SOC-02, ICE-07,
RAR-01) start after the P0 merge. WTH-02 starts after the sky and runner merges.

## Spec revision counter (added 2026-12-04, after rev 69 landed late)

The GAME_SPEC header and `features.json` `spec_revision` are a counter that only goes up (main is at 82;
81 is reserved for the Bestiary research rework). When you write your assigned revision number: add your
"Revision N" line in numeric order, keep the header and `spec_revision` at the highest number already on
main (never lower them), and run `game-plan validate` and `guard` after `git merge main`.
