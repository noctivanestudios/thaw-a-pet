# Lessons from Ragdoll Launch Tycoon (RLT)

Read-only research of `C:/Noctivane/Projects/ragdoll-launch-tycoon` and the studio tool reports, 2026-12-03.
Each row in section 2 is a regression check for Thaw a Pet. The Result column is `pending` until the check
has actually run, with evidence.

## 1. RLT revision read

| Item | Value |
|---|---|
| Branch | `feat/r3-m1-abilities` (working tree clean, `git status --short` empty) |
| HEAD | `9b9864b` "docs(audit): Claude and Codex hype assessments and restore note" (2026-12-03). It is one commit ahead of `origin/feat/r3-m1-abilities` = `7efdba2` (not pushed). It adds only docs on top of `7efdba2`. |
| Code state | `7efdba2` "feat(world): village beautification pass 1" (2026-12-02). Last verified state: rbx-check PASS, Studio tests 84/84, place saved as v194. |
| Revision of the hype assessments | `36d1349` "chore(wip): snapshot uncommitted world and Blender kit work". It is `7efdba2` plus unverified WIP and now lives only on the local branch `wip/world-2026-12-02`. |
| Match? | **No.** The assessments read `36d1349`; HEAD is `9b9864b`. Both assessments excluded or flagged the WIP. Codex's release risk #1 (a required `Scenery` model) applies only to `36d1349`. Everything else applies to HEAD code. |
| Other branches | `main` = `c931ee5` (older, pushed). `fix/audit-2026-12-01` = `401f362`. |

Sources read: `AGENTS.md`, `CLAUDE.md`, `docs/LESSONS.md` (lessons 1-44), `docs/HANDOFF.md`, `docs/assets.md`,
`docs/playtests.md`, `docs/DEVLOG.md` (parts), `docs/art-direction.md` (parts),
`docs/audit/HYPE_ASSESSMENT_{SUMMARY,CLAUDE,CODEX}_2026-12-03.md`, `CODEX_AUDIT_R4_2026-12-02.md` (newest),
`FIX_STATUS_R4.md` (newest), the High rows of `AUDIT_2026-12-01*.md`, `r4/art/MODELS.md`, `r4/economy/PACING.md`
and `r4/qa/PLAYTESTS.md`. Tools: `SPATIAL_INTELLIGENCE_REPORT.md`, `CREATIVE_PIPELINE_FIX_REPORT.md`,
`VISUAL_BEAUTIFICATION_UPGRADE_REPORT.md`, `SpatialIntelligence/{README,docs/WORKFLOW,docs/HANDOFF}.md`,
the `Guard`/`Extract` Luau, and the output of `uv run nsie -h`.

## 2. Defect (RLT) → check in Thaw a Pet

Thresholds marked *(proposed)* are not RLT numbers. Confirm them in the design spec.

| # | Defect in RLT (evidence) | Check in Thaw a Pet | Result |
|---|---|---|---|
| 1 | **The first action took 20-46 s.** A new player walked 108-460 studs on the road, claimed a plot, then launched. The QA harness measured the claim at 12-17 s, the first launch result at ~46 s and the first purchase at ~55 s; the spec target was 10 s. `CLAIM_FALLBACK = 45` s. Returning players repeated the claim every session (DES-1). RLT shipped no fix; both assessments recommend an auto-assigned starter plot (`r4/qa/PLAYTESTS.md` block 2, hype summary §2). | No walk, plot pick or claim before the first thaw. A Studio Play harness drives a real character (no QA shortcuts) and logs server timestamps at `Players.PlayerAdded`, `CharacterAdded` (control handoff), first guide target shown, first thaw input accepted by the server, and first pet freed. Assert: handoff → guide target ≤ 1 s, PlayerAdded → first thaw accepted ≤ 5 s, first pet freed ≤ 30 s *(proposed)*. Run it for both a new and a returning profile, and log tool latency separately. | pending |
| 2 | **An action was silently lost while the previous one was settling.** A launch sent ~1 s after a purchase was dropped because `session.flight ~= "Idle"`; there was no message and no result for 60 s (F1). | Every rejected request returns a reason, shows a toast and logs `ActionRejected <reason>`. Test: buy, then start a thaw after 0.1, 0.5 and 1.0 s, 20 times each. Assert 0 silent drops. | pending |
| 3 | **The client showed an effect the server refused.** "POGO!" played while the server logged `reject_height`, because the two sides used different windows (F3). | Any client-predicted effect (thaw tick, pickup, hatch FX) uses the same shared config constant as the server check, and rolls back visibly on rejection. A spec asserts the constants are shared. The playtest counts client/server mismatch events and expects 0. | pending |
| 4 | **Decorations ended 2.6 studs below the paving.** `TerrainGap` cleared snow under the paving after a build. A later rebuild placed the tree and presents on the cut terrain, and one present was fully hidden (LESSONS 41, Visual report §2.4). Fix: Village `y()` raycasts the paving and uses `max(terrain, paving)`; run SpatialAudit after every rebuild. | The ground function counts every walkable surface (paving, floors, ice sheets). After each world build and each rebuild, `SpatialAudit.report(<biome root>)` runs for all 8 biomes. Assert BURIED = 0, sunk > 1.5 st = 0, floating > 0.6 st = 0 (excluding `AuditIgnore`). Run it on a fresh build and on a second build to catch order-dependent placement. | pending |
| 5 | **One shared `Random` moved later objects.** Removing one garland reshuffled every tree and rock placed after the market (LESSONS 43). Fix: the market got its own stream, `mrng = Random.new(4412)`. | Each biome and each prop group draws from its own `Random.new(seed)`, with the seeds in config. Test: build the layout, add or remove one item in biome A, rebuild, and assert the per-biome layout signatures of every other biome are identical. | pending |
| 6 | **Objects were placed before later ground edits.** Sign poles were buried up to 25 st (LESSONS 8). Thin-ice and meteor discs hovered 0.8-1.7 st. Boost pads were buried 4-12 st, crystals were sunk to -4.8 st, and the hot spring sat 8.6 st down (MODELS #2-#5, #12-#13). | The build log shows that placement and re-seating run after the last terrain write, and the build fails if the order is wrong. Row 4 covers the per-biome audit. Pet spawn points get a raycast seat check: each pet's bottom is within ±0.3 st of the surface *(proposed)*. | pending |
| 7 | **Rows, grids and mirrors.** The market was mirrored 12/12, rings formed 30 exact-Z rows, and obstacles were laid one per lane per row (LESSONS 28, MODELS #7/#18; owner rule). | SpatialAudit rows = 0 and mirrors = 0 for decor and pet spawn scatter. A generator unit test checks the minimum neighbour gap, that no 20-stud band holds more than N, and the yaw variance. Architecture may be regular only when marked as intentional. | pending |
| 8 | **Loose pieces, coplanar flicker and degenerate faces in meshes.** A one-piece check missed loose parts (LESSONS 5). Coplanar faces flickered in every set (DEVLOG round 6). There were 20 meshes with degenerate faces (MODELS #19). | Blender export gate for each of the 120 pets and every prop: `check_connect.py` reports 0 loose groups; `run_set` fails on non-manifold edges, inside-out shells or tris outside the budget; `coplanar_fix` runs on every export. Any FAIL blocks the upload. | pending |
| 9 | **Multi-part set pieces were loose parts.** The lane pass moved each part on its own, leaving hot-spring rocks 5 st from the pool (LESSONS 7). | Every multi-part prop and every pet is one Model with a PrimaryPart and the pivot taken from the export meta. Test: each template has `GetPivot()` equal to identity and its lowest point at Y 0 (from `import_set.luau`). | pending |
| 10 | **Templates could carry scripts or be incomplete.** Two Creator Store packs carried an injected 13 KB `TextureManager` script (`docs/assets.md`). `Lib.place` cloned scripts and ramp kits could be half-imported (Codex L10). | Clone through a prototype helper that strips `LuaSourceContainer` descendants with a warning. At boot, validate that all 120 pet templates and the required biome templates exist with their required parts, and fail closed with a list of what is missing. Test: an injected script is removed and a missing template is reported. | pending |
| 11 | **The saved world could diverge from the source.** A failed world check outside Studio left a dead lobby (SRV-2). The signature ignored kind, scale and yaw (L9). Missing decorative templates did not block `BUILD COMPLETE` (Codex release risk 1). | The world signature includes kind, scale, radius and yaw. A pre-publish step (`rojo build` plus a cloud test) asserts that the signature matches and that `MissingAssets` = 0. A server that fails the check kicks players with a maintenance message instead of idling. | pending |
| 12 | **Snow whitened the frame.** The baseline playtest showed "over-exposed white snow, no shading". From flight height, snow, ice, sky and fog were one pale blue, and Snowfall almost erased the valley (ART-5/A6). Raw captures had a luminance std of only 0.07 (Creative RC8). Fix: Brightness 2.1, ExposureCompensation -0.3, Bloom Threshold 1.6 (was 0.95), Intensity 0.18, Atmosphere Density 0.32 / Haze 1.8 / Glare 0, snow `#DDE8F4` and never pure white, at most 3 post effects (`World/Lighting.luau`, art direction). | Ice and frost are core to this game, so: (a) a config test checks that no non-Neon world or pet colour is brighter than `#F2F7FF` and that `Bloom.Threshold` is above the brightest non-Neon surface; (b) fixed-camera captures for each biome and each weather, including the heaviest snowfall, must show clipped highlights ≤ 2% and luminance std ≥ 0.12 *(proposed)*; (c) a frozen pet must read against its biome ground in greyscale. | pending |
| 13 | **Mobile buttons were crowded.** The gap stayed 8 px while the buttons grew to 100 px; the owner said "you often forget this" (LESSONS 34). Fix: `gap = max(12 px, 0.2 × button)` (`Hud/FlightGrid.luau`). Also, the menu rail stayed clickable mid-action (CLI-1), and phone panels showed only 1.3 card rows, hiding BUY and EQUIP (CLI-2). | A device-matrix script (phone 705×338 and 800×360, tablet, desktop, console) runs with the most buttons on screen. It checks every pair of buttons for a gap of at least `max(12, 0.2 × size)` px, no overlap with Roblox reserved zones (thumbstick, jump, top bar; `roblox-ui-layout`), primary buttons fully inside panel bounds, and menus locked during a thaw or trade. Screenshots are saved per device. | pending |
| 14 | **Emoji rendered as empty squares.** The coin and bubble emoji showed as boxes in Roblox fonts (LESSONS 33, 40). | A glyph lint over `src/**/*.luau` string literals fails on any 4-byte UTF-8 sequence or any symbol codepoint above U+2000 not on an allowlist. A glyph joins the allowlist only after a screenshot proves it renders. Icons are ImageLabels with asset ids. | pending |
| 15 | **Text was sized by guesswork.** `TextScaled` made equal boards show different letter sizes (LESSONS 9), two-line boxes were cut on phones (LESSONS 19), and amounts showed `$` instead of coins (LESSONS 33). | One type-scale module, and no `TextScaled` on body text. A script asserts `TextFits == true` for every visible TextLabel on the phone layout. Grep for `"$"` in UI strings must return 0; amounts go through one currency formatter. | pending |
| 16 | **Outcome FX were guessed from state diffs.** Purchase sounds sometimes did not ring, because cash and items arrive in separate updates (LESSONS 26). | Sounds and FX for server outcomes (pet freed, hatch, trade completed, purchase) are triggered only by a server event. A test counts outcome events against outcomes and expects them equal. | pending |
| 17 | **A time limit ended in a hard cut, and pickups had to be armed.** "I was still riding but the run ended" (LESSONS 35). Inventory bonuses were "not intuitive" (LESSONS 36). | Thaw timers and boosts end with a visible ease-out or countdown, never a cut. A pickup acts on touch and shows a toast. Covered by a UX checklist plus a playtest screenshot. | pending |
| 18 | **Product IDs were 0.** Every pass and product id in `src/shared/Products.luau` is 0, so the shop hides them and live purchases were never tested (hype summary §6). | `Products.spec`: in a release build (target PlaceId in `PRODUCTION_PLACE_IDS`), every id is > 0 and `GetProductInfoAsync` returns the expected kind (pass or product) with `IsForSale` true. In dev, items with id 0 are hidden and logged. Prices are always read from `GetProductInfoAsync`, never hard-coded. | pending |
| 19 | **The production place identity was unset.** `PRODUCTION_PLACE_IDS = {}`; an unlisted published place turns players away (`Data/Stores.luau`, Codex release risk 2). | Port `Stores.luau` and `Stores.spec.luau`: dev and production stores are separate, and Studio always uses dev. The pre-publish check asserts the target PlaceId is listed. | pending |
| 20 | **The profile load deadline equalled ProfileStore's session-steal time.** `LOAD_DEADLINE = 45` s = 5 + 4×10 s, so players were kicked just before the steal after a server crash (SRV-1). | The load deadline is 90-120 s, or counts only time spent in DataStore errors. Test with a mock locked session: a failed load is never treated as a new player, and the player sees a retry or kick message. | pending |
| 21 | **The receipt history was capped at 100.** A lost acknowledgement plus 100 newer purchases allowed a double grant (AUDIT 2026-12-01, rated Medium). | Keep `PurchaseId`s by age, not by count. Record the id before granting, and return `PurchaseGranted` only after a successful save. Test: replay one receipt after 150 newer ones and expect no second grant. | pending |
| 22 | **Rewards were paid on an interrupted action, and a cooldown was booked with no item.** A Jackpot was paid on a cut flight without consuming the globe (H1). The globe cooldown was written before a grant that returned 0 at the inventory cap (L8). | Consuming the source, granting the pet and writing the cooldown happen in one server step. With a full pet inventory, the server refuses before consuming anything. Tests: leaving, resetting or teleporting mid-thaw, and starting a thaw with a full inventory. | pending |
| 23 | **The client judged outcomes, and air/ground rules were not enforced on the server.** Obstacles were judged on the client (H3, accepted). Turbo worked in the air (H2). Pad credit was given from up to 20 st below a pad (M4). | Thaw progress, rarity rolls, hatch results and trade validity are server-only. A per-remote spec (the RLT `Net.spec.luau` pattern) covers types, NaN/inf, negative and non-integer values, ranges, string length, Instance ancestry and ownership, distance, rate limits and state. | pending |
| 24 | **Uncapped farming through a private session.** A two-player private Derby every 360 s paid the winner 20 Snowflakes (M5, open). | Trading: two-phase server commit with both profiles locked, an idempotent trade id, rate limits and a value sanity check. Tests: disconnect at each phase gives no duplicate and no loss; two alt accounts trading in a loop gain nothing. The pacing sim includes trade and social sources. | pending |
| 25 | **Robux could shift hidden odds of random items.** Robux packs bought currency for a Relic Magnet that widened pickups of hidden-odds accessories (ECO-1, policy text fetched in that audit). | Any random pet outcome reachable with Robux, directly or through bought currency or luck boosts, shows its odds before purchase, per Roblox's paid random items policy (check the current docs before building). Test: the displayed odds table and the rolled table come from the same config. | pending |
| 26 | **Two Studio windows on one place; stale instance ids.** A second window dropped the first window's Team Create session (error 279), and ids change after a reload (LESSONS 37). | Session preflight: `list_roblox_studios` must return exactly one instance with the target PlaceId; call it again after any Studio restart or reload; abort on 0 or more than 1. Only one agent drives a place. | pending |
| 27 | **Server state was read the wrong way.** `execute_luau` requires fresh module copies, so a probe saw no profile or plot (LESSONS 17, 39). A QA launch fired before the plot was claimed (LESSONS 23). | Verify server state in a Play session through the Studio-only `ServerStorage.QA` BindableFunction (`RunService:IsStudio()` plus a UserId allowlist), or by reading Instances and attributes. Wait until the session reports ready before acting. A spec asserts that QA does not exist outside Studio. | pending |
| 28 | **Studio state was out of step with disk.** A rebuild could run before Rojo synced (LESSONS 13). Waiting on Heartbeat in Edit hung Studio, and the restart left Rojo disconnected (LESSONS 24). Captures went stale or black (LESSONS 10, 27, 44). | Before a rebuild or test, assert the synced `Source` contains the change marker (e.g. `BUILD_VERSION`). Use `task.wait` in Edit, never Heartbeat. After a restart, check the Rojo connection. If two captures are identical, place a probe part; take visual checks in Play and re-capture after a rebuild. | pending |
| 29 | **Phone budget was unknown.** Streaming was off, with ≥ 797k tris (2,767 meshes unreadable), 147 PointLights, 2,827 Neon parts, 31M terrain voxels, and free-plot ramps took 118K of 148K tris at spawn (MODELS #1/#14/#20, PERF-1/2). It was never run on a real phone. | Streaming is on from the first build. A tri budget per pet is enforced at export *(proposed ≤ 500 tris)*, plus a per-biome budget. Other players' pets beyond a set distance are culled or LODed. Run MicroProfiler and memory on a real low-end Android phone before content scale-up: 10 players, each with the maximum followers. | pending |
| 30 | **Asset licences were not logged.** Mountain0-6, Igloo, BigIgloo, Penguin and Snowman_Store had no log entry; 29 third-party mesh ids could not be read (MODELS #11). | A script lists every MeshId, TextureID, SoundId and Image id in the place and in `src/`, and diffs them against `docs/assets.md`. Expect 0 unlogged ids. Every Creator Store model gets a script audit before insert. | pending |
| 31 | **Process debt: git and docs.** The commit history had to be rewritten for Conventional Commits with the owner as sole author (LESSONS 21). `sed -i` stripped CR from CRLF docs (LESSONS 22). The spec and economy docs went stale (L11). | Follow the studio commit conventions from the first commit. Add `.gitattributes` for line endings and check `git diff --stat` before committing. `node tools/game-plan.mjs guard` must pass. Any rule change gets a spec revision. | pending |
| 32 | **Progression was front-loaded.** In simulation, an engaged player saw every lobby, ability and tier within ~35 min, with 23 "new thing" events in the first 11 min, and reached the Peak cap on day 6 (PACING §3-4). The recommender weighs days 2-28. | Run a pacing sim (RLT stdlib pattern: `pacing_sim.py`) before pricing. KPIs per profile: new-system events per minute in the first 10 min, time to collect all 120 pets, and the share of content left on day 7. Add analytics events for each sim input. | pending |

## 3. Reusable toolchain

**Already in this repo from the Agent Kit scaffold, same as RLT.** `rokit.toml`: rojo `rojo-rbx/rojo@7.7.1`,
wally `UpliftGames/wally@0.3.2`, luau-lsp `JohnnyMorganz/luau-lsp@1.70.1`, selene `Kampfkarren/selene@0.32.0`,
stylua `JohnnyMorganz/StyLua@2.6.0`, lune `lune-org/lune@0.11.0`. The scaffold also provides `tools/rbx-check.mjs`,
`tools/rbx-cloud.mjs`, `tools/game-plan.mjs`, `tools/lib/{toolchain,features}.mjs`, `tests/TestRunner.luau`,
`.luaurc` (`languageMode: strict`), `selene.toml` (`std = "roblox"`, excludes Packages/DevPackages/ServerPackages),
`stylua.toml` (column 120, Unix, Tabs, width 4, AutoPreferDouble, call_parentheses Always), `.vscode`
(luau-lsp sourcemap autogenerate, StyLua format on save) and `roblox-kit.json` (universeId/placeId/testPlaceId).

**Copy or adapt from RLT** (paths relative to the RLT root):

| File | Why |
|---|---|
| `wally.toml` `[server-dependencies] ProfileStore = "lm-loleris/profilestore@1.0.3"` + `ServerScriptService.ServerPackages` in the project | Session-locked saves |
| `place.project.json` | Builds the full place from Git: `rojo build place.project.json -o build/<Game>.rbxl`. It adds `place/Assets.rbxm` → `ReplicatedStorage.Assets`, `place/WorldAssets.rbxm` → `ServerStorage.WorldAssets`, and pins `Workspace.FallenPartsDestroyHeight` |
| `src/server/Data/Stores.luau` + `tests/Stores.spec.luau` | Dev/production store split; an unknown place does not run |
| `src/server/Systems/QA.luau` | Studio-only QA commands (`QA:Invoke("help")`, `reset`, `reload`, `grant`, `setField`, `getState`, `getProfile`) |
| `src/server/Analytics.luau` | AnalyticsService wrapper (onboarding, economy and custom events) |
| `tests/Net.spec.luau`, `Data.spec.luau` | Remote-validation and migration test patterns |
| `tools/studio/import_set.luau` | Turns an inserted Open Cloud FBX into prefab Models: yaw, grouping, pivot, Glow → Neon |
| `tools/studio/make_materials.luau` | Creates MaterialVariants with plugin rights; they live in the saved place |
| `.gitignore` additions | `*.blend1`, `__pycache__/`, `build/`, `*.rbxl(x)`, `.env`, large store-art renders |
| `.github/workflows/ci.yml` | Already scaffolded. Job `check`: Node 22, Rokit, `rokit install --no-trust-check`, `wally install`, `node tools/rbx-check.mjs`. Job `cloud-tests` runs only if `vars.ROBLOX_TEST_PLACE_ID` is set (secret `ROBLOX_API_KEY`, scopes `universe-places:write` and `universe.place.luau-execution-session:write`). Note: CI pipes the Rokit install script into bash. |

**Test layout.** `tests/` → `ServerStorage.Tests`. Each `*.spec.luau` returns `function(t)` with
`t.test(name, fn)` and `t.expect(x).toBe/toEqual/toBeTruthy/toThrow`. The runner is dependency-free.
RLT had 14 spec files, 84 tests.

**Commands.**

- `rokit install` and `wally install`.
- `node tools/rbx-check.mjs [--fix]` runs StyLua, selene, luau-lsp strict and a Rojo build. luau-lsp definitions are fetched from GitHub and cached for 7 days in `~/.roblox-agent-kit`.
- `rojo serve default.project.json --port 34872`.
- Studio tests: `execute_luau` `require(game.ServerStorage.Tests.TestRunner).run(game.ServerStorage.Tests)`, run on the server in a Play session.
- Cloud tests: `node tools/rbx-cloud.mjs test`.
- Build plan: `node tools/game-plan.mjs status|validate|next|guard`.
- Economy: a stdlib Python sim (`sim/economy_sim.py`, `docs/audit/r4/economy/pacing_sim.py [quick|proposals]`).

## 4. Asset pipeline recipes

**Blender meshes (persistent route).**

1. Write one script per set, `art/blender/scripts/build_<set>.py`, using the shared helper `rlt_kit.py`:
   - 1 Blender unit = 1 stud. Blender (x,y,z) = Roblox (-x,z,y). Front = Blender -Y = Roblox -Z.
   - One 256 px palette atlas, `textures/<game>_palette.png`: 16×16 swatches with mirrored rows. Only append colours; never reorder them.
   - Run it headless: `"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --python build_<set>.py`.
2. `rlt_kit.run_set(setname, items, …)` does the rest:
   - Checks each object: tris within its budget, manifold, no inside-out shells, minimum z on the ground.
   - Runs `coplanar_fix` (pulls the smaller face in by 0.06 st) and applies transforms.
   - Exports the FBX with `global_scale=1, apply_unit_scale, FBX_SCALE_UNITS, axis_forward='-Z', axis_up='Y', bake_space_transform, use_triangles, mesh_smooth_type='FACE', embed_textures, path_mode='COPY'`.
   - Copies the FBX and the palette to the approved upload folder `C:/Noctivane/Sandbox/<game>/` and saves `<set>.blend`.
   - Writes `export/<set>_meta.json`: per object `sizeStuds{X,Y,Z}` in Roblox axes, `tris`, `bboxBlender{min,max}`, `shells`, `nonManifoldEdges`, `insideOutShells`, `pivot`, `glowColorHex`.
   - Renders a contact sheet. It exits with code 2 on any FAIL.
3. Extra checks:
   - `blender -b X.blend --python check_connect.py -- [Name1,Name2] [render_dir]` renders loose groups in magenta.
   - Re-export without a rebuild: `blender -b <set>.blend --python reexport.py -- <set> <outname>`.
4. Upload the FBX as a Model through Open Cloud to the owner's account. This needs owner approval per batch. RLT used creator user `12094198501` and recorded the asset id in `docs/assets.md`.
5. Into Studio:
   - Insert the asset by id. It arrives with a random yaw.
   - `execute_luau` `tools/studio/import_set.luau` straightens the yaw, groups `<Base>` + `<Base>_Glow` into a Model, and puts the pivot on the meta origin through the PrimaryPart `PivotOffset` (`WorldPivot` is ignored when a PrimaryPart exists). It turns Glow parts into Neon.
   - The templates go to `ServerStorage.WorldAssets.<Set>` or `ReplicatedStorage.Assets`.
   - Mesh fixes: re-upload, then `MeshPart:ApplyMesh` onto the existing template. ApplyMesh keeps the old Size, so set Size from the new mesh and re-place from the meta bbox centre (LESSONS 6).
6. What persists and what does not:
   - **Persistent:** uploaded asset ids; the saved cloud place version; snapshots `place/Assets.rbxm` and `place/WorldAssets.rbxm` in Git (RLT commit `3d47f5c`; the export step itself is not recorded in the RLT docs).
   - **Session-only:** EditableMesh → `CreateMeshPartAsync` (the NSIE tavern), unsaved Edit builds, and anything done in Play mode.
   - MaterialVariant textures need plugin rights (`make_materials.luau`) and must be saved in the place.
   - Studio `generate_mesh` publishes every result to the account, so it needs approval.
   - The local generative tools were removed on 2026-12-03.

**Audio (roblox-sfx, no upload, no key).** Scripts are in `C:/Users/User/.claude/skills/roblox-sfx/scripts/`. In RLT the
working folder was `art/audio/`.

```
python find_sfx.py spec art/audio/spec.json --out art/audio/candidates.json --per-role 5
python emit_probe.py art/audio/candidates.json --out art/audio
# execute_luau art/audio/probe.lua   -> creates SoundService.SFXProbe (Volume 0), returns at once
# execute_luau art/audio/report.lua  -> save the return value verbatim as art/audio/report.txt; rerun once if loaded=false
python pick.py art/audio/candidates.json art/audio/report.txt --out art/audio/manifest.json
python emit_bank.py art/audio/manifest.json --out art/audio      # SoundBank.luau, Sfx.luau, install.lua, tour.lua
# execute_luau install.lua (SoundService.SFX); execute_luau tour.lua so the owner can judge by ear
```

The files:

- `spec.json`: `{name, roles:[{name, query, kind: SoundEffect|Music, min_len, max_len, volume, looped?}]}`.
- `candidates.json`: the roles, each with `candidates:[{id, name, audioType, artist, listed_duration, created, creator_id, creator, creator_verified, up_votes, up_percent, free, score}]`.
- `report.txt`: CSV `role,id,loaded,length`.
- `manifest.json`: `{name, sounds:[{role, id, name, creator, length, volume, looped, kind, source}]}`.

The gates are `IsLoaded`, then `TimeLength > 0`, then `min_len ≤ TimeLength ≤ max_len`. An unfilled role is a failure.

RLT rules:

- Skip titles that name other games (likely covers).
- Prefer licensed creators (ProSoundEffects, APMOfficial).
- Creator Store audio is not licensed for external video.
- Free ids can disappear; re-run the pipeline when one does.
- The final ids lived in `src/shared/Sounds.luau`.
- RLT's mix was never judged by ear.

**Asset log format (`docs/assets.md`).** One table per source type, with Studio name, source, creator, asset id,
licence/notes and verdict (reviewed, own or rejected, plus the reason). Own Blender sets are logged as set, .blend/FBX,
asset id, location in the place and users. Every re-upload gets a dated table with the new id and what changed.
Audio is logged as role, id, title, creator and measured length. Rejected packs are listed with the reason.

## 5. NSIE usage

**Location.** `C:/Noctivane/Tools/SpatialIntelligence`: local Git, Python 3.12 via `uv`, Lune 0.11. Run
`cd C:/Noctivane/Tools/SpatialIntelligence && PYTHONIOENCODING=utf-8 uv run nsie <cmd>`. The lab is in `lab/`; the
junction `C:/Noctivane/Sandbox/SpatialIntelligenceLab` points to it. `uv run pytest -q` runs 19 tests.

**CLI subcommands** (verified with `uv run nsie -h` on 2026-12-03): `decode`, `build-modules`, `build-tree`,
`summary`, `inspect`, `query`, `neighbors`, `diff`, `view`, `capture`, `annotate`, `check`, `graph`, `validate`, `solve`,
`build`, `preview`.

**Guard.**

- `Guard.assertSandbox` requires `game.PlaceId == 116230176838681` and the workspace attribute `NSIE_Sandbox == true`; if either is missing it fails closed.
- Guarded calls: `Extract.run{register=true}` and the `Project` camera, marker and run calls.
- `Extract.run` with `register=false` is not guarded, but it still writes `ServerStorage.NSIE_Out`.
- Skill rule: verify the session with `list_roblox_studios` first. Never point NSIE writes at a game place, and never save or publish the sandbox.

**Transport (no HTTP).**

- Out of Studio: Luau writes `StringValue` chunks of 60,000 chars to `ServerStorage.NSIE_Out`, QA MCP `export_rbxm` saves them to `lab/build/out.rbxm`, and `nsie decode` reads them.
- Into Studio: `nsie build-tree` produces an `.rbxm`, which QA MCP `import_rbxm` loads.
- Modules: `nsie build-modules` produces `lab/build/nsie_modules.rbxm`, which is imported into `ServerStorage.NSIE`.
- Lune drops `Model.WorldPivot`, so the pivot travels as the `NSIE_Pivot` attribute.

**The loop.**

1. Extract (register), then `decode`, `summary` and `check`.
2. `view --view top|iso|multi --mode geometry|clearance`, plus Set-of-Mark capture (calib, then clean; accept only `same_view`, `camera_hash_match` and `maxProjErrPx = 0`).
3. `validate intent.json`.
4. `solve problem.json`, `build`, `preview` (with `--water` on a coast), `check`, `validate`.
5. `build-tree` and import into the sandbox.
6. Re-extract, `diff`, `check`, `validate`.

Make at most 3 iterations and keep a `solve_log.md`.

Terrain facts:

- A solid surface sits at FillBlock top + 2 st.
- A water surface sits at the fill top.
- A solid fill does not displace water.
- Grass decoration shows through flush paving; repaint it with `lab/village/terrain_paving.luau`.

**Into a non-sandbox target place.** NSIE has **no** route: writes outside the sandbox fail closed, and NSIE saves and
publishes nothing. RLT never ran NSIE on its own place; integration into a game was deferred by the owner.
Proposed route (not yet exercised):

1. Commit the solved blueprint (`problem.json`, `intent.json` and the item spec) into this repo.
2. Have the Rojo world builder place it from config (code stays the source of truth), or commit the build-tree `.rbxm` under `place/` for `place.project.json`.
3. Rebuild in the target place, then verify with the read-only `C:/Noctivane/Tools/Creative/studio/SpatialAudit.luau` (`SA.report(root, {ground = …})`, `SA.views`) and fixed-camera screenshots.

## 6. Open risks that carry over to a pet-collection game

1. **The hook is unproven.** No outside player ever played RLT; the build ran far ahead of its core, and Gate C ("fun observed in a playtest") never closed. Freeze breadth until a small, unprompted real-phone test of the first thaw passes.
2. **The first minute is slow** (row 1). The spec promised 10 s and the measured time was 20-46 s.
3. **No engineered clip moment.** The crash was the default ending and was never staged. The thaw and hatch reveal must be a designed moment (escalation by rarity, readable on a phone), not just a result card.
4. **The social layer did not produce co-play.** There was no invite flow, the plot was forgotten between sessions, and Derby needed 3+ players. With 10-player servers, any feature that needs N players will rarely run at soft-launch population. Trading needs critical mass and is the largest exploit surface (rows 22-24).
5. **Front-loaded progression** (row 32). All the numbers were simulated with no player data. Instrument first, then tune.
6. **Phone performance was never measured** on a real device. Touch input on GUI cannot be tested through MCP in the Device Simulator; it needs a real device or the owner. 120 pets × 10 players' followers is the main budget risk.
7. **Launch blockers in RLT that will recur:** product ids 0, `PRODUCTION_PLACE_IDS` empty, analytics never run on a published build, live DataStore reload and receipts never verified, and 2+ client, gamepad and real-controller tests never run.
8. **Paid random items policy versus the owner's "hidden odds" preference** (RLT memory: quiet discovery, hidden odds). That preference cannot apply to any pet outcome reachable with Robux (row 25). The owner must decide before monetization design.
9. **Competitive integrity:** client-judged outcomes were accepted in RLT (H3). Pet value, trades and leaderboards make that unacceptable here.
10. **Licences and store art:** some third-party licences were never recorded. The RLT store art was rejected because it came from a proxy scene. Store art must be captured from real gameplay (Creative report RC1/RC8), and Creator Store audio cannot go into external trailers.
11. **Content scale:** 120 pets × 8 biomes multiplies QA. Every per-pet check (tris, connectivity, pivot, size, seat, glyphs, licence) must be automated in the export and boot gates, not done by hand.
