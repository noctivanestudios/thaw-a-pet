# Handoff — Thaw a Pet!

## 2026-12-15 | Five-star forms imported from Blender

- Branch `art/fivestar-import`: the owner-approved FiveStar Blender scenes now drive ★5 for 120 species (`src/shared/PetParts/FiveStarForms.luau` + generated `FiveStarData/`); 49 species over the 40-part budget keep procedural ★5 (list in `docs/PETBUILDER.md`). ★1–★4, ice and tinted builds are unchanged. Exporter: `python tools/fivestar/build.py --overrides tools/fivestar/overrides.txt` (deterministic).
- Overrides (43 "ship" forms of `Sandbox/thaw-a-pet/fivestar-fix/FINAL_SHIP.json`, each `fivestar-fix/<id>.blend`; the 16 that used `fivestar-fix/budget/*_budget.blend` were checked identical and repointed): 23 imported. Mist Steed's is left out (recolour only; EVO-01 needs a changed anatomy). Budget pass (`C:/Noctivane/Sandbox/thaw-a-pet/fivestar-budget/REPORT.md`): copies of the over-budget scenes lose hidden boxes, hidden-join merges and minimal detail (never eyes, face, limbs or across motion groups), with before/after renders, pixel diffs and a visual verdict. 5 fit: Aurora Leviathan and Axolotl King newly imported; Coal Piglet, Ripple Otter and Sunpatch Lynx now use their reworked form instead of the old giant-review one. Flagged small changes: Axolotl King (one cape fleck, side view), Coal Piglet (ember block by the neck, one shorter crack), Sunpatch Lynx (one back spot). Crowned Slime fitted only by dropping crown gems: rejected. 19 ship forms stay over budget (Antler Moose, Kilncoil, Pine Bat, Starback Boar keep the old giant-review form). The 49 blocked forms have no exact merges and almost nothing hidden (51 of 57 keep 35–40 base parts plus 2–27 new): they need a per-species art decision or a higher ★5 part budget (all fit 55 with invisible steps; owner decision).
- Base check: 168/169 Base scenes equal the live base; Howl Wolf differs by a uniform 0.0023-stud shift (applied).
- Offline (`lune run tools/sim/run_specs.luau`): `--dom` PetBuilder, EvolutionArt, FinalInsignia, IceSilhouette, FollowSize, ExhibitSize, FiveStarForms 53/0 (FiveStarForms: 1,080 motion runs at 30 Hz, 0 problems, 11 excused); `--dom` 21 art specs + FairyMotion, GreatIce, Pets01/02, Soc02, Cnt02, Exhibit, PetSort, PetsPanel, Titles, TradeJournal, BestiaryCatchRules 191/2/13 skipped (Play-only), then LegendProfilesArt and OtterMartenArt 2/0 after they check the drawn scene at five stars (Aurora Leviathan's dorsal sail, Ripple Otter's one-bar cheek; five specs now do this); PetBuilder, PetAnim, PetAnimAudit, SeamLayout, FiveStarForms 80/2 (the two SeamLayout TRC-04-AC2 cases open on dev, next entry; none of their modules changed here). `node tools/rbx-check.mjs` PASS. Visual review of scene vs in-game renders (first 118): 118/118 without a medium or high defect (low: Sugar Glider fan edges, Stripefin sail edge, Bubble Jelly and Stripefin tips thinner). Renders and sheets: `C:/Noctivane/Sandbox/thaw-a-pet/fivestar-import/` (`index.md`, `pages/`, `sheets/`).
- Open: Studio visual check (owner). Drawn faces within 0.03 of another face stand 0.021–0.035 proud (z-fight guard), 14 parts move 0.05–0.074; 7 crowded layer pairs in 6 species could not keep their drawn order (list in `docs/PETBUILDER.md`); Sugar Glider's dark wing-fan edges stand 0.025 proud of the fans (drawn 0.002 proud). Base parts differ between the two offline DOMs by up to 0.24 studs (17 species, pre-existing). Hootlet's reshaped wings hinge 0.02 off the base hinge. Accepted motion findings: Acorn Squeak, Pinch Crab, Lava Crab pairing; Arctic Kit's reworked tail shard swings 0.64 of its size in the celebrate walk (limit 0.5): check in Studio. Art specs skip three procedural ★5 checks the imported scenes redraw (Geode Tortoise, Moon Rabbit, Jarling); Drillhorn's engraving moved to DrillBit1.

## 2026-12-15 | Studio suite failures on dev resolved

- Per-failure causes and fixes: `docs/qa/2026-12-15-dev-studio-suite.md` (Resolutions). None came from the reconcile; most were expectations left behind by the 2026-12-14 five-star forms and rev 211 guardians.
- Source changes: glow_newt slide ease 2.36 (`PetAnim`), Heartwood envelope reach 336 (`HeartwoodLayout`), QA silence that reaches the client (`Effects/SilentSession`, `init.server`, `init.client`); new `tests/Breath.luau` keeps the long specs under Studio's script timeout.
- Open: SeamLayout TRC-04-AC2 (narrow ice faces since `WORLD_SCALE` 1.5) needs an owner decision; Studio re-run of SalamanderArt, SkyKeepClear and the silent session from a fresh QA build.

## 2026-12-15 | Serving tree reconciled onto dev, receipt redelivery fixed

- `dev` now carries the 414 uncommitted edits of the old Studio serving tree `integration-10` (snapshot branch `archive/integration-10-wip`, 313e27d1). Conflict calls: owner-visible serving values kept for pet proportions, the Longsnout and Quarry Shrew snouts and the mint shell (they override dev silhouette commits on the hedgehog, Rollshell, Coal Piglet, Forge Golem Pup and two others; owner to review); serving reward queue, mastery promotion, `rushRecoveryStep`, seal motion test and rush tuning (TELL 0.9 → 0.6) merged with dev; SanctionWave from `fix/wave-poll-435` (60b4034b) plus the verify435 regression. The rest of `fix/wave-poll-435` (WaveWorker, WavePorts, admin WaveKind) is still unmerged; bans stay off.
- Receipt redelivery (`c7446572`): `PurchaseLogic.prune` only drops receipts past the 90-day retention; at 300 live receipts new receipts answer NotProcessedYet and product prompts close. Owner decision open: is that cap acceptable?
- Offline: reconcile 510 passed / 0 failed / 34 skipped (Play-only); receipts 125 passed plus a 120-seed property test with 0 duplicate grants.

## 2026-12-15 | New GitHub repository and branch model

The game now lives at `https://github.com/noctivanestudios/thaw-a-pet` (private) with `main`, `stage` and `dev` (rules: `AGENTS.md` "Git workflow"). All three start from one baseline commit with the tree of `integration/giants211` (`bbea92d2`), authored by `noctivanestudios`. QA images under `docs/qa` and `art/review/` (477 MB) were left out of Git.

Full pre-move history, every old branch and the uncommitted state of `integration-10` (414 entries, the serving Rojo tree) and `combined198` (141) are archived in `C:/Noctivane/Backups/thaw-a-pet/2026-12-15/` (`thaw-a-pet-all.bundle`, `<tree>.tracked.patch`, `<tree>.untracked.tgz`, `<tree>.HEAD`). Old commit hashes below refer to that bundle.

Open before new work: reconcile the serving tree `integration-10` (91 `src` files differ from this baseline, receipt fix `de529784` missing there) onto a `fix/` branch from `dev`; merge `fix/receipt-redelivery` (same-timestamp receipt redelivery, see below); decide on the 183 unmerged local branches (for example `fix/wave-poll-435`, `fix/exhibit-426`, `fix/late-curve-432`). Release work stays paused until the owner resumes it.

## 2026-12-14 | Howl Wolf pose and Moonveil Ray ★5

Howl Wolf now faces forward in both Blender forms. The game builder rotates the existing head assembly by 24° after construction so the muzzle, eyes, ears and cheek ruff retain their shape and spacing. The refreshed four-view card is under `Art/evo213/manual-rare/howl_wolf-small.png`.

Independent checks matched all 16 runtime head parts to the original model and sampled 4,800 follower poses offline. The neck and ruff stayed attached. Formatting, lint, types, 712 Luau compiles and the Rojo build passed. The serving Rojo source on port 34880 matches both updated modules. Studio was unavailable for a playtest.

Moonveil Ray ★5 has swept pectoral fins with crescent markings and a new diamond-tipped tail. The revised editable Blender scene replaces the previous ★5 candidate in the gallery. The base stays at version `2d8f78a4`. The revised 51 meshes and 612 triangles are documented in `Art/evo213/manual-upper/moonveil-r2/`. Consolidate meshes within each movement group to meet the 40-part limit before engine validation.

The earlier 169-pair report is a historical snapshot. The above two species have updated comparison renders and separate checks.

## 2026-12-14 | Standalone five-star Blender comparisons

Open [the local gallery](file:///C:/Noctivane/Sandbox/thaw-a-pet/giant-review/Blender/index.html). Each of 169 public species has a preserved Base scene and a separate FiveStar scene. Use the top shortcuts for the eight owner examples. The revised art uses individually placed cuboids. Existing original wedges may remain. Heartwood is outside this collection. The release goal is paused.

The independent review covered silhouette and expression at card size, four matching views, geometry and ten-direction visibility. The 338 .blend hashes matched the final inspection snapshot. All 1,521 referenced images were present. Review notes by species and four documented exceptions are in `Archive/2026-12-14/Art/evo213/final-validation/` under the game's sandbox. In particular, keep Dream Tapir's sparkle trail with its head. See [asset provenance](ASSET_LOG.md).

These are offline art candidates. Existing gameplay and five-star rendering are unchanged. Before runtime import consolidate the 52 scenes above 40 objects within their motion groups, retain pivots, verify variant palette handling, rig clearance, animation poses, UI views and mobile budgets in Studio. No game upload or Studio acceptance is implied.

## 2026-12-14 | Heartwood halo

Apply the delta from `f9e7a94c` on integration/giants211 after the five-star patch. The server creates an opaque light core for both views and a local glow for the summoned follower. No owner rules, bonuses, public assets or base pet models changed. [Geometry, lifecycle and remaining Studio checks](qa/2026-12-14-heartwood-halo.md). The owner rejected the five-star artwork below. Its historical checks do not establish visual acceptance. The larger release goal remains paused.

## 2026-12-14 | Art follow-up | Five-star shapes and motion

The general launch plan is still paused at R366. No new release acceptance or publication. This work covers the owner's sculpture and animation corrections.

- Branch `integration/giants211` in `Sandbox/thaw-a-pet/giants211`. Use just the delta after `bbd5be82` or `Archive/2026-12-14/Patches/ascended212.patch` after applying the earlier giants211 patch. Do not merge the initial snapshot. Narrow diffs went to combined198 and the running integration-10 Rojo source on port 34880. The serving checkout has its own earlier edits to the catalog, shell colours and seal motion. Keep those intact.
- [Asset log](ASSET_LOG.md) indexes the five silhouette libraries. The final form goes through anatomical detailing before recolour, sizing and exhibit fit. The regression checks dimensions independent of uniform scaling, display fit, palette on the body and eyes, the part limit and interaction flags. Scaleroll with a dark nose has 39 parts, the original cone version has 40. Both have symmetric spurs. The new name is Eye of NØ//13. The ID stays `veiled_eye`.
- The owner preview is static. When summoned, Heartwood has an anchored root, 14 animated joints and 141 rigid welds. All sculpture data and the definitions of the curves stay on the server until a summon. While visible, clients receive the model and the parameters for generic joint playback. Config and permissions stay server-side. The hair stays fixed for coverage. Outer wing fans, skirt, shoulders, elbows and hands now follow offset cycles. Repeated summons and removal, respawn, death, distance culling, delay, turn and wall probes run in `tools/sim/companion_lifecycle.luau`. The turn now follows a limited arc instead of cutting through the character. Simulated open-space clearance rose from 0.42 to at least 16.19 studs for the centre during the sampled reversals.
- [Gallery](../../giant-review/index.html) includes six views of Heartwood and 169 public pairs with search and comparison. The cropped PNGs are for art review. Use [Lineup](../../giant-review/Gallery/Lineup.png) to judge scale. The previews in [float-motion](../../Archive/2026-12-14/Art/float-motion/smooth.mp4), [fairies](../../Archive/2026-12-14/Art/float-motion/fairies.mp4) and [ascended-apex](../../Archive/2026-12-14/Art/ascended-apex/Wyvern-Kitsune.mp4) use offline sampled transforms. The three motion clips show the visible mesh without Roblox particles, surface engravings or network timing.
- Evidence under `Archive/2026-12-14/Art` includes `float-motion/README.md`, `ascended-apex/seat-sweep.log`, `heartwood212/final-arms.jpg`, `gallery212/manifest.csv` and `gallery212/scarab-ui/result.json`. Browser checks covered 1440×900, 390×844, 844×390 and 568×320. These are gallery checks only.

### Integration checks and limits

- The serving checkout passed 176 offline tests. PetBuilder ran 29 cases. IceSilhouette, EvolutionArt and FinalInsignia ran eight. PetAnim and PetAnimAudit ran 42, including 1,521 motion runs at 30 Hz. FairyMotion, PetFairyArt, EclipseOwlbearArt, PetMeta, Catalog, Flight, ExhibitSize and FollowSize ran 97. Long specs used disjoint groups of tests under the same Lune DOM with the project TestRunner. After the last two measurements on the lower five-star Scarab wings, the anatomy, insect sweep and appearance suites were repeated. No change to tolerances for part contact or motion.
- Restored fairy wing travel by clearing the leg and shoulder arcs, repaired both inner Kitsune brush contacts and seated the Scarab sails. Heavy dragon wings follow stride timing. Distant birds switch from fast bursts to a 1.25 Hz lift. Reduced Motion remains static on those joints. Puffin Scout's final stroke is subtle. The far tail of Nightveil Kitsune can be hidden in the front three-quarter camera. Check the alternate motion views before assessing separation.
- The private lifecycle test passed separately with 84 trace syncs. The 712-file build passed formatting, lint, analysis, compilation and Rojo build. All 22 changed source and test modules matched the Rojo API response. HeartwoodAvatar is under ServerScriptService. The working gallery reflects integration-10, including its pre-existing alternate snouts and mint shell.
- Studio MCP returned no attached instance. The earlier automatic approval review blocked launching a separate scratch Studio. For the next runtime check use one muted, Rojo-connected Studio session. Verify owner and observer streaming, dismissal, camera clearance during turns, wall clearance of the entire wingspan, engine lighting, five-star engravings and mobile frame cost. The active client animation receives a single 250 ms retry when references are delayed. No live session has validated that timing.

## 2026-12-14 | Revision 211 | Guardians and private companion

Owner-directed art and companion work only. General release work remains paused at the R366 checkpoint below. No changes to acceptance counts, no production actions and no Studio save.

- Branch `integration/giants211` in `Sandbox/thaw-a-pet/giants211`. Only the delta after snapshot `5512f9b3` belongs to this change. Do not merge the baseline snapshot. A binary patch is in `Sandbox/thaw-a-pet/Archive/2026-12-14/Patches/giants211.patch`.
- Applied narrow diffs to the combined198 checkout and to the running integration-10 Rojo source. Kept pre-existing menu, recipe and formation edits intact. On port 34880 all 64 changed Luau modules match the serving files. HeartwoodAvatar is under ServerScriptService/Server/Art. This checks Rojo, not a Studio client.
- [Design decisions](../design/DECISIONS.md) and [spec](../design/GAME_SPEC.md) record the 13 additions (#157-169), 52 existing Legendary+ pets, anchored five-star details and private Follow effect. The biome tier weights are unchanged. Pools that gained species now split those rolls among more pets. Check individual species availability during balancing.
- [Gallery](../../giant-review/index.html) includes five views of Heartwood and both forms of all 65 public high-rarity pets. The offline images omit live surface engravings and particles. Compare at physical scale using [the lineup](../../giant-review/Gallery/Lineup.png). Offline diagnostic files are in Archive/2026-12-14/QA/giant-review. Earlier Sandbox paths moved to the locations in Archive/2026-12-14/paths.csv.

### Verification and follow-up

- Heartwood's neutral arm check in Archive/2026-12-14/Art/avatar211-neutral found 148 connected parts, six intentional feather assemblies, no unintended hand, forearm or wing contact and 120 rigid motion steps. The private-companion lifecycle simulation passed summon, store, death, disable, leave, catch refresh and 48 trace synchronizations.
- Fixed eye and brow clearance, owlbear cheek placement, fairy headwear seams, Spore Dragon wing sweep and the Axolotl King engraving. Five optional Legendary decorations now skip absent anchors. Attached Abyss Lantern's lower teeth to its head rig. Peak measured wing penetration in the insect sweep dropped from 0.528 to 0.0080 studs on Sundial Mantis and 0.476 to 0.0106 on Auric Scarab against a 0.03 limit. Final motion sampling for the three pets passed 48 cases over 5,694 frames.
- The serving checkout's existing seal paddle animation exposed a centreline comet attached to the left rear flipper. Anchor all four pieces to the body. Both rear flippers now move independently. A new regression covers 0 and 5 stars even on a checkout with the older seal animation. Separate seal motion tests passed 48 cases over 5,694 frames.
- The isolated browser loaded 135 images, all five private portrait angles and both forms of 65 public pets. After fitting the viewer controls to short landscape screens, 131 titles fit at both 844 by 390 and 568 by 320.
- Offline integration-10 checks on the serving tree passed the 705-file compile, lint, formatting and Rojo build. Catalog, Album, PetMeta, EclipseOwlbearArt, FinalInsignia, PetFairyArt and FollowFormation had 69 passes. Four Album scenarios require Play. PetBuilder and IceSilhouette passed 33 of 33. PetAnimAudit and PetAnim passed all 38 tests after the seal fix on the serving tree. The focused anatomy and engraving suite passed 21 of 21 on the integration branch.
- Roblox Studio MCP reported no connected place. Automatic approval blocked launching a separate scratch Studio instance. For the next authorized Studio check use one muted, Rojo-connected session. Check folded wings and near-wall clearance on large followers, five-star inlays, inventory and player-scale previews, and private owner/non-owner delivery plus the summon and dismissal effect in a multiplayer session. Keep general release work paused.

## 2026-12-13 | Owner paused implementation after R366

**Paused at the owner's request.** This entry records the stopping point. Resume implementation only when the owner asks. No Studio run, sync, publishing or plan change accompanied this handoff.

**92 of 174 accepted, unchanged since the start of this session.** The [launch plan](../design/features.json) has 75 todo and 7 blocked (CAT-03, TRC-05, AUD-01, PSND-01, ANM-01, SHP-01, BST-07). Zero new sign-offs in 4 h 54 min. The work covered balance, reliability and QA. The owner wants completion of launch features prioritized over further polishing. Report new sign-offs, fixes and test results separately.

**Owner update | Revision 210.** Do not restore Active on top. Keep the existing manual sorts and builds. The earlier sorting discrepancy is resolved by scope. The pause remains in effect.

### Where the changes actually are

| Local checkout | State at pause |
| --- | --- |
| `C:/Noctivane/Sandbox/thaw-a-pet/combined198` | `integration/thaw-rojo` at `de529784` before this note. Includes the R366 report, queue and receipt rollback. Preserve unrelated working changes. |
| `C:/Noctivane/Projects/thaw-a-pet/.claude/worktrees/integration-10` | Last known serving tree, `fix/playtest-1212` at `3aaa05d3` plus local edits. Narrow patches through `bea4f4ef`. [R366](qa/release-366/README.md) matched 691/691 managed buffers on exit. On disk the receipt files still match `bea4f4ef` and WaveQueue is absent. The later fixes have **not** reached Rojo. |
| `Sandbox/thaw-a-pet/verify435` | `fix/wave-poll-435` at `60b4034b`. Worker and admin adapters in `f07bfa05`, independent repro in `c92f34af`, follow-up fix in `60b4034b`. An extra regression in `tests/SanctionWave.spec.luau` is uncommitted. Receipt fix `08683b77` already landed as `de529784`. Avoid applying it twice. |
| `Sandbox/thaw-a-pet/verify432` | `fix/late-curve-432` at `a6541410`. Experimental Grotto taper 0.42. Its final 30-run catch check was interrupted on pause. Keep the serving value 0.65 pending a decision. |

### Highest-priority unresolved risk | receipt replay

[Pre-fix reproduction](qa/2026-12-13-receipt-capacity.md) found 9/9 duplicates at 300 confirmed receipts after an unconfirmed save. The integration fix restores evictions on refusal, exception and stale confirmation and protects the incoming ID on ties. All 18 capacity cases and 52 focused tests passed in isolation. Independent QA also passed 12 suspended-save checks. These were offline fixtures.

**Same-timestamp edge case: fixed on `fix/receipt-redelivery`, awaiting merge and a Studio batch.** Receipts now leave only after the 90-day retention. A full ledger answers NotProcessedYet and closes product prompts ([follow-up](qa/2026-12-13-receipt-capacity.md#follow-up-15-december-2026-same-timestamp-redelivery-branch-fixreceipt-redelivery)). Original report: QA reported 3/3 duplicates with 300 settled IDs `old001` through `old300` sharing one timestamp. Accept active A, then B at the same timestamp, then redeliver A. B can evict A by lexical order and A pays again. B was tested as active, retired Starter and retired Charge. Staggered controls passed. Independent review stopped before determining whether this predated the fix. Preserve a failing regression first. Require replay to leave issued units and lifetime bought counts unchanged, including after reload. Retest the rollback matrix and pending grants before selective sync. No real transactions.

### What was measured

- **Catch and economy.** [R366 samples](qa/release-366/results.json) cover eight assisted solo catches across Forge, Grotto, Polar and Sanctum, 263 matching fill increments and 143 engine tests with no skips. Cinder Chick with Net 20 and Boots 31 needed 3.141 s contact normally and 1.952 s at 2.4x. [Baseline risks](qa/2026-12-13-progression-balance.md) and [gear comparison](qa/2026-12-13-late-gear-367d.md) describe the model. Serving candidate passed the 30-run chase check. Simulated median time to zone 8 was 9.45 h free and 8.56 h with Core Ice rewards. The 0.30 Grotto/Polar trial failed at 9.59 h against a 9.50 h limit. Long gaps between upgrades and the extreme exhibit storage cap remain concerns.
- **Guide and thaw.** [R362](qa/release-362/README.md) and R366 show the pointer hiding during contact and returning about 1.27 s after interruption. Both Birch fixtures had 61/61 drawable segments. [TRC-05 AC5 still fails](qa/2026-12-13-trc05-serving.md) with 431/1176 noisy mouse paths against 1153 required. Preserve full segment contact. Verify on desktop and touch before any sign-off.
- **Chases, events and animation.** [R364](qa/r361pairs/2026-12-13-r364-pairs.md) covered 547 moving decisions. [Latency replay](qa/r361pairs/2026-12-13-r364-lag.md) leaves two one-tick pauses to check at 350 ms. [R363](qa/release-363/README.md) verified one comet grant and wake recovery. [R365](qa/release-365/README.md) covered four real exhibits under a staged 24-model load and Low effects toggles. Full 16-player load, phone performance and controlled network checks remain open.
- **Moderation.** [Queue QA](qa/2026-12-13-wave-368e.md) covers missed notifications and restart recovery. The isolated worker fix scopes freshness to a batch and handles denied previews. Its replay reported zero outstanding observations and 24 focused tests passed with the uncommitted test. Independent recheck was interrupted. The earlier 787-pass, 28-skip run predates the last fixes. Both channels remain disabled. Admin UI, an approved appeal route and isolated platform validation are pending. Do not enable bans or change live settings.

### On explicit resumption

1. Read [progress](../design/PROGRESS.md), check working trees and run `node tools/game-plan.mjs status` and `node tools/game-plan.mjs next`. The CAT-03 note about a pending rerun predates R366. Retain its real-device and multiplayer requirements.
2. Address receipt replay first. Then pick a launch feature with verifiable remaining criteria. Parallelize independent checks in separate worktrees. Keep blocked items explicit and leave acceptance thresholds intact.
3. Run scoped tests and the game and admin checks on the combined changes. Verify the actual serving tree before applying only reviewed paths. Preserve the owner's edits and index. Use one GPT-6.3 Astra Studio operator, muted reusable scratch, no new place copies. Never target the owner's Play session. Record evidence before marking any feature done.

## 2026-12-13 | Parallel checks through daa9b6cb

92 of 174 signed. Serving received narrow source patches through d196abcc. Keep the operator's unrelated live Rojo edits and index intact. No new place copies. Scratch R363-R365 ended in Edit. Keep QA muted and one Studio operator.

- [R362](qa/release-362/README.md) first stroke retries after 1.25 seconds, hidden during an active touch. [R363](qa/release-363/README.md) 84 engine passes, one offline-only check, one Starfall grant, stable release after sleep. [Event lifecycle](qa/2026-12-13-event-418.md) includes a full bag, a failed release and the next winner.
- [R364](qa/r361pairs/2026-12-13-r364-pairs.md) eight chases and 547 moving decisions. Six elevated decisions account for all 38 close false flags. [Added lag](qa/r361pairs/2026-12-13-r364-lag.md) is a replay. Follow up at 350 ms on real devices. Preserve horizontal radius and vertical tolerance.
- [R365](qa/release-365/README.md) 93 checks and two rejoin skips. Real one-pen and staged 6-pen swaps. Later [cadence fixes](qa/2026-12-13-crowd-callbacks-411.md) verified offline. [Server list and timed operations](qa/2026-12-13-runtime-368e.md) exercised with isolated clocks and ports.
- [TRC-05](qa/2026-12-13-trc05-motion.md) remains blocked. Closing partially heated samples to lift the nominal pass rate would contradict full contact. Retain the recovery guide. The stack-only catch taper is live in local Rojo. Late-zone candidates are under test in isolated branches. No publishing, account or production changes.

## 2026-12-13 | Parallel verification through b6c1c11b

- The active Rojo checkout took code through 78f40358, with the dedicated movement delta preserving the separate crossing and recovery edits. Both forward applicability and reverse application were checked. Clean game/admin checks passed at 678/14 sources, 767 passed and 25 skipped. The working checkout built 686/14 with 765 passed and 23 skipped on its selected suites. These counts overlap.
- [Movement](qa/catch-350/2026-12-13-profile-experiment.md) passed the three isolated chase checks. Aggregate replays, live population, phone and latency coverage still govern CAT-03. [R360](qa/release-360/README.md) documents 42/43 engine assertions and the stale test expectation, desktop and phone follower swaps, all nine Spark grades and release safeguards. R361 subsequently re-ran QA.spec 5/5.
- [Role checks](qa/2026-12-13-rbac-offline.md) and [session delivery](qa/kick-397/session_delivery.luau) use local ports. The console needs a durable audit before spending its quota or committing. A disconnect request is bound to the job and profile load at preview and commit. The inbox consumes late requests, records refused for a stale session and leaves a rejoined player in place. The previous unauthenticated delayed ping path is gone. No live moderation calls. Wave scheduling and owner tuning workflows still lack integration.
- f3b0ef16 and be43ae88 guide the first interrupted thaw back to an unfinished sample after 1.25 seconds away from input and prefer a clear tap ring. Tests passed 85/85 in the isolated tree. b6c1c11b refreshes follower bounds after offscreen scaling and immediately throttles distant poses. Verify these changes on the next muted scratch sync. Keep the owner's separate Studio session untouched.

## 2026-12-13 | Parallel release verification through 0b92e2a5

92/174 signed. Revision 209 keeps the 10-second switch deadline. The mirror now polls every eight seconds. The upgrade examples in revision 208 reflect revision 200's prices and effects. No store configuration or live data was changed.

- [R356](qa/release-356/README.md) repeated CatchEngine 13/13 and Catch 56/56 in muted Mock. Two 16-state runs measured 1.026 and 1.049 ms median. All 9 sampled openings held still during the catch beat. See [Reedling](qa/release-356/r356reedling.jpg), [Wiggle Grub](qa/release-356/r356grub.jpg), [Inky Octopus](qa/release-356/r356ink.jpg), [Kilncoil](qa/release-356/r356flight.jpg) and [refreeze](qa/release-356/r356freeze.jpg). Assisted desktop movement does not cover the whole CAT-03 keyboard and phone matrix.
- [R357](qa/release-357/README.md) passed 71/71 in Studio. Four clipped portrait frames, actual desktop and phone simulation, 1,100 simulated crowd frames at the 45-remote cap and 36,000 non-inner draws were checked. The tested snapshot had 677 scripts. Eleven changed in parallel before Edit. The live 16-person and low-end phone timing checks remain open.
- [Bestiary](qa/bestiary-366/2026-12-13-bestiary-366.md), [heat](qa/overheat-368/2026-12-13-overheat.md) and [LiveOps](qa/ops-cross-367/2026-12-13-ops-cross-367.md) include 200-seed timing and Unicode coverage. 4,620 heat attempts had zero meter mismatches. The rates file is for this branch. The older serving checkout uses a different simulation and retains its own rates.
- [Suspicion and switches](qa/2026-12-13-safe-03-05-offline.md) cover delayed writes and missing acknowledgements. A fresh capped five-minute run scores 22/watch. A prior 30 plus that run reaches review. The full repeated-reference test used 6,812 bytes. Distinct references can still exceed 8 KiB.
- [Ledger checks](qa/anl-382/2026-12-13-ledger-readers.md) cover reversal index repair, no regrant, legacy nickname removal from reads, and UTF-8. Ordinary legacy readers still need 4,310 bytes for the minimum identified 6+6 case. Keep the storage gate open. Locked now checks latest ownership before and after taking locks, preserves cleared reviews and rejects rollbacks across recovery receipts.
- Rojo integration-10 received checked game, test and admin patches through 9c2b9cd1. R382 serving through 7ab91969 passed 715 offline tests with 23 skips and clean builds of 676 game and 14 admin files. Isolated 9c2b9cd1 passed 92 switch, recovery and trade checks plus both builds. Further simultaneous work on world, secrets, guide and rendering in the working tree is separate. Do not stage it with these changes. The next sync includes Locked.luau after 0b92e2a5 once Studio returns to Edit.

## 2026-12-13 | Release verification through 1b2c4277

92/174 signed off at revision 207. Game plan guard against ce91aaed and validation passed. The Rojo serving tree is integration-10. R369 verified the source patches through 1b2c4277 there, preserving all six existing CatchLogic edits (zone modifiers, rush recovery and zig trigger). The serving build compiled 669 files and the separate admin build compiled 14. Lune on serving passed 542 with 5 skips, including Encounter and Catch. The integration branch compiled 668 and passed 533 with 5 skips. The follow-up role and stale receipt fix e53fb9a5 awaits the next sync after Studio returns to Edit.

- [R353](qa/release-353/README.md) verified 130 Studio checks, nine skips. [R354](qa/release-354/README.md) traced a fresh profile in the same muted scratch session on 90ba9a29. Eight onboarding steps fired once each, Amber unlocked from earnings, Core and simulated receipt replay worked. The run used QA assistance. A paired TradeCompleted remains open. Both phases used isolated test data.
- [Item cases](reviews/2026-12-13-codex-tests-INV-02.md), [debit evidence](qa/2026-12-13-evidence-359.md) and [receipt proof](qa/2026-12-13-receipt-proof-360.md) cover freezing, audit durability and reversals. A verified drift dismissal recognizes existing units on next load. A single pending paid review is saved alongside the debit and retried. Live registration, real purchases and cross-place writes were excluded.
- [Steering](qa/catch-350/2026-12-13-steering.md) passed the separate 30-run paired gates. Full matrices and integrated Studio evidence still pending. [Trace analysis](qa/trace-365/2026-12-13-trace.md) proves the one-pass target conflicts with minimum local contact for the current hand. Preserve the owner's full coverage rule.
- [Shop](qa/shop-361/2026-12-13-shop.md), [operations](qa/ops-356/2026-12-13-ops-356.md), [journal](qa/journal-361/2026-12-13-journal-361.md), [analytics](qa/analytics-353/2026-12-13-analytics.md) and [followers](qa/follow-350/2026-12-13-follow.md) received isolated checks. [Ledger prototype](qa/journal-361/2026-12-13-ledger-candidate.md) is test-only. Current storage exceeds 4096 bytes for six prior hops per pet. A rollout must keep old readers compatible.
- Next integrate outstanding verified patches only when scratch QA releases the single Studio connection. Separate author changes are in progress in world, secrets and related tests. Preserve those changes in both trees. No extra place files or external writes.

## 2026-12-13 | Case review, recovery and ledger verification

92/174 signed off. At 44524b8d R349 passed both builds, 325 tests with 5 skips, plan guard and validation. Game changes synced by checked patches to the serving Rojo worktree. Admin has its own project. R339 replayed 20,160 capped wallet buckets, Node 102/102. See [R261](qa/release-261/README.md) for fixture restoration and inbox audit, [R262](qa/release-262/README.md) for 63/63 mock engine tests, six origins and 42 ledger transitions. The repeated run had no server errors and one unresolved asset-type warning, 203785492, absent in game source.

The console reviews evidence separately from applying corrections. See [SAFE-09](reviews/2026-12-13-codex-tests-SAFE-09.md) and [SAFE-10](reviews/2026-12-13-codex-tests-SAFE-10.md). Confirmed cases are keyed by primary player and case id. A normal compact ledger UUID stored in the plan replaces the proposed case-suffixed trade id to preserve the 320-byte provenance budget. No published writes or bans. Next verify the admin surfaces and the dev cross-server gates. Active parallel work on the serving branch includes unrelated game changes. Never reset it.

## 2026-12-13 | Security and staff workflows

92/174 signed off. See [R254](qa/release-254/README.md), [R255](qa/release-255/README.md), [R256](qa/release-256/README.md), [R257](qa/release-257/README.md) and [R258](qa/release-258/README.md). Profile v7, duplicate containment, staff commands and the revision-bound console writer have local coverage. At f0cacd0b both builds were clean and 295 selected tests passed with five skips. See the per-feature reviews for outstanding gates. Next are selective case recovery, scheduled enforcement on fake ports and cross-server checks. Production and account settings untouched.

## 2026-12-13 | Pet profiles, thaw and mixed inventories

92/174 signed off. [Evidence](qa/dec12-184/thaw/r220/README.md) covers live tracing of 18 ordinary shapes, both layers of the Coral shell, hidden background chips, and animation tests. New offline normal-color catalogue and cross-stage comparison at a5856ae0. No automatic close or steering experiment shipped. The first-loop metric reflects a full signed excursion while the controller penalizes fading net turn. Keep committed tells and flight frequency in further trials. Disabling the cover pull reduced Moon Maid to only 57 of 120 chases with a flight and still failed paths. R305 guard and validation passed, 174 features and zero warnings. No publishing.

## 2026-12-13 | 92 of 174 launch features verified

SCAR-06 includes paired and solo runs on mock profiles and a narrow reveal review. See [event evidence](qa/dec12-184/core/README.md). Both Edit buffers matched bfd45ec9. SRV-01 still requires real server capacity evidence. Continue with chase path failures and the remaining visual pairs. Do not ship the experimental abrupt steering from the chase worktree.

## 2026-12-13 | 91 of 174 launch features verified

[Core Ice](qa/dec12-184/core/README.md) now has two complete multiplayer events at 5c98213c. COR-02 and COR-03 include the dense layout correction, end-frame hold, HUD clearance and rested heater 1 versus eligible heater 12. Recheck Great Ice independently. 303a5350 addresses the pen spawn failure shown in R240. It needs fresh Play and a death cycle after Edit sync. No live settings were changed. SRV-01 still needs a configured 16-player dev place.

## 2026-12-13 | 89 of 174 launch features verified

OVH-04 and SKL-01 have evidence in [thaw](qa/dec12-184/thaw/r220/README.md) and [skills](qa/dec12-184/skills/README.md). At 983b3a2e three silent mock clients passed OverheatEngine 8/8, PetMetaEngine 12/12 and both Ice02 runs 10/10, without the previously seen 450 ms reward leaks. The Pets rapid-tap regression passed 20 phone and 10 desktop activations. No physical phone or controller run.

At 3d7553e4 the intermittent co-thaw failure points to CoThawEngine.spec line 292 when B expects another line while A has a lock. Seeds 966583309, 670360096, 772825375 on face 3. Recheck those cases with a third client. Keep the real shared line lock. The full pursuit check, Core Ice simultaneous progress and remaining visual gates are open. The comet impact has a measured 4.562 s duration, but docs/ASSET_LOG.md requires the owner's listening review before activation. The studio remains muted.

## 2026-12-13 | [First-thaw prompts, animal profiles and Studio checks](qa/dec12-184/thaw/r220/README.md)

Eight more species were revised. Two guide entries retired the old click text immediately. The tree stance fix, Amber Low and the 12-case heater matrix passed scripted Studio checks. Two suites leaked grants into temporary Studio profiles despite green assertions. Keep the owner place in Edit. Recheck those suites and the new OVH-04 negatives with three named, muted scratch clients. The proposed stun turn remains experimental.

## 2026-12-13 | [Shared beam, silent solo Play, catch timing and new profiles](qa/dec12-184/thaw/r216/README.md)

Rojo served 2b9c2e31 from Git. At 61341783, 110 solo Play cases passed on the existing silent QA fixture with mock profiles, including CatchEngine and the first guide. Keep the owner in Edit. Recheck visual placement on a physical phone and run SKL-01 with three muted clients. No signoff changes. Standard and continuous-contact sensitivities remain within the median pace target. Five pairs remain close on the 64 px cards. Recovering the same beam spot after a sync and clearing stale cues when another player bursts a layer are covered. Inspect flight and stun loops and the dodging Beluga gate.

## 2026-12-13 | [Seven pet profiles, exhibit ceiling, contact and trace diagnostics](qa/dec12-184/thaw/r215/README.md)

Studio Edit and the serving Rojo worktree match b4efb586. The 43% Album case now preserves a voucher at the cap. No species drops under one second of continuous contact in the max stack. Recheck the meter with real lag. Thirteen single-angle silhouette pairs remain at 0.80 or higher. No new signoffs. Keep temporary boosts out of permanent quotes. Pending gates include two first-pass checks, flyer paths, three-player SKL and physical phone checks. Stay on Git and Rojo. Preserve the owner's Edit place and keep tests muted.

## 2026-12-13 | [First trace hand and cover approaches](qa/dec12-184/thaw/r214/README.md)

Edit parity through 3227c418 on Rojo 34880. Test the slow trace hint, hand and touch dot on a real phone. Both stroke completion checks remain open. All 11 flyers passed frequency and gain in 2,640 paired chases with zero lost catches. Sixteen path checks remain red, especially Moon Maid circling the block. Do not lower the thresholds. Keep owner sessions in Edit and tests silent. SKL-01 needs three simultaneous players. No new signoff.

## 2026-12-13 | [Species profiles, combined progression and thaw cues](qa/dec12-184/thaw/r213/README.md)

Rojo matched 604 source scripts and buffers in Edit through 15120051. [Seal, walrus and crown](qa/dec12-184/thaw/r213/comparison.png) and [quills and horn curls](qa/dec12-184/thaw/r213/quills/comparison.png). [Prismquill](qa/dec12-184/thaw/r213/prism/paired.png) and [Princess Boris](qa/dec12-184/thaw/r213/boris/paired.png) brought all 12,090 pairs below 0.80. Check phone recognition and the five-star pale glint. The Net report now reads actual purchases. R205 at 39e10b81 replaces the earlier pacing trials. Four independent starting groups cleared the baseline and combined median windows. Existing Scar pets and partial discovery bonuses are affected. See the compatibility notes and seed 2141 regression.

The first thaw shows pending heat and gives separated missed tips the steady rim after release. Check relighting in Play. Two stroke gates remain red at reference pace. Keep full contact mandatory. CAT-05 still needs fewer loops and more valid flights. SKL-01 needs a silent three-player test. Keep the owner Rojo route in Edit. No extra place files. The plan remains at 87/174 verified.

## 2026-12-13 | [Kilncoil, cover chases and income from collections](qa/dec12-184/thaw/r212/README.md)

Rojo matched all 604 source scripts and drafts in owner Edit at 71099ade. Both owner places remained in Edit. [Kilncoil flight comparison](qa/dec12-184/thaw/r212/flight.png) and [matched Studio views](qa/dec12-184/thaw/r212/README.md#kilncoil-on-a-forge-ridge). The drawing adjustment cleared nine reference ridge replays. See the [independent review](reviews/2026-12-13-codex-tests-CAT-05.md). All 2,640 bot chases ended in catches. All 11 species gained ten studs or more at the median. CAT-05 still fails 7 flight frequency and 18 path repetition checks. Prioritize repeated turns and safe flight entry for the zone 7 and 8 flyers. Recheck a raised landing on the real map.

Two 200-seed cohorts place Sanctuary about 45 minutes earlier with persistent Bestiary bonuses alone on top of Core and merges. Both reduced star trials still missed Polar. Keep R204 rates. SKL-01 needs a silent server plus three players. Two QLT-02 and eight OverheatEngine checks need Play. No new feature signoffs beyond FTU-01.

## 2026-12-13 | [First two catches through Amber, pursuit and optional bonuses](qa/dec12-184/thaw/r211/README.md)

FTU-01 verified. On desktop the fresh mock followed with pet 1, earned 1.35/s from pet 2 and unlocked Amber through the prompt. All eight funnel events arrived once after reset. Two assisted routes met the first catch target, three missed. Do not use individual assisted runs to tune upgrade prices. Owner Edit matched 604/604 scripts and buffers at c1bba114. The 200-seed gate passed and all 96 Node tests passed. No production economy changes in this batch.

Continue SKL-01 with three players. CAT-05 still has 34 cover failures. The focus-distance probe in f667a216 shows that standing closer does not recover the required gap. Free profiles combining immediate album claims, all Core and merges reach Sanctuary at 387.4 minutes. Check reward overlap at Polar before considering further base-rate changes.

## 2026-12-13 | [Bestiary payouts and flight turns](qa/dec12-184/thaw/r210/README.md)

Rojo serves 33d6edac. All 104 targeted offline checks and 86 detached Studio checks passed. Repeated crossings now stop at two per identified span. The paired flight test still has 55 misses including 37 path checks. 7f2d17da measures combined free progression with biome claims at 394 minutes to Sanctuary versus 441 without, across 50 matched starts. Two trial adjustments were insufficient. Neither was applied.

## 2026-12-13 | [First ice, flight and collector peaks](qa/dec12-184/thaw/r209/README.md)

The first tap now uses the ice picker with sight, HUD and loading checks. Serving scripts include ae403a29. Detached probes passed with simulated ray hits, live touch and rendered alignment remain open. The 200-seed standard economy check passed after fixing the measurement cutoff. In the paired cover test all 2,640 chases ended in catches, but 66 flight and path checks still failed. Diagnose repeated turns in the ground paths before tuning flight further.

## 2026-12-13 | [Evolution with event rewards](qa/dec12-184/thaw/joint204.md)

29900fb8 and 1c6f14e3 reproduce Core timing, both payouts and the exact 14-hour cutoff. Standard ECO-03 and all 89 Node tests pass. Free acquisition of a Legendary or better, including Core grants, took a median of 352 minutes with local comets or 107 minutes chasing all available comets in solo play. No wallet or store filled in 1,200 free or all-pass runs. A separate forced 24x stress case with every Core reward and automatic merging filled the wallet at seed 1198. Keep the event tail and early Polar pacing open. These are offline measurements. The serving scripts remain at b78279bb.

## 2026-12-13 | [More distinct pets, chase regression and the first thaw](qa/dec12-184/thaw/followup204.md)

Through 3b3908d1 the 604 Rojo scripts match Studio Edit and drafts. Three more models changed. Four pairs out of 12,090 now reach 0.80 silhouette overlap. The first thaw hint uses confirmed-layer replay. Core and Great events now report zero participants when all contributors leave. Every cover chase finished, but flight frequency, gap and looping still miss targets. Next verify live multiplayer and real touch input before signing off.

## 2026-12-13 | [Revision 204](qa/dec12-184/thaw/rev204.md)

Through 4d518316 the connected Rojo Edit session matches all 604 scripts and drafts. Evolution now doubles base income per star. Three active earners can lose income on merge. The UI warns and omits copies in trade. The first thaw hand waits for the current layer and retires on local progress. The baseline economy check passed. Aggressive mergers still reach Polar 10 to 13 minutes early. Next compare observed merge rates and repeat the real first catch on desktop and touch. Detached Studio probes used no live player data.

## 2026-12-13 | Follow-up checks

At be1de16d all 604 scripts and 604 editor drafts matched Rojo. Three Polar tests and one stun test passed all 20 assertions on detached copies in Studio Edit. The [stun report](qa/dec12-184/thaw/r203/stun-steering.md) still fails the loop limits and the 30-seed Beluga dodge time check. The hit and avoidance thresholds now pass on all eight species. See the timing correction in [rev199](qa/dec12-184/thaw/rev199.md). Use an isolated muted session for the outstanding first two catches and menu guide through Amber. Preserve both existing Edit windows.

[Motion, skill visibility, reward isolation and shared comet results](qa/dec12-184/thaw/motion-economy.md). At ae77e1eb the owner Edit session matched all 604 Rojo scripts and 604 editor drafts before and after both Polar tests. All 13 assertions passed on detached copies. No Play session was started. All 720 simulated Beluga catches finished before the time limit. The timed movement change only starts after 25 s. The later movement audit supersedes the legacy animation warnings below. Keep the 40 revised silhouettes and Kilncoil. All ten economy windows passed. No change to trade values or comet odds. The high solo supply of Legendary pets is sensitive to deliberate pursuit of comets. Recheck with actual player data before rebalancing.

The phone caption evidence now covers all 19 active skills. Three-player Hearth, hardware checks and hosted play remain open. Keep CAT-05 and CAT-06 open while addressing flight gains and path loops. Do not use focused diagnostics as sign-off.

## 2026-12-13 | Forge and pet identity

[Forty before and after pairs](qa/dec12-184/thaw/r202/pairs.png) | [Kilncoil in Studio](qa/dec12-184/thaw/r202/portrait.jpg) | [Model evidence](qa/dec12-184/thaw/rev202.md) | [Catch pacing and VIP isolation](qa/dec12-184/thaw/rev203.md)

Git integration/thaw-rojo at 6a744d71 is synced to the owner Edit session. The 156th species is available from Obsidian Forge. Keep the 70 percent rule and existing Heartwood stamps. The standard and 5-star rigs now separate by proportions. The low-rate pass still has legacy warnings. Continue the launch work from design/features.json. Check the long flight and stun gates separately from ordinary chases. Three-player skills, device checks and external approval dependencies remain open.

## 2026-12-13 | Integrated checks

[Returning players and transitions](qa/dec12-184/thaw/rev201.md) records the original phone and desktop traces, a one-pass brittle fix, the corrected chase simulation clock, and the Bestiary heading cleanup. Owner Edit matched all 603 sources and drafts at db0fc83a. Repeated phone and desktop runs passed the panel transition and the 12 thaws. The temporary pet grant fixture now restores the client inventory too. Amber meter wording, input timing, flight and three-player checks remain open. Keep branch history in Git. Use one muted disposable QA place outside the project, never numbered place backups.

## 2026-12-13 | Catch guide and reported payouts

Work on `integration/thaw-rojo`. [Follower checks](qa/dec12-184/skills/README.md) cover Keen Nose, Hearth and isolated multiplayer fixtures. Only a successful chase retires the first chase hint. The guide keeps the first two catch identifiers, queues behind sliding reveal cards and explains both placements in one message when the first two rewards arrive together. An Edit hash check at ca83446c matched 603 sources and editor drafts.

8332a459 reports actual credited Coins for catches, Comets, helpers, Core Ice, Great Ice, achievements and album rewards. The first Wallet.add result remains the balance. The second is the amount credited. The wallet ceiling, withholding, receipt logic and eligibility rules are unchanged. Run `lune run tools/sim/wallet_credit.luau` for the 66 local accounting checks. The 493-test offline run passed with 40 skips. Do not sign off on Play or three-player interactions from those numbers.

## 2026-12-13 | R200 | Git and Rojo

[R200](qa/dec12-184/thaw/rev200.md) records the tool balance, sensitivity checks and remaining wait warnings. Gameplay at 1a7bc36b matched all 603 owner Edit scripts. Use Git branches for changes. The cloud test helper now removes its own temporary output on success and failure. Never treat a connected owner window as a muted QA client. Check high-power Birch in a muted isolated session when available. The flight timing experiment remains off the integrated branch because its gap checks failed.

## 2026-12-13 | Integrated Rojo sources

Work from local branch `integration/thaw-rojo`. The owner Edit session uses the existing Rojo server on port 34880 in `integration-10`. Synced gameplay at df55d076 with 603/603 scripts checked. Preserve subsequent changes on both sides. [R199](qa/dec12-184/thaw/rev199.md) covers the finger guide, Forge, wallet and pacing. Keep the open owner windows unchanged. Use a single reusable muted scratch place outside the repository when required. No publication or external changes.

## 2026-12-13 | Catch and shared ice

[Revision 198](qa/dec12-184/thaw/rev198.md) tracks Forge Net 20 timings, live changes to the net and the second-catch flow. Shared ice now counts substantial hands individually and forgets waiting credit on detach. Keep SKL-01, SOC-02 and COR-02 open for concurrent clients. Verify the first follower and trail framing on phone and desktop before signing FTU-01. No balance change to catch, no publish.

## 2026-12-13 | Birch crack visibility

Shatter shows the current layer with a single-press hint. Ordinary ice keeps its tracing rules. [Reproduction, verification and limitations](qa/dec12-184/thaw/rev197.md). Local only. Confirm the heater, prompt and block seed if blank ice persists outside Shatter.

## 2026-12-13 | Revision 196

Added four seeded cut profiles including the existing one, 14 zone outlines, a rare parasol and multiple opening seams. Six existing early Uncommon or Rare species are now Large. Event ice shows a reactor or a blossom. Start the fixed 5 or 10 minute window with the first positive melt and measure recent work every four seconds. The optional UI tour remains after capture two.

[Results, images, tests and open issues](qa/dec12-184/thaw/rev196.md). The branch and the preview with the concurrent distance textures both build. Combined Studio passed 21/21. Local only. Keep the other developer's changes to IceController, ThawShell and ThawRegions when integrating. The tested resolution is in the separate preview196 worktree. The other developer's inventory, pet filter, balance and meter changes were outside this snapshot.

Next verify joint traces on two real clients including late join, leave, payout and timer agreement. Decide separately how to treat minimal workers in the payment formula. Keep TRC-05 open for its remaining full timing and device gates. COR-02 and dependent COR-03 were reopened for the new event rules. No item received full release sign-off from this partial check.

## 2026-12-13 | Revision 195

The first catch explains Follow. The second explains income, then offers six skippable menu tips. Unavailable ice drops out of guidance. Abilities lead the pet detail panel. Nearby ice keeps its facets and biome colour. Trace completion requires all samples, branching cracks return and the three camera impacts increase in strength. Shatter has a separate press cue. No change to audio or publishing. [Results and screenshots](qa/dec12-184/thaw/rev195.md).

The revised acceptance checks reopened TRC-05, FTU-01 and OVH-04. Current launch count 87 of 174. Continue full trace checks, uninterrupted onboarding timing and the remaining device scenarios. Keep all test sessions muted and never test live thaws with overpowered heaters. Reload local Play for new scripts. No owner session was restarted.

## 2026-12-13 | Partial ice strokes

The new matte groove and rounded tip are in a9fbad81 and 3dec68c1. [Studio comparison, video path and coverage](qa/dec12-184/thaw/grooves.md). Restart Play for updated client modules. No owner window was restarted. The PetMetaEngine fixture now restores earned inventory, counters and records. SKL-01 still needs co-op distance and device evidence. CAT-05 has more valid flights over high ridges but the [cover smoke](qa/2026-12-12-encounters.md) still fails balance. No release status change.

## 2026-12-13 | Revision 194

R3 keeps a connected core over the pet until the confirmed final break. See the [muted replay](qa/dec12-184/thaw/rev194.md) for normal and Low geometry, measurements and gaps. Restart Play to load the updated modules. No owner session was restarted. [TRD-01 and TRD-02](qa/dec12-184/trades/README.md) passed on two local clients and mock recovery. 90 of 174 verified. Keep game instances muted. SOC-02 still needs natural timing, a live reduced-motion check and approved sound. Continue SKL-01 engine and mobile checks.

## 2026-12-13 | Revision 193

R3 now waits for a full seam before chipping. The snow breaks with the ice. The final split waits for server confirmation. [Two-layer Studio checks and limits](qa/dec12-184/thaw/rev193.md). FOL-01 now uses the corrected walking step for facing and checks clearance again after turning. Restart Play to pick up the new modules. The owner's Play was left running.

Keep QA muted. Next validation targets include a dense three-layer Core block on device and shared thaw in multiplayer. SOC-02 still needs multiplayer evidence. No change to the release completion count.

## 2026-12-13 | Revision 192

Keep test instances silent before launch. Use an isolated session. Restart Play to pick up the current Rojo modules. The owner's running client was left alone.

Expanded and centred Items | Style. Pets, Synergies and Builds share a frame. The hint on earned cards reserves space while hidden. Tracing now exposes the pet through a peeling shell. Width stays stable through camera entry and ordinary strokes must heat both tips. Chase movement starts after 0.50 s with partial ticks accounted for. [Evidence and follow-up](qa/dec12-184/thaw/rev192.md). The full catch balance gate remains open. Check flight and stun paths separately before certifying chase balance.

## 2026-12-12 / Frost and release | revision 191

**Keep every test instance silent from launch until further notice.** Use an isolated pre-muted place with a runtime guard. Preserve the project's real audio, main Studio session and OS settings.

R3 now follows the player's cut through heating, a blue groove, a little peeling edge on layer changes and the final release. The replicated crack still controls the last burst. No changes to sound, trace math, server rules or rewards. [Design and behavior](notes/THAW-ASMR-190.md) | [Before and after, checks and limitations](qa/dec12-184/thaw/README.md). Format, types, lint, 583 compiled files and Rojo build passed. Offline 101 passed, 4 Play skips. Studio solo covered both solo skips and passed 25 checks. Two multi-client tests remain open.

Next, compare repeated traces on physical touch hardware and check a helper clearing a branch in a shared block. The recorded shots show the visual sequence. Repeated player preference remains unmeasured.

## 2026-12-12 / Next thaw | revision 190

**Temporary owner instruction. Keep every test instance silent from launch until further notice.** Silence the disposable test session before starting Play, including new sound sources. Preserve project sound settings, user preferences, the main Studio session and OS volume. Do not start an audible test if the mute cannot be isolated. [Current scratch check](qa/dec12-184/zones/r12-mute.json) found zero audible sources out of 129.

A running pet no longer blocks a new trace. A successful new chase alone sends the old pet to personal ice. Catches during a trace queue in grant order. Rojo builds set Workspace.StreamingEnabled per section 10. [Play results](qa/dec12-184/zones/README.md) include a real client entry, rapid focus changes, the full-collection refusal, preserving the same prize across a handoff, and a 13/13 CatchEngine rerun after fixing streaming. [Tactile thaw study](notes/THAW-ASMR-190.md) is a proposal. Existing tracing, audio and rates stay unchanged. A useful next check is a blind comparison on Birch Small before expanding the visual treatment. Keep CAT-03 open for the chase matrix, touch and multiplayer checks.

## 2026-12-12 / WLD-02 and WLD-03

[Zone review](qa/dec12-184/zones/README.md) covers the eight identified frozen areas, sampled bounds, scene contacts, revised Forge surface and the Polar reverse-crest regression. Static checks passed on 95794691. Repeat the gate visual review after adjusting thin branches. Track the crater seam separately. SCAR-02 needs ZON-09. Revision 188 records the owner's existing build 64 direction for the hidden lantern.

## 2026-12-12 / HD 1080, pet facts and sleep

[QA evidence](qa/dec12-184/README.md#pets-and-the-hd-1080-simulator--revision-187) covers the Studio simulator scaling issue, three-column inventory, size labels, delayed pen hint, Shop, closed eyes and 40-55 s idle threshold. Play at 7a53aac9 confirmed the Common filter at 320 by 640 and the Low FX sleep and wake transitions. The reduced-motion path has automated coverage. Profile upgrades include real v5 inputs. Remaining release gates include multiplayer and low-end performance.

## 2026-12-12 / Flight approach

- [CAT-05 smoke](qa/2026-12-12-encounters.md#cat-05--approach-and-measurement-follow-up) after height, run-up and timing fixes. 44/44 focused tests passed. Flight in 49/200 chases. Confirm usable cover on live routes and Manta's return time before expanding the sample. CAT-03 through CAT-05 still gate BST-09.

## 2026-12-12 / Bestiary catalog and art

- [BST-09 evidence](qa/dec12-184/README.md) covers the four fairies, the one-time title and updated grouped toast. Still gated by CAT-05. [Flight fairness](qa/2026-12-12-encounters.md) now has fixed-order contention tests. Verify in multiplayer and resolve single-runner flight frequency and gain.

- BST-00 through BST-06 closed. [Evidence](qa/dec12-184/README.md) includes 104 desktop and phone card states, [art comparisons](qa/dec12-184/gallery/accepted/framed/before-after.png), simulation results and attachment checks. New notes in BESTIARY-148 A through E record remaining silhouette issues. Keep the 10 Hz eye highlight jump on Glintfox in view.
- The current catalog has 155 live entries and one retired recipe. Eight origins appear below the matching dex entries after discovery. Follow up with natural inner-field spawns for BST-08.

## 2026-12-12 / Weather, HUD and place settings

- [QA notes and evidence](qa/dec12-184/README.md) cover both storm strengths, clear visibility, 60-stud zoom, frozen guide icon, larger rail glyphs and the hub walk. The rod is safe. Field strikes check the warned character again on the server.
- 850d9877 fixes PrioritizeLightingQuality in fresh builds. The new mock at 162f970f returned Soft and quality true at startup. SOC-02 passed 14/14 solo engine cases and awaits two clients and audio. The temporary qa6b65unified Play was left alone on input and may have a fixed camera until Play stops.
- 6b65bd70 explicitly selects TextChatService in default.project.json. Verify fresh built places, since replacing scripts in an older Play session leaves legacy chat active. No Studio changes were made to the owner's main place. A running Rojo server may need restarting to see new root services.
- WLD-01 remains open for the full-Hub audit and walk. FOL-05 needs live interaction and gamepad checks. Align AC2 with the revision 152 toggle before signoff. Keep paid trade and multiplayer validation in a disposable mock.

## 2026-12-12 / Shop, items and night spawns

- Removed Coins packs from the shop. Verified the bottom of the list at desktop and phone sizes. Nine active placeholder IDs still block SHP-01. Preserve legacy receipt routing.
- ZON-04 verified against the actual six night and two Aurora species. No spawn changes. [Studio and local evidence](qa/dec12-184/README.md).
- VOU-01–04 and INV-01 remain open. 25 solo engine checks passed. Recheck paid trade recovery, account-bound items and caps on two clients with the new explicit participant IDs. Use only a disposable local mock.
- WLD-01 phone preview and gate revisions are recorded above.

## 2026-12-12 / Release integration
- WTH-02 closed with six criteria. Fresh profile weather retest passed 8/8 with c298aedb. Verified all four fairy rigs in flight, narrower Courier stance and higher desktop HUD on fb6b9a52. Cadence change 744592be has offline coverage. [Results and animation baseline](qa/dec12-184/README.md). ANM-01 remains open for the low-end run. Use only focused windows and close disposable editors after each run.
- CNT-02, HDL-02 and EVO-01 verified in the local mock place. Screens, measured limits and remaining visual review notes in [dec12-184](qa/dec12-184/README.md).
- Profile v6 keeps earned items separate from paid vouchers. Trade journal now carries paid stacks. Drain older servers before any rollout. Products remain unconfigured. Independent review prompted escrow and recovery fixes. Two clients passed 87/87. Recheck startup feedback for recovered grants.
- Items, the embedded Bestiary and sleep letters verified. See [narrow screens, wake and two-client evidence](qa/dec12-184/README.md).

## 2026-12-12 / Heartwood crown

World v81, spec rev 183. [Eight matched views and Studio evidence](qa/heartwood80/README.md). All four shafts have exposed origins and their own warm light. The zone light budget is now nine. A second sapling may draw on 27 of the 70 reserved parts. Studio adds a 16-part fir. Preserve the v79 wall crossings and compare full Edit and Play signatures on future rebuilds. SCAR-05 remains open for its full acceptance checks.

## 2026-12-12 / Card and trade changes, Princess Boris, crater

ALB-03 and FAIRY-02 verified in [card182](qa/card182/README.md). Open an entry for the full card. The wishlist was removed, including its remote. Earlier profile values stay inert. Princess Boris is #155 in the Forge. First contact on the brown crater bank starts the same warning and burn as the pool. Follow [repeat catches](../design/REPEAT_CATCHES.md) for the agreed evolution rules. CNT-02 still needs frozen look review before EVO-01. INV-01 still needs the voucher and inventory cutover. No production changes.

## 2026-12-12 / Heartwood crossings and personal records

World v79 on fix/playtest-1212. [Edit + Play, all four crossings](qa/heartwood79/README.md). After a world change sync Rojo, back up the local bake, run tools/studio/rebuild-edit-world.luau in strict mode and compare the full Edit and Play signatures. Build version alone is insufficient. No publish.

Rev 181 adds optional personal catch records separate from album discovery. Old profiles start without inferred catches. Trades and fusions never add catches. Great Ice continues to use the Heartwood stamp. See design/DECISIONS.md.

**Rev 180** - 65/169 on fix/playtest-1212 in integration-10. Closed [TRC-05](qa/thaw180/REPORT.md) and [OVH-01](qa/overheat180/REPORT.md). On desktop and phone, controls returned with the first Custom camera frame. All 45 thaw medians passed, 4,620 overheat attempts agreed at each report. Block release used to end the full meter flash after one frame. Two Play runs now show 26 and 25 frames. New refrozen owner, expiry and analytics coverage. Two local mock players passed OverheatEngine 7/7 twice without skips. Studio stopped and restored. Format, lint, types, 549 compiles and Rojo passed. No publish.

Next plan item CNT-02 needs a matched Starfall and Crystal comparison on desktop and phone across the five presentation contexts. OVH-04 needs a fresh tier 7 matrix on both devices. OVH-05 has new two-player evidence but depends on OVH-02 and ZON-07. Keep CAT-03 blocked pending the flight and pursuit gates. Watch 15 s JoinCover timeouts on slower solo starts, asset 203785492 and missing ConfigService keys. The five offline world warnings are separate from any Codex UI diagnostics. See [Heartwood limits](qa/HEARTWOOD-77-2026-12-12.md).

**Earlier rev 180** - 63/169 on fix/playtest-1212 in integration-10. [Two clients, loading cover and titles](qa/multi180/README.md) covers ZON-10, JOIN-01, RAR-01, JUI-01 and TTL-01. The cover now times the lift independently of frame hitches. Same-ID reload tested in a mock store. Studio rejoin assigned a different ID. Check a real reconnect and chat rendering before release. [Economy](qa/multi180/economy.md) passed 200 seeds per profile after simulator corrections. Watch Core Ice and zone 7 pacing. AchievementsEngine fixed at level 4. Earned Rush vouchers are staged for v6 only. Live code stays on v5 with immediate grants pending Items, migration and fulfilment. No publish.

**Earlier rev 180** - [Bestiary and Heartwood gate](qa/book180/README.md), [talents and huddles](qa/tal179/README.md), [activity multiplier](qa/active178/README.md), [zone 8](qa/scar178/README.md) and [catalogue](qa/cnt01-178/CNT-01-AC2.md) closed. Latest Flight engine run 25 passed plus one offline-only test. Capture balance gates and rev 169 item delivery remain open.

**Latest visual pass** - [Heartwood v77, matched Studio views](qa/HEARTWOOD-77-2026-12-12.md). FOL-04 closed with [measurements](qa/FOL-04-178.md). CAT-03 blocked on balance, see [paired runs](qa/2026-12-12-encounters.md).

**Earlier encounter checkpoint** - [Wild encounters, Studio results and remaining balance work](qa/2026-12-12-encounters.md). Continue on fix/playtest-1212 in integration-10. Through ef8938c, CAT-03 in progress, wild rushes, family rest behavior and camera settling implemented. Studio stopped and restored. Next reproduce the flight and path failures with the shared encounter logic in the simulator. Run the full chase gates and the multiplayer checks before closing. No publish.

**Earlier checkpoint** - [Revision 177 and screenshots](qa/LAUNCH-177-2026-12-12.md). Continue on fix/playtest-1212 in integration-10. The server now owns three hearts per life. The HUD appears on damage and clears on full recovery. Also integrated pet sorting, fairy roles and visual join fixes through 5f8fadc. Studio passed 50 targeted tests and was restored. Next check CAT-03 and the remaining launch tasks in the report. Check physical touch and multiplayer separately. No publish.

**Earlier checkpoint** — [Heartwood v76, fairy silhouettes, wing motion, Aurora trails and launch scope](qa/HEARTWOOD-FAIRIES-2026-12-12.md). Check the full catch reveal and follower fades in the next client playtest.

**Earlier checkpoint** — [v74 and two-client QA](qa/RESUME-2026-12-12.md). The two Heartwood regressions are resolved in v76.

**2026-12-12** — [Integration playtest, Studio captures, animation preview and remaining release checks](qa/PLAYTEST-2026-12-12.md). Continue on fix/playtest-1212 in integration-10. B71 remains open.

Updated 2026-12-04 (thaw reach and visible character, spec rev 27/30; smarter runners, spec rev 25; thaw rework, spec rev 24). Read `design/PROGRESS.md` first, then this file.

**Earlier (2026-12-10): start with `docs/notes/COORDINATOR-HANDOFF-2026-12-10.md`** — goal (close features: run the B71 closing batch), paused branches, open owner questions.

**Earlier (2026-12-05 late night): `docs/notes/COORDINATOR-HANDOFF-2026-12-05.md`** — the
build round state, agents and branches in flight, owner requests and the next steps.

## Spec rev 87: no Keen nose pin, no star badge in the world (2026-12-05, offline, Studio check pending)

Owner, on a phone screenshot: "What is this thing? Remove it. And why do you show the pet's evolution
number next to its name? I didn't ask for that." Branch `worktree-agent-ad105bb011df27878`, offline
agent, no Studio.

- Keen nose: the iteration 3 screen pin is deleted (956bc2d), with the code only it used
  (`HudController.keepOut`, `FollowerController.labelBoxes`). The mark is the pulsing pink outline on
  the block, owner only, hidden in Thaw focus, steady on Low effects. No marker was added.
- Stars: no badge over follower name tags, none on exhibit pedestals and no "N stars" in the pen's
  focus card (cb612cc). Stars stay in the Pets panel (card badge, detail chip, Evolve, its confirm and
  "Evolved!" status) and in the trade window's cells.
- Spec: GAME_SPEC revision 87, §3 Variants, §8 Skill visuals; CNT-02 and AC1, SKL-01-AC5 and AC7;
  `design/DECISIONS.md` "spec revision 87"; `docs/notes/PET-META.md` "Spec rev 87" and its phone
  checklist (steps 1-4 and 7); `docs/notes/CNT-02.md`; `docs/LESSONS.md`.
- Verified offline: merge gate on cb612cc (a worktree copy of `Sandbox/thaw-a-pet/merge-gate.sh`): rbx-check PASS (0 errors, 0 warnings), plan validate ok (86 features), trace_sim PASS, catch_sim --runs 30 PASSED, economy_sim PASSED, economy_model 24/0; the DOM spec set 625 passed, 37 failed, 93 skipped, the same 37 as `dom-baseline-625f26a.txt` (the CNT-02-AC1 build test was renamed and fails on the same offline assertion, no ParticleEmitter in Lune's DOM; log `C:/Noctivane/Sandbox/thaw-a-pet/dom-rev87.txt`). `grep` of `src`: no `KeenNosePin`, `worldStars` or `surfaceStars`.
- Open: the Studio steps (PET-META phone checklist 1-4 and 7; CNT-02 Studio step 2). Owner's call: whether the Keen nose outline alone reads at range
  (Highlight is Occluded, so nothing shows behind a hill, and at 90-200 studs it is a few px), and the
  §3 "aura from ★3", never built, which would show evolution in the world.

## CAT-03 smarter runners: Studio gate (2026-12-05, 6 of 8 ACs proven)

AC3 media (keyboard chases, phone preset 667x375, zones 1 and 2 at the expected gear):

- `C:/Noctivane/Sandbox/thaw-a-pet/cat03-final-2026-12-05/cat03_ac3_birch_phone667x375_keyboard.mp4`
- `C:/Noctivane/Sandbox/thaw-a-pet/cat03-final-2026-12-05/cat03_ac3_amber_phone667x375_keyboard.mp4`
- Raw numbers: `cat03-final-2026-12-05/evidence-raw.txt`, `cat03-ice08-close-2026-12-05/evidence.txt`, `cat03-ice08-2026-12-05/cat03_chases_phone667x375.mp4`

| Zone, runner | Phone median | Desktop median | Target |
|---|---|---|---|
| Birch, runner | 3.00 s | 2.98 s | 3.00 s |
| Birch, jumper | 2.93 s | 2.97 s | 3.00 s |
| Amber, runner | 4.60 s | 4.65 s | 3.90 s |
| Amber, jumper | 4.08 s | 3.82 s | 3.90 s |
| Amber, trickster | 4.20 s | 4.22 s | 4.23 s |

Times are median seconds in range. No stop-go: in 2,023 windows of 0.1 s, no running pet slowed for more than 0.12 s. Across 53 more chases at zone gear in 3 zones, medians fell between -2 % and +21 % of target. Dig and vault never dropped below 47 % of top speed. Runners' feet sank at most 0.001 studs into drifts.

Still open:

- **AC4:** replication focus. Streaming is on, but nothing streamed out within 50 s at 3,185 studs, so the focus is unproven live.
- **AC8:** under 25 ± 150 ms jitter, the drawn pet counted as in range 1.1 s late on one pet. The real pet missed 0 times. Not yet confirmed.

Round 2 (offline, 2026-12-05; `docs/reviews/2026-12-05-cat03-ice08-gate.md` round 2): AC4 now goes through `Systems/Focus` (unit `Focus.spec`, engine test in `CatchEngine.spec`); AC8 was real on the client (own runner drawn 0.4-0.7 s late under jitter) and is fixed by drawing it within the look-back (`CatchLag.spec`, `catch_sim --lag`); QA `catchNear` no longer places through walls; Codex P2 fixed (the zone-wide re-freeze search could stand a block on a drift crest; base rechecked as it stands). Next: the round 2 Studio checklist in that review (runTests `CatchEngine`, the AC8 drawn-pet log).

## CAT-02 phone catching, AC1 data (Studio 2026-12-05, owner decision AC2 pending)

The playtest used an iPhone 7 preset (667x375 landscape) with touch emulation. Movement came from a client probe calling `Humanoid:Move`, because the MCP tools cannot drag the thumbstick. The profile was Boots 0 and Net 0 in Birch. Times are from release to catch.

| Rarity | Chases | Median | Time in range | Target |
|---|---|---|---|---|
| Common | 6 | 5.1 s | 3.0 s | 2–4 s |
| Rare | 6 | 10.0 s | — | 6–10 s |
| Epic | 3 | 11.7 s | — | 8–12 s |

- All 23 chases ended in a catch.
- FPS: median 60, 5th percentile 55, at quality level 1 on a desktop GPU.
- No camera fights; the pet was on screen in at least 89 % of frames.
- The ring is 150x46 px and readable.
- Evidence: `CAT-02-AC1=PASS 23/23 chases, medians inside the target bands +-50 %`. Media: `C:/Noctivane/Sandbox/thaw-a-pet/cat02-2026-12-05/`.

Owner decisions for AC2, go or no-go:
1. **Feel.** Once the net reaches the pet, it never gets away from a close chaser: in every chase, time in range equalled the ring time, and no trick fired. Rare and Epic chases become 8–10 s of standing close, which risks a "chore" verdict.
   - Option a: tricks trigger more often in range.
   - Option b: the ring drains on pet jukes.
   - Option c: shorter rings.
2. **Spec conflict.** AC2's "kept" bar is a 1–2 s Common catch, but since rev 51 the ring alone needs 3.0 s. Either the bar or the ring time has to change.
- Minor issues:
  - QA `reset` keeps the old walk speed until respawn;
  - the ring bar covers the name tag when the pet is under the player.

## START HERE (2026-12-04 night): `docs/notes/COORDINATOR-HANDOFF-2026-12-04.md`

Every owner request of the session, agent branches, the Studio queue, hooks, pending owner decisions, and
the coordinator rules that stop the shell from dying again (section 0: no small agent resumes). Commit it
first: the shell died before it could be committed.

## P0: OWNER TOP PRIORITY (2026-12-04 late), read before anything else

Source, verbatim: `design/owner-input/2026-12-04-thaw-p0.md`. It outranks the rest of the plan until the
owner confirms it in play. Summary:
1. The thaw face is the side the player approaches from (today one fixed face; the camera swings to it).
2. The pet in the ice must not shrink as the player walks up (far LOD tier vs near model).
3. Twice as many thaw lines in every case; no rule may undo the doubling.
4. Line width = how long the beam must stay on one spot to close it; wider takes longer.
5. Width shrinks with upgrades (keep the beam-width row, new text and effect), synergies and pet abilities.
6. A closed line must not keep a burning white piece.
7. Heat only exactly under the beam: no thawing that runs ahead to a cursor held a few pixels away, no
   hold-still auto-advance. Owner: "ти так і не змінив механіку розморозки" (it was not changed yet).
8. Aurora rework; 9. continue the plan; 10. Codex audits (two running, 2026-12-04).
Items 1-7 land in spec rev 69 with the earlier rev 69 decisions (layered ice, zone toughness, rarity seams,
easy ice for strong players): `C:/Noctivane/Sandbox/thaw-a-pet/session-2026-12-04/COORDINATOR-HANDOFF.md`.
Rev 69 WIP lives uncommitted in worktree `.claude/worktrees/agent-a5981b359d149b7b2`.

## TRC-02 Thaw rev 69: melt only under the beam (2026-12-04, offline done, Studio next)

- Goal: owner P0 items 1 and 3-7 (`design/owner-input/2026-12-04-thaw-p0.md`). Branch
  `worktree-agent-a5981b359d149b7b2`:
  - e748b97: code.
  - 162d33c: spec.
  - e9da1b6 and c478b85: merges of main (with the ZON-04 hook).
  - 90204c7: paid purchase cracks and the A6 engine test.
  - a8d37d4: Sfx skips unverified ids.
  - Then the docs commit.
  Not merged to main, not pushed. Item 2 (pet shrink in the ice) and item 8 (Aurora) belong to other
  agents; their files were not touched.
- Spec: revision 69 (reserved). Revisions 70-72 and 79 reached main first, so `features.json` is 80. Plan:
  TRC-02 (todo) replaces TRC-01's model; notes on ICE-02, TRC-01, UPG-01, ARC-01, ICE-03, ICE-07,
  ZON-05/07/09 and COR-01.
- Mechanic: the beam melts only the samples under its spot while it touches a drawn line.
  - Contact: half-thickness + 2 px x zone factor; lines at least 8 px; 0.2 s warm-up.
  - Width = seconds per spot, narrowed by Beam Width, Wide Beam (1/1.4) and the lineWidth kit.
  - Twice the lines, MIN_SEAM 1.0, layers on the trace face.
  - The trace face is the side face nearest the player, kept by the server.
  - The server replays the beam samples within a 1 s bank.
- Code:
  - `Config/Trace`.
  - `Logic/TraceLogic`: state, sample, replay, samplesOk, snapshot, contact.
  - `Logic/IceLogic`: shape, layout, thaw, thawFromAttributes.
  - `Logic/FocusFrame`: pickFace, faceAllowed.
  - `Logic/ThawAssist`: lineWidth, ease.
  - `Systems/Ice`: onBegin, onUpdate, sendSync, bank.
  - `Controllers/BeamController`: samples, outbox, traceSync replay, per-sample paint, BeamQA `paint` and `probe`.
  - `Config/Modifiers`: `wideBeam.width` and `kit.*`.
  - `tests/TraceHand` (honest-hand helper).
  - Also: the Field Notes hook. `Systems/Ice` fillBiome rolls through `SpeciesConditions.apply` (ZON-04).
    No rev 69 event needs a note (no note counts layers or faces), so there is no `Notes.record` call.
  - Coordinator items:
    - `Ice.crack` with `bound` (the Thaw Charge path) sets `prize.paid`, so Notes can skip bought
      cracks (R28). The Thaw Charge use path does not exist yet (`CHARGE_READY` false).
    - `Effects/Sfx` plays no SoundBank entry with `verified ~= true`. The three thaw sounds are
      verified.
- Evidence: offline in `docs/notes/TRACE-REWORK.md` "Revision 69" and DECISIONS "spec revision 69".
  - trace_sim --check passes every gate at plain, boosts and cap (300 blocks).
  - economy_sim --check passes.
  - rbx-check passes.
  - Specs: the thaw specs pass; the rest of the offline suite matches main.
- Open:
  - The Studio checklist in TRACE-REWORK (engine tests, real mouse and touch offsets, four-side
    approach, layers, closed lines, phone, visual verdicts by an opus/high subagent).
  - Narrow side faces give the shortest seam 21 px on a phone (floor 20; open option: a per-face
    layout).
  - Chaos melts 39-51 % of a block's samples in 30 s without completing any.
  - R12/R29/R31/R34 are to be re-specified against lines and layers when built.
  - ICE-07-AC1's times are to be re-measured.

## FOL-02, ICE-05, FTU-01 (2026-12-04, done in the plan: b00ef61)

- State at the end of the Studio pass: main 111e40d holds every committed change (a5b59f7 FOL-02 engine-test fix, 8b17439 FTUE toast fix, 111e40d sim column (f)). Uncommitted in the worktree: `FtueController.CHIP_GAP` = 12 (the chip sat 6 px under the Coins pill on the A06; owner gap rule), `design/PROGRESS.md`, `docs/HANDOFF.md`, `docs/LESSONS.md`. Bash failed mid-session because the hooks' env file outgrew the Windows command line, so the coordinator commits, merges, runs rbx-check and the specs, and runs `game-plan done` (FOL-02, then start/done ICE-05 and FTU-01) after the restart.
- Studio evidence (main 111e40d): suite twice in one Play session, 493/0/1 each (skip: Products SHP-01-AC2, release blocker). FOL-02 rows on A06 and desktop: 8 shots, judged. ICE-05: desktop first beam 15.5 s, first pet 22.9 s; A06 15.0 / 30.0 s; no modal in 60 s. These were automated walks plus BeamQA traces. FTU-01 on a fresh profile, both devices: chip 1, the trail to block 2, chip 2, pet 2 on slot 1 (pen camera), no trail, hand or glow for 10 s after chip 2. Heat Gun: 116.3 s desktop, 134.9 s A06; the sim's current-build column says 59 s (DECISIONS "Current build line"). Images: Claude tool-results of session f197dd91 (paths in the final report). They are outside the repo, so evidence uses `ref=none`.
- Open:
  - CHIP_GAP is not yet seen in Studio. Check it on the A06: the chip top should be 12 px under the Coins pill bottom (pill bottom 52 px).
  - Pen income billboards (e.g. a Rare "Hootlet") are large on the phone and sit under the left rail (EXH area, not these features).
  - The phone Upgrades rows' secondary text looks under 18 px, and the price buttons may be under 48 px. The reviewer estimated this from captures; it was not measured, and it applies to every row.
  - Chip 1 wraps "another!" alone on the A06.
  - Real game pace to the Heat Gun is about 2x the sim's current build (walking between blocks).
  - The suite leaves an "ember" guide trail on the client.
- Earlier, offline: branch `worktree-agent-a9535a5b080198069`, a5c6aea (FOL-02), 5498c31 + dae9673 (FTU-01).
- FOL-02: seventh Upgrades row "Follow Slots" (`UpgradeLogic` track `follow`, `Logic/UpgradesLayout`), `BuyUpgrade("follow", n)` refusals zone / not enough coins / stale / max level / args (Guard specs) / rate, `Upgrades.rejections(player)`; a bought slot saves at once.
- FTU-01: `PlaceLogic.followFirstCatch` in `Rewards.grant`; funnel SecondPet via a deferred granted hook in `Catch.start`; `FtueController` chips after the reveal card (`GuideLogic.praiseFor/stepPraise/holdFollower/chipWidth`), `FollowerController.holdOwn`; Studio client hook `FtueQA state` (chip text and size, praise, holding, guide, glow). Economy: `docs/ECONOMY_SIM.md` "Rev 63" (zone 2 357.3 s of 360 s).
- Studio harness that worked (LESSONS 2026-12-04 Studio pass): GuideQA stop, QA freshJoin, QA teleport (never a client PivotTo) to the FTUE target, BeamQA enter + drive stepped from the live seam head, chase the owned runner, poll FtueQA for the chip, then capture in the same tool batch.
- Open (offline round): zone 2's margin is 2.7 s (DECISIONS rev 63). In instant-release cracks (Core Ice and QA blocks, `Ice.releaseModeFor`) a first follower appears at the grant, under the card, because there is no chase to hold it through; thaw and ember blocks (chase) hold it until the card closes. The catch chip wraps to two lines on narrow frames (UISizeConstraint + TextWrapped + AutomaticSize XY; check the real wrap on the 320 px frame).

## TRC-01 Thaw trace: progress only from the traced path (2026-12-04, spec rev 66, done)

- Goal (owner brief): a short, skill-based trace. Progress counts only inside the corridor and in order, and the server checks it. The feel is light-up, sparks, crackles and a sizzle, a return marker, then shards and a break sound.
- Code: `Config/Trace`, `Logic/TraceLogic` (tracer, `verifyMarks`, oldest-first `marksFor`, `reportHead`, `seamClock`), `Logic/ThawAssist`, `Systems/Ice` (mark check, per-player refusal counts for QA `traceState`), `Net/Guard` (quiet trace reasons), `BeamController` (tracer, feel, BeamQA `drive`), `Effects/Sfx`, `Effects/IceBreak`, `Config/SoundBank`. Wide Beam = the 0.5 cap plus x1.4 thaw speed (rev 68, owner: "Faster thawing ×1.4", replacing x1.25; DECISIONS rev 68). The pass is still not on sale (id 0).
- Evidence: `design/features.json` TRC-01. Studio results table and residual risks: `docs/notes/TRACE-REWORK.md`. Clips and stills: `C:/Noctivane/Sandbox/trc01-qa/` (outside the repo). For the owner: `best-pc-3.png`, `best-phone-3.png`, and `pc-thaw-3.mp4` from 2.5 to 9.1 s.
- Studio suite on e8c5f78: 481 passed, 1 failed, 1 skipped. The failure is PetFollow.spec FOL-01-AC2, "expected trade,trade, got" (the followers work, not trace code). Start runTests only when the player has no pet runner out: one run that started during a chase got 6 unrelated failures.
- `LiveDevData` is set back to true in Edit.
- Open:
  - The owner has not yet listened to the three sounds.
  - The R27 zone tolerance factor is specified but not built.
  - About 5 % of blocks can be traced with straight strokes (layouts frozen).
  - The phone reveal card overlaps the coin counter and the milestone toast. This was seen in the QA instant-release flow; it is not part of TRC-01.
- Visual debt after the last of three review rounds (the coordinator capped the rounds):
  - Heat sparks: about 6–8 visible on PC, about 5 on phone, borderline at phone size. This round-3 count predates d3dfeb7 (60/s, LightEmission 0.35), which has not been reviewed.
  - The crack reads as a "moderate punch": pale, sparse shards and no flash.
  - The pet is about 10 px tall on phone once it runs.
  - After d3dfeb7 the handed-back camera keeps the runner on screen in 132 of 132 frames (2.5 s) and never behind the head. Its minimum distance from the head was 159 px on PC (2006x1112) and 71 px on phone (750x382). This was measured, not reviewed.

## FOL-04 Huge followers shrink while moving, grow back when stopped (2026-12-04, spec rev 65, 67, 71 and 72, blocked on Studio items)

- Rev 71 (owner: "механіка зменшення петів під час руху працює з затримкою. А має бути майже моментальною"; 0dad2db, merged into main as 01df1d6): own followers read intent (`FollowSize.intentOf`: `Humanoid.MoveDirection`, or the root's unsmoothed speed above 2 studs/s, since a `MoveTo` walk leaves MoveDirection at 0), moving after 0.05 s and stopped 0.1 s after it ends; other owners read their replicated speed smoothed at 30/s (moving after 0.1 s above 2, stopped after 0.15 s below 1.5). Shrink 0.15 s, grow 0.18 s, one ease with no overshoot (rev 67's swell removed). Offline: own shrink from 0.050 to 0.183 s after the key, grow from 0.100 to 0.267 s after letting go; other owners shrink 0.100-0.233 s and grow 0.217-0.383 s. DECISIONS "spec revision 71". Revisions 69 and 70 are held by other branches; renumber on a merge collision.
- Rev 71 Studio results (main 01df1d6, desktop 2006x1112 and Galaxy A06 706x339, keyboard; five huge at 2.6, client test followers): own shrink first changed frame 0.031-0.051 s after the key, done 0.166-0.18 s; grow first frame 0.116-0.134 s after release, done 0.284-0.30 s (rev 67: 0.28-0.32 s and 0.53-0.55 s to the first frame); a stop of 0.19 s then walking again reverses mid-grow from k 1.164 with no jump (largest frame step 13.4 %); entering Thaw focus mid-shrink grows back from 1.151 (15.2 % on the entry frame); largest frame step otherwise 14.2-14.6 %, no overshoot (kmax 1.3043); a 0.1 s tap gives a soft pulse of about 0.4 s; a hop changes nothing; `scaleCalls` 5 -> 5 at idle and equal to the changed frames; standing grown overlap 0, arms min 2.15, stop-glide transient overlap 0.044 (rev 67: 0.22); focus probe 27 samples: crossings 0, kept area 0, tags 0 (four hidden, R41); tags 0.62 studs over the top at both sizes; the QA bot (replicated) grow 0.184 -> 0.349 s, shrink 0.084 -> 0.218 s; a granted Beluga at 2.6 standing 14.26 x 7.44 x 15.60, walking 10.93 x 5.71 x 11.96, in the Pets detail (LookView detail) 14.26 x 7.44 x 15.60, on exhibit slot 1 3.84 x 2.00 x 4.20 (pedestal fit, rev 38); a Beluga runner at size 1 is drawn at its world size (9.60 long, LookView runner; the size-1 follower cap would be 7.36). Studio suite filter "Follow": 21/0/0, run twice. Clips: `C:/Noctivane/Sandbox/thaw-a-pet/fol04-studio/rev71-*.mp4`; frames in `frames/`.
- Visual verdict (opus/high subagent): desktop and phone walk-stop PASS (shrink in 2-3 frames, grow 6.62 -> 6.8 s), reversal PASS (the group reshuffles during the 0.19 s stop, low), tap PASS (a soft breath), hop PASS, detail PASS, base PASS; runner and the three ice-LOD clips INCONCLUSIVE (framing: the runner leaves the frame, the dolly passes through trees). Scores `responsiveness=5 smoothness=4 clarity=3 consistency=4`, debt: the grown pet nearest the camera stands on the camera-player line and fades to a ghost over the player (frames `d71_stand_15_5.png`, `d71_stand_7_8.png`; engine overlap 0, so it is depth, the FOL-02 walking fade). Low, not FOL-04: on the A06 the "YOUR PEN" banner is clipped behind the Pets and Bestiary buttons.
- Owner decision (2026-12-04, relayed by the coordinator): asked "huge pet at rest stands between camera and player and turns translucent; how is better?", the owner chose "Ставати збоку (Recommended)": at rest the followers stand beside the player, off the camera-player line, at full size and visible. Built as spec rev 72 (e27de6e, offline only; the coordinator renumbers on a collision): the local player's stopped layout keeps every footprint off a 2.3-stud half-width strip toward the local camera (5-degree steps, memoised), off the line before within 6 studs; the pets glide there on a stop (0.18 s, or 40 studs/s for a longer step, at most 0.45 s) and again when the walk fade keeps one faded for 0.3 s after a camera turn. Offline (FollowRest.spec, camera every 15 degrees): one or two pets and five tiny or small ones never on the strip; three to five mixed 150 of 4320 pets; five huge at 2.6 at most 3 per direction (31 of 120); a rest layout of five huge pets 8.5-9.6 ms median, worst about 14 ms, slices at most 2.7 ms. Walking layouts, other players' followers, Thaw focus and chase unchanged. DECISIONS "spec revision 72"; FOL-04-AC2/AC3 revised, AC5 added (unit).
- Studio checklist for the next slot: `docs/notes/FOL-04.md` (rest slots on a stop and after a camera turn, the WALK_BIG risk, the camera turn, the mixed set, the runner clip, `peakFrameMs`, the audit B8 `farthestPet` check). FOL-04 stays blocked until then.
- Rev 67 Studio results (main af3202a, desktop 2006x1112, keyboard; evidence for the parts rev 71 does not change): moving longest side 11.96 studs, standing 15.60 (five huge at 2.6: Beluga, Antler Moose, Obsidian Drake, Star Mammoth, Highfin Orca, client test followers); a 0.1 s tap, a hop and A/D taps changed no size; `scaleCalls` 5 -> 5 over 5 s idle and equal to the changed frames (360 = 4 tweens x 5 pets x 18); standing grown: overlap 0, arms min 2.15 (band 2.0); a transient overlap of up to 0.22 studs for about 0.3 s during the stop glide (the swell; rev 71 has none, re-measure); entering focus mid-shrink grew back from k 1.159 with no jump (largest frame step 16 % on the focus-entry frame); in focus crossings 0, kept-area 0, tags 0 (one pet placed, four hidden, R41); tags 0.62 studs over the top at both sizes, size unchanged; a QA bot's pets followed the bot's state, not the player's (bot walking: 1.0 while the player stood at 1.304; bot stopped: 1.304 while the player walked at 1.0); after a respawn `layout` jobs 5, maxFrameMs 1.43, failed 0, formation overlap 0. Rev 67 clip: `C:/Noctivane/Sandbox/thaw-a-pet/fol04-studio/rev67-desktop-walk-stop.mp4` (before, for comparison).

- Rev 67 (owner: "a huge pet should shrink only while moving. When stopped, it should quickly animate back to its original size."): `Logic/FollowSize` (pure) keeps one motion state per owner from the smoothed horizontal speed (moving after 0.3 s above 2 studs/s, stopped after 0.35 s below 1.5 studs/s; the own Thaw focus forces stopped) and one size tween per huge follower (0.3 s, grow with a 7.7 % swell, shrink without overshoot, a reversal continues from the size drawn). `FollowerController` builds at the moving size and calls `Model:ScaleTo` only on frames where a size changed (QA state `scaleCalls`, `moving`, per pet `grow` and `scale`); tags keep their size over the head; silhouettes scale the same way. Two layouts (moving and full boxes; memoised) with a 0.3 s glide to the full-size slots on a stop; both leashes allow the farther slot; `focusOn` uses the full boxes.
- Measured offline: shrink starts 0.30 s after walking, grow 0.53 s after letting go, full size at 0.82 s; 54 of 360 frames change size in a walk-stop-walk run. Five huge Belugas at 2.6 move up to 14.6 studs between the layouts (one or two pets: 2.4). Layout cost after the coordinator's review (DECISIONS "follower layout cost"): the pruned search gives the plain scan's slots at about 1.4-5 ms median per layout (worst about 6.4 ms, was up to 149 ms), run as jobs at 2 ms a frame with the provisional formation meanwhile; QA state `layoutQueued` and `layout` (jobs, maxSliceMs, maxFrameMs, maxWorkMs, maxFrames, failed). In Studio, check `layout.maxFrameMs` stays under about 4 ms after equipping five huge pets and after a respawn, and that formations settle within a few frames (Studio formation probes taken right after a change may see the provisional formation for those frames).
- Studio check (FOL-04-AC3) should look at: grow on stop and shrink on start with no pop; a reversal mid-way; one step, a hop in place and a turn change nothing; standing grown pets clear of the player, the arms band and each other (five huge: the 14.6-stud rearrangement in 0.3 s); Thaw focus with full-size pets (FOL-03 sight lines); a second player's or the QA bot's huge follower following its own owner; `scaleCalls` unchanged while everyone stands; desktop and phone; tags over the head during the change.

### Rev 65 (kept as the moving size)

- Owner: "Shrink while following". `PetLogic.followScale` / `followBox` / `followClassTarget` (class target capped at `Pets.FOLLOW_CLASS` = large, 4.6), used by `PetLook` for the "follower" view only, so FollowerController, FollowFormation and FocusClear all read the capped boxes. A huge pet follows at 0.767 of its world size (Beluga at 2.6: 14.26 x 15.60 to 10.93 x 11.96 studs); other classes unchanged. The model is built at that size when the pet starts following (rev 67: and scaled to the world size while its owner stands). No server check uses follower footprints; ice blocks still size to the world box.
- Offline: FollowFormation.spec 9/0 (FOL-04-AC1: 720 species x sizes; FOL-04-AC2: 65 sets, five of each class 67 of 75 pets within EDGE), PlaceLogic 3/0, PetBuilder 23/0, Cnt02 8/0/1 (engine-only skip), the PET-01 rev 38 slot check run offline 1/0 (Pets01.spec itself needs Studio), rbx-check PASS, validate and guard ok.
- Open: FOL-04-AC3 (Studio look, desktop and phone, five huge followers) is the coordinator's visual check, then `game-plan done FOL-04`. Three or more followers about 12 studs long cannot all stand within 6 studs (two fill the places beside the owner); five huge at 2.6 give 2 of 5 within 6 before and after the cap. If the owner wants every follower within 6 studs, the cap would have to be about 7.2 studs per side (DECISIONS rev 65).

## FOL-01 One place per pet, several followers, the place control (2026-12-04, done)

- Code: `Logic/PlaceLogic` (R40: follow, store, toShow, removePet, placeEvolved, setSlots, load repair, idempotent v2->v3 migration, the place row's state), `Data/Migrate` (schema 3: `followers` list + `followSlots`; load path unchanged: Migrate.run + sanitize on a copy, version > 3 refused), `Systems/Pets` (`PetFollow(uid, on)`: Guard specs, 2/s burst 4 accept limit "cooldown", reasons owned/trade/slots logged), `Systems/Exhibit` (followers and trade pets never filled or replaced), `CollectionController` (Follow / Base / Store row, current place a recessed slot with an ice outline, count line "N / 500 pets, On show n / s, Following f / F"), `FollowerController` (N followers, the leash on the follow state before the separation, drawing budget 20 full / 10 with Low effects, silhouettes, 120-stud cull, 10 Hz beyond 60), `UI/FocusClear.walk` (walking: hidden within 3 studs of the camera, faded 0.85 on the camera-to-character line, 0.6 over a quarter of the screen).
- Evidence: `design/features.json` FOL-01. Images: `art/review/2026-12-04-fol01` (round 1) and `art/review/2026-12-04-fol01-r2` (round 2). QA helpers: server `QA followSlots`, `tradeLock`, `runTests(userId, match)`; client `FollowerQA formationProbe/formationRead` (samples taken after each draw), `bots`, `low`, `budgetProbe/budgetRead`.
- Measured for LAUNCH-02 (Studio, 1920x1080, own 5 + 9 test owners x 5): Low effects off: 20 full, 20 silhouettes (6-9 parts), 801 follower parts max, FollowerController step median 0.75 ms, P95 1.07 ms; Low effects on: 10 full, 30 silhouettes, 609 parts, median 0.56 ms, P95 0.88 ms; owners beyond 60 studs stepped at 9.2 Hz; farthest drawn owner 120.02 studs (one frame of bot motion over the 120 cull).
- Open: huge followers (size 2.6, 14 x 16 studs) still fill much of the default view next to the owner (answered by rev 65, FOL-04: drawn at most at the large class size; visual check pending); the walking fades keep the character and the guide arrows clear, but the real fix is an owner decision (draw following pets at most at the large class size, or keep huge pets further out). On landscape phones the stats list shows one line above the six-button row and Status (with "In trade") needs a scroll; tapping a disabled place button names the reason. Gamepad selection across the row relies on automatic navigation (all six buttons Selectable, one aligned row); not driven with a real pad. The Studio MCP `execute_luau` resets the camera type at the end of each call (LESSONS).

- Follow-up after the wing merge (79ee855): `FollowFormation.layout` falls back to a packed shape built from the footprints (bounds for any size: five tiny or small pets within EDGE, every species within EDGE_MAX), and focus spots keep GAP + `SLACK` (float32 storage). Spec: class footprint ranges as boxes (441 grid sets, 300 random mixes). Studio: suite 455/0/1; focus with ice_wyvern, obsidian_drake, inky_octopus, magma_slime, lava_crab: 86 samples, 0 crossings, 0 kept-area, 0 tags, 0 overlap (slime hidden, no free spot); five Inky Octopi at 2.6 walking: all slots in room (edges 2.40-5.10), overlap 0, arms min 2.15. The packed shape has not had a visual review yet. Details in `docs/LESSONS.md`.

## FOL-03 Followers never block the thaw view (2026-12-04, done)

- Code: `Logic/FollowFormation` (formation layout, focus spots behind the face plane and off the focus camera's kept screen area, route round the block, followers encoding), `UI/FocusClear` (hides any follower on a sight line or on the kept screen area; every follower tag off in focus; chase fade), `FollowerController` (N followers from `Followers`, focus/return walks, chase clamp, Studio `FollowerQA`), `BeamController` (passes the focus camera; Studio `BeamQA aim`), QA `teleport`.
- Evidence: `design/features.json` FOL-03; images `art/review/2026-12-04-fol03` (round 1, defects) and `art/review/2026-12-04-fol03-r2` (round 2, clear 4-5 in all 11 views).
- Open (not FOL-03): on the Medium block the focus camera looks down onto the block's top so the face sits at the bottom edge (d05, p10, composition 2); the beam can lie along the middle seam (d01, d06); other blocks' name tags can sit over the focus block's top edge (d05). Crowds of big pets (2.6) often have no clear spot and are hidden for the focus; that is the R41 fallback.
- AC4 was checked with single-client stand-ins; the two-client run is part of FOL-01-AC6.

## Coordinator handoff (2026-12-04, session restart)

Read this section first. Main is d03b12a or later; nothing is pushed (never push without the owner). Plan: 27/70 done (`node tools/game-plan.mjs status`).

All agent branches are merged (last: QLT-02, cb56566); rbx-check PASS, plan validate ok.

**Merged into main at the end of the session:**
1. **Plan reconciliation.**
   - Report: `docs/qa/2026-12-04-plan-reconciliation.md`; per-test results: `docs/qa/2026-12-04-suite.json`.
   - Studio suite: 348 passed, 0 failed, 1 skipped. An earlier run had 1 flaky failure in Zones.spec ZON-01-AC2 (a), which passed 11/11 alone (F1, Low).
   - Two-client checks done for PET-01-AC1, EXH-01-AC2, UPG-01-AC3/AC4 and ZON-01-AC1.
   - Marked done: PET-01, PET-02, EXH-01, QLT-01, UPG-01, HTR-01 (judged before grip v3, recorded as `debt`) and ZON-01.
2. **Bestiary and HUD.**
   - `Logic/TouchHold`: the touch controls hide behind any panel and are always on with no panel open.
   - HUD placement follows `TouchEnabled`, not `PreferredInput`, so the rail no longer jumps when the input switches (owner report: WASD, then a tap in the phone simulator).
   - Left buttons hide when a panel covers them; Bestiary scroll fades; 12 px Back gap.
   - Checked offline only, not in Studio yet. Next Studio round, on iPhone 17 Pro and Galaxy A06 (steps in `docs/notes/ALB-01.md`):
     - fades and the Back gap;
     - HudQA `touch`: held by "panel" while a panel is open; on, with no holds, after every close path and a respawn;
     - press W, then tap: the rail must not move;
     - then a new independent AC7 visual check.
3. **ECO-02, done (spec rev 43 and 44).** The AC5 calls were made by the coordinator under the owner's "don't ask me" instruction; the owner may override them. All are recorded in DECISIONS rev 44:
   - waits over the limits are accepted for the slice and measured in playtests;
   - Field Notes are relaxed;
   - notes reward 2 % of the next zone's unlock;
   - Overdrive tap mark 25 (it fires on every Large thaw from Forge on and never on Small);
   - the walking share is deferred, with a pen-side collector as a candidate.

   Model results, not player data:

   | Zone | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
   |---|---|---|---|---|---|---|---|
   | Unlocks at | 5.7 min | 15.1 min | 32.5 min | 67.5 min | 2.15 h | 4.13 h | 7.98 h |

   Heat Gun at 47 s; Daily worst ratio 0.826.

4. **QLT-02 Spark display (merged, not done).**
   - The grade plate is on the block chip, the reveal, the Pets cards and detail ("Spark B, +7% income"; Size shows size only), the Bestiary, and pen and follower tags.
   - Also: Keep best in release mode, glints on S and S+ (at most 20, none with Low effects), and the rules for the 3 Spark titles.
   - The grade shows on the block before the thaw by default. It is one setting in `Config/SparkDisplay.luau`, not confirmed by the owner. No spec revision was made, so rev 45 is free.
   - Offline: 60 passed, 0 failed, 12 skipped (engine tests).
   - Still needs Studio:
     - phone and desktop screenshots of every view (AC1);
     - the 2 engine tests in `tests/Qlt02.spec.luau` (AC2, AC3);
     - a 10-player glint and frame-rate check (AC5).
   - It can't be marked done until TTL-01, JUI-01 and CNT-02 are built.
   - Known issue: a long rarity word can be cut on the narrowest Bestiary list.

**Merge procedure** (for agent branches):
1. `git merge <branch>`.
2. Conflicts in PROGRESS, LESSONS and HANDOFF are append-only: keep both sides. A spec revision collision renumbers the incoming revision.
3. Stage only the files in the branch's diff. Never `git add -A`, because `.claude/` holds untracked worktrees.
4. Run `node tools/rbx-check.mjs` and `node tools/game-plan.mjs validate`.
5. `git commit --no-edit`.

Only one agent drives Studio at a time.

**Last evidence.** Studio full suite on 804c4e1's code: 343 passed, 0 failed, 1 skipped (SHP-01-AC2, placeholder product ids). rbx-check PASS.

**Done this session, all merged:**
- Codex full audit: 16/18 fixed, 2 routed into ECO-02.
- Heater grip v3, measured on the owner's hand.
- Size line "Big, +30% income".
- Zone field fallback.
- Guide trail starts from the character's centre.
- Bestiary upgrade hints removed.
- Busy check runs before the thaw camera.
- Net catches small and jumping pets.
- Pets detail:
  - chips no longer overlap;
  - the 320 px name wraps;
  - side pane or page is measured, and tablets get the page;
  - "1 more Mossbun" is singular.
- No middle dot anywhere (glyph lint).
- Dex entries for all 120 species (`docs/notes/BESTIARY-DEX.md`).
- QLT-01 Spark server core.
- ECO-02 price retune (rev 43).
- Movement R21 test fix; PurchasesEngine test restores the profile.

**Not playtested in Studio yet:** guide lead-in, busy pre-check, net catch (unit tests only).

**Next plan:**
1. Nothing left to merge. Old worktrees under `.claude/worktrees/` can be removed with `git worktree remove` once their branches are confirmed merged.
2. One Studio verification round:
   - Bestiary/HUD steps;
   - QLT-02 screenshots;
   - playtest the guide, busy check and net catch;
   - Pets page on Fire HD 10.
3. Build what blocks `done` (reconciliation report, class B/C lists):
   - TTL-01 titles (not built);
   - JUI-01 client rare-find banner and skip;
   - CNT-02 star badge;
   - CNT-01 Catalog.spec;
   - then the class B evidence gaps.
4. Then the plan order from `game-plan next`: CAT-02 owner phone playtest, ICE-05, and the M3 zone features ZON-02..09.

**Owner items still open:**
- MAT-01 texture look.
- ICE-05 human-paced timing.
- CAT-02 phone playtest.
- Rev 11 questions: the all-passes 1.5x cap, the collector cap, and the name check.
- Real Robux product ids (SHP-01-AC2).

**Session env.** If Bash refuses commands, the Codex SessionStart hook has re-appended exports to the session env file; the owner dedupes it (memory env-file-bloat).

## Goal
Private release candidate of "Thaw a Pet!" (spec revision 14). Publishing and real-money spend stay with the owner.

## State
- Plan: `node tools/game-plan.mjs status` → 19/56 done (M0 12/13, M1 6/9, M2 1/9). Blocked: MAT-01 (owner decision), ICE-05 (human-paced timing). Next by the plan: CAT-02 (AC1 automated run done, `docs/notes/CAT-02.md`; AC2 and the go/no-go are the owner's phone check).
- MAT-01 textures: 8 MaterialVariants from the free Creator Store pack 13591987222 in `materials/*.model.json` → `MaterialService.Palette` (Rojo; **restart `rojo serve` once** so it maps the new MaterialService node, the owner then reconnects the plugin; until then the same variants live in the place, created in Edit). `Config/MaterialPalette` (roles, `fold`, `areaFold`, lift/sat/tint), `world/Materials.apply` after each area build, `tests/Materials.spec`. Foliage is LeafyGrass → SmoothPlastic (untextured). After any `world/` change run `tools/studio/rebuild-edit-world.luau` in Edit so the owner's Edit view matches.
- WTH-01 weather + day/night: server `Systems/Weather` (attributes `Weather`, `WeatherEndsAt`, `DayEpoch`; slots stay on the epoch grid; night-only Aurora Night), shared `Logic/WeatherLogic`, `Logic/DayNightLogic`, `Config/WeatherData` (relative looks: light factor, haze, clouds, night clouds, snow, wind, gust, streaks, drips, aurora), client `Controllers/WeatherController` (clock from DayEpoch, light blend day→night × weather, particles round the camera + a near box, drips from icicles tagged `Icicle`, chip icon/name/effect with a moon on clear nights, change toast) and `Effects/Aurora` (beams on a camera-relative rig; reworked 2026-12-04: four asymmetric curtains over the north sky, data `Config/AuroraData`, pure `Logic/AuroraLogic`, `tests/Aurora.spec`, notes `docs/notes/AURORA.md`; textures 81749715748773/83047235856337). QA: `weather <id> [seconds]`, `time <hour>`. Effects of weathers on gameplay come in WTH-02 through `Weather.effects()`.
- World lint: `world/ConnectLint.luau` (every prop/landmark one connected, supported piece) runs in World.spec on the live world; 0 islands. Icicles under every pen awning (`Props.icicles`).
- CORE-08 HUD: placement is pure (`Shared/Logic/HudLayout`, tested on 10 safe frames in `tests/Ui.spec`), `Controllers/HudController` builds it (rail, coins, boost chips, toasts, top-strip Home/Settings + status chips, panel card with dim). API for later features: `registerPanel(name, builder)`, `open/close`, `setMode("idle"|"focus")`, `setChip("coreIce"|"weather", text?)`, `setBoostChips(list)`, `toast(text, kind)`, `onHome`, `onExitFocus`. All UI strings in `Shared/Config/UiText` (glyph lint). Studio-only `PlayerGui.Hud.HudQA` BindableFunction drives it from checks.
- CORE-09 input: `Controllers/InputController` (Play context: Thaw, Exit, Collect, Menu; Focus context: FocusThaw = ButtonA, sinks). `on(name, fn)`, `bindButton(name, GuiButton)`, `setFocus(on)`. Studio prints `[input] <Action>`.
- CORE-10 analytics: `Server/Analytics` — `funnel(player, step, progress)`, `economy(player, flow, amount, balance, type, sku)`, `custom(player, name, value?, fields?)`; only the spec's names pass (8 funnel steps, 7 sources, 6 sinks, 14 custom events).
- CORE-11 settings: `Controllers/SettingsController` panel, `Controllers/AudioController` applies volumes to SoundService Music/SFX/UI; server `Systems/Settings` validates SettingSet and exposes `Settings.onChanged`. `settings.tradeRequests` (default true) is what TRD-01 must read.
- Owner checklist: press each action once on a real controller (R2 thaw, B exit, X collect, Y menu, A in focus) — Studio could not inject gamepad input (DECISIONS, LESSONS).
- Spec rev 12 (owner): no teleport between zones (players walk; Home and Zones "Show the way" draw guide trails, ZON-01); walking speed is the Speed (Boots) upgrade (UPG-01-AC4); ECO-01-AC3 measures walk times and lists trips over 60 s for the owner.
- Owner decisions pending (not asked, listed in DECISIONS rev 11): all-passes speed-up cap 1.5x, collector cap 60 min -> 4 h, name check vs "Unfreeze a Pet".
- Spec rev 11 (owner): cold grade + frosty haze; face-to-face trading (no Trade button on the rail). Research-derived criteria: ECO-01-AC2, CAT-02-AC2, EXH-01-AC3, LAUNCH-05-AC2.
- Visual debt (PROGRESS.md): CORE-07 hub sky/snow (MAT-01); CORE-08 HUD (desktop size, toast over the avatar on phones, tablet top strip, frost character).
- Follow-up: SpatialAudit floating check should also cover Architectural parts.
- Data: schema v2 (ProfileStore 1.0.3, Mock in Studio unless Workspace `LiveDevData = true`).
- Tests: 174 passed, 0 failed, 1 skipped in Play through `ServerStorage.QA:Invoke("runTests", uid)` (runs inside the live server's module state). Calling `TestRunner.run` straight from `execute_luau` gives 15 false engine failures and 7 extra skips: that call has its own require cache, so no player profile is loaded there.
- Reviews: `docs/reviews/` (latest: 2026-12-03-pet-review-round2.md, 2026-12-03-codex-checkpoint3.md).

## Session 2026-12-04: size out of income, no season stamp, longer catches per zone (spec rev 51; plan counter 54)
- Owner: size is visual only; the First Thaw stamp is removed; "rebalance the net catch time: double all of them, and add a per-zone multiplier". Full record with quotes and tables: DECISIONS rev 51.
- Code: `EconomyLogic.petIncome` (no size, no stamp); stamp removed from Ice, Pets, Rewards, QA, PetLogic, AlbumLogic, Template; `Migrate.sanitize` drops a saved `st` and album `s1` (no version bump); PetInfo/UiText lose the size line; RevealController shows the rarity alone (inside JUI-01's stamp-in animation).
- Catch: `rarities[].catch` doubled; `catch.zoneTimeStep` 0.10 and `catch.zoneRunUp` 0.6 s in `CatchLogic.ringSeconds` (server rate in `Systems/Catch`). `zoneRunUp` is beyond the owner's literal rule: without it the gear-matched chase stayed flat. Gate: `lune run tools/sim/catch_sim.luau --runs 30 --check` (Common medians 6.9 -> 12.1 s over zones 1-8, all behind-3 chases caught). Re-freeze clocks unchanged (they reset on net contact).
- Prices retuned (zones 4-8, heaters 4-11; Biomes literals); `economy_sim --check` PASS; Heat Gun stays 100, Coral 36K.
- Verified offline: rbx-check PASS; `node --test tools/sim/` 12/12; Lune specs 227 passed, 26 skipped, 21 cannot load offline (engine services).
- Studio still to do (coordinator): QA runTests (Pets02, Spark, Exhibit, Zones, Catch, CatchEngine, Album, Data, Arc01, Upgrades); Pets detail without the Size line on desktop and phone; reveal card without the size word; catch feel per zone (Birch vs Amber vs Coral).

## Session 2026-12-04: economy sim live play model and pacing retune (spec rev 43, ECO-02)
- Sim: `tools/sim/economy_model.mjs` (live exhibit fill, Best pets on pen visits, collector trips on the ECO-01-AC3 route, zone gate at the barrier, 30-prize block field with class caps, Spark, Overdrive, warm vents, Field Notes), `economy_sim.mjs` (report + `--check`, Daily gate 0.83), `economy_tune.mjs` (price calibration, prints only). Unit tests: `node --test tools/sim/` (9).
- Prices retuned in `EconomyData.json` (zones 3-8, heaters 4-11; Biomes literals; Zones.spec Coral card 36K). Field Notes rewards 10 s / 25 x base (`Economy.NOTE_SECONDS`, `NOTE_FLOOR`). Spark table: QLT-01's `spark` block (SparkLogic) is the only copy.
- Verified offline: `economy_sim --check` exit 0 (200 runs; all 10 free windows met; Daily worst 0.819), `node --test tools/sim/` 9/9, Lune pure specs Economy/Daily/Album/Ui 30 passed (7 engine skips), rbx-check PASS (needed ServerPackages copied into the worktree), plan validate + guard OK.
- Rev 44 (coordinator AC5 calls, owner may override): Field Notes relaxed (Large instead of Titan/Core, 'charge Overdrive', Legendary in the Sanctuary, Large rite blocks), notes pay 2 % of the next zone's unlock, Overdrive tap mark 25 (fires on every Large thaw from heater 5, never on Small), waits accepted, walking deferred. `--check` now also gates notes (1.5 x time in zone) and the Overdrive shares. Free runs are 20 h (pacing and balance still checked on the first 14 h). Daily worst 0.826: thin margin.
- Engine specs (Upgrades/Zones) still need a Studio QA runTests (Coral price 36K).

## Session 2026-12-04: Daily reward grows with income (spec rev 34, SOC-01)
- Owner: "The UI here is small, and why fixed numbers? After half an hour of play those 1000 are useless to you."
- Rule: day d = max(floor x best zone base, minutes 3/4/5/7/9/12/16 of steady exhibit income), 2 significant digits, income term from Amber Quarry. Numbers: `EconomyData.json` `daily`. Rules: `Logic/DailyLogic`. Server: `Systems/Daily`, with the new RemoteFunction `GetDaily` (snapshot; a claim within 120 s pays at least the shown amount; timed boosts excluded). Card: `Logic/DailyLayout` + `Controllers/DailyController`, about 2x.
- Verified offline: `node tools/rbx-check.mjs` PASS; `lune run tools/sim/run_specs.luau Daily.spec` 8 passed, 3 engine skipped; `node tools/sim/economy_sim.mjs --check --md docs/ECONOMY_SIM.md` PASS (worst day 7 / 20-min session 0.83).
- Studio pending (no Studio this session):
  - QA runTests for Daily.spec AC1–AC3.
  - Open the card with `PlayerGui.Daily.DailyQA:Invoke("open")`; it returns size, amounts and the button text.
  - Screenshots at 1080p and on a phone preset, for a zone 1 player (floor, "from Amber Quarry") and a zone 3+ player (scaled amounts).
  - After claiming: ticks, today's rim, tomorrow outlined, "Come back tomorrow".

## Session 2026-12-04: Bestiary as one dex screen (spec rev 35, ALB-01)
- Owner: "The Bestiary looks awful ... There should be no other buttons here at all", then "why is the dex upgrade not in Upgrades?" One screen (numbered list + selected entry, phone list -> entry page with Back), research bought as the Upgrades row "Bestiary Research" (`BuyUpgrade("bestiary", level)`), no Odds tab, Embers used on entering a zone and spent when the pet is caught. Details: DECISIONS rev 35, `docs/notes/ALB-01.md`.
- Verified offline: rbx-check PASS, Album.spec 11 unit pass, Upgrades.spec Bestiary row pass, economy_sim --check exit 0. Studio checks pending: the steps in `docs/notes/ALB-01.md` (desktop 1080p and phone screenshots, QA runTests for the 3 engine tests).

## Session 2026-12-04: thaw reach and visible character (spec rev 27, 30)
- Owner: "I can still thaw pets from a very long distance"; "while thawing my own character model is not visible". Reach from the block's surface (`IceLogic.surfaceDistance`, `inReach`: REACH 8 to begin, REACH_KEEP 16 to keep, server +2 slack); FTUE `GuideLogic.blockRadius` and `hand`. Focus: walk to a thaw spot beside the face, turn, calm third-person camera (face 12° off square, whole character about 0.36 of the view's height, margins from the HUD band and touch controls; `Logic/FocusFrame`, `BeamController` `settle`/`frameAt`/`focusMargin`). Decisions: DECISIONS rev 27 and 30 (+ amendment).
- Spec rev 31: no hot spots (owner). The trace lines are the only target; `TraceUpdate(blockId, seam, head, fromEnd, u, v)`; Rare and up have longer seams (old hold work, 0.6 units per spot), same thaw time. DECISIONS rev 31.
- Spec rev 33: every seam at least 1.5 face units (`IceLogic.MIN_SEAM`), fewer seams when the length is short (Core Epic 3, Large Uncommon 2). R12 Core Ice (not built) wants 6 seams: needs a 9.0+ unit length.
- Heater grip (owner close-ups: the grip and the fingers poked through each other, then "box on a stick"):
  - the Handle is invisible, and a slim post runs through the fist;
  - the body sits on the fist through a Frame (or the orb's Mount) down to `FRAME_Y`;
  - only a thin level stub shows below the fingers (`STUB` 0.08), and on guard tiers a small loop
    round the index finger, above the lower fingers;
  - `HeaterModels.FIST` is calibrated to the owner's measured RightHand (underside -0.34..-0.372 at
    the post); the gap, stub and guard limits are pinned in tests/Heaters.spec;
  - `HeaterTool.seat` puts the grip weld on the hand's RightGripAttachment (at spawn the engine often
    used a legacy offset that pushed the post to the fist's edge).

  Close-ups: `C:/Noctivane/Sandbox/thaw-a-pet/heater-grip/v3/`.
- Focus camera, second amendment (coordinator phone check): face shorter side >= 0.30 of the view everywhere (`FACE_MIN` 0.37 where room allows; floor 0.31 on a phone for low Small blocks), >= 30 px per face unit and seams >= 44 px on the 388 px phone view; the character larger and cropped at the knees/waist when needed, centre in the outer third; world billboards reaching into the HUD band hide in focus (`UI/BandClear`, PlayerToHideFrom). Screenshots `small-*-v3*` in the focus-camera folder.
- Camera amendment verified in Studio: Core from behind (16:9), Medium from the side (16:9), Small from the front (iPhone 14 landscape); screenshots in `C:/Noctivane/Sandbox/thaw-a-pet/focus-camera/`. Not yet checked: 4:3 and a tablet, a blocked spot.
- Verified offline only (owner was playtesting in Studio): rbx-check PASS, Lune specs FocusFrame/Guide/Seams/Ice02/Thaw/Shake/Beam pass (engine tests skip offline).
- Studio checks pending: QA runTests (engine specs now spawn within reach); press a block from 9+ studs ("Move a little closer."), from 7; walk 17 studs away in focus (focus closes); enter from in front, beside and behind on Small/Large/Core (walk, turn, character beside the face, no seam covered, beam from the heater); a blocked spot (block against a rock); phone and 4:3 framing; FTUE hand only within 8 studs.

## Session 2026-12-04: walkable ground and visible re-freeze (spec rev 28, CAT-03)
- Owner: a duckling hovered above a rock; an escaped pet "just disappears". Causes and fixes: DECISIONS rev 28. Code: `Logic/CatchLogic` (World.floor/floorY, CLIMB 2, detour, drawnHeight, refreezeSpot, FREEZE 0.45), `Systems/Catch` (Ground/Path floor ray, knee eyes, freezing state, ExpiresAt, replication focus), `Controllers/CatchController` (ice growth, fade into the block, marker with countdown, edge arrow), `Logic/MarkerLogic`, `Config/Archetypes` (flyer 1.1 + bob, Reedling runner, Cinder Chick jumper).
- Studio checks pending: QA runTests (CatchEngine.spec: runners on zone 1 within floor + 2; re-freeze spot beside a tall prop on Ground/Path); escape a pet by walking away: it stops, ice grows into the block, marker + countdown above the chip, edge arrow when turning away, marker gone on thaw/expiry; Flyer and Jumper look (flutter, hop) on phone and PC; no runner on rocks or props.

## Session 2026-12-04: smarter, faster runners (spec rev 25, CAT-03)
- Owner playtest: runners ran-stopped-ran, were too slow, did not "see" where to run; further zones should be faster. Causes and the new design: DECISIONS rev 25. Code: `Logic/CatchLogic` (steering: 16 compass lines scored for flee gain, open space, leash/zone room, heading, wander; accel and turn limits; tricks), `Systems/Catch` (raycast probe with `RespectCanCollide`, ground ray, 0.25 s rewind range, `Catch.tickCost`), `Config/Archetypes` (speeds and trick tuning), `EconomyData.catch.zoneSpeedStep` 0.08.
- Offline only (another agent owned Studio): `lune run tools/sim/run_specs.luau Catch.spec` 16/0; chase sim `lune run tools/sim/catch_sim.luau` (all zones x archetypes; `--behind 3 --bot direct`, `--rarity legendary`, `--perf`, `--trace`). `node tools/rbx-check.mjs` PASS.
- Studio checks pending (CAT-03-AC2/AC3): run QA runTests (new CatchEngine.spec test prints `[CAT-03] 10 runners with raycasts: X ms per tick`, must be < 1 ms); read `Catch.tickCost()` with live runners; chase each archetype in zones 1-2 by keyboard and phone preset: no stop-go, curves round blocks/props, hop height and blink read well, the 0.25 s rewind does not feel like catching at a distance; confirm the probe sees real zone walls, props and ice blocks (RespectCanCollide) and ignores decor players walk through.
- Known sim edge: an owner 3 levels under zone 2's gear walking straight at a Runner catches 24/30 (6 re-freeze, prize kept); every other cell 30/30.

## Session 2026-12-04: thaw rework (spec rev 24)
- Owner playtest fixes for tracing (details and measurements: `docs/notes/THAW-REWORK.md`, decision: DECISIONS rev 24): heat only on the line near the head in screen-consistent units, from the end the beam lands on (stored server-side, `traceSync` re-sync), never past the beam (indicator calibrated to < 0.00001 units); server checks the beam point ("off") and line of sight ("sight", Codex finding confirmed); Thaw focus closes only on purpose (2 s keep-alive renews the reservation up to 120 s; walk key held 0.4 s); camera shake while heating (`Logic/ShakeLogic`, Settings: Camera shake, default On).
- Studio proof with real mouse input: Small, Medium (2 seams) and Large (3 seams + spot) all cracked; evidence in `C:/Noctivane/Sandbox/thaw-a-pet/thaw-fix-2026-12-04/` (contact sheet, calibration before/after, Birch block places).
- Tests: 203 passed, 0 failed, 1 skipped (QA runTests). New `tests/Shake.spec`; engine checks in `tests/Seams.spec`.
- QA helpers: BeamQA `probe(seconds)` / `probeRead` measure head, overlay and glow against the beam; `state` reports `reversed`, `tolerance`, `shake`, `camOffset`, `camTurn`.
- Open: owner to confirm that the tolerance growing with Beam level (0.65+ units at level 3+) is intended.

## Session 2026-12-03 (late): CAT-02 fixes, HTR-01 Studio steps, pet review round 2
- **Commits on main:** c3f52f6 heaters (HTR-01 step 1), b1c8e1b/0df823e/7c490ad CAT-02 fixes
  (cracked block, controls, Daily card, runner bounds), 41a4b81/80dea56 Codex checkpoint 3 fixes
  (`CanQuery = false` on cracked blocks, Daily card steps aside while busy, CornerWedge guard),
  fc636a2 LESSONS, a9dc539 HTR-01 Studio steps, b170f68 seven pet fixes.
- **HTR-01:** steps 3 (2-player replication), 4 (thaw rate per tier), 6 (triangle cost, phone
  preview) and the final blind rubric judge are done; evidence in `docs/notes/HTR-01.md`. Judge:
  order 1-8 exact, 2 inversions at the top; progression 3, distinct 3, appeal 4, readability 3,
  polish 3 (visual debt). `game-plan done HTR-01` is refused: it depends on UPG-01 (todo, which
  depends on EXH-01). Mark it done with the prepared evidence once UPG-01 is done:
  `HTR-01-AC1=visual ref=none judge=claude-subagent-blind progression=3 distinct=3 appeal=4 readability=3 polish=3 rounds=4 debt ...`.
- **Heater visual debt (judge):** fingers show through the box grip on every tier; from a 3/4
  front camera mid/high tiers cover the face (the play camera does not); parts that read as
  floating (t6/t11 discs on a thin rod, t6 dome blocks, t12 sun rays, t9 end disc, t4 tip
  bracket); t1/t5 read as a camera or lens; cyan/green/purple tiers read as ice or laser guns;
  t1/t3, t2/t5, t6/t11 share a shape.
- **Pet review round 2** (`docs/reviews/2026-12-03-pet-review-round2.md`): 30 P1 species reviewed
  blind by Codex and two Claude subagents; verdicts matched on 21. Seven pets were broken
  (hammerhead_pup by both; drillhorn, tusk_narwhal, highfin_orca, obsidian_drake, beluga,
  lanternwhale by Codex, confirmed by metrics or by both naming the defect). All seven fixed
  once, re-rendered and measured (`Sandbox/thaw-a-pet/pet-audit/2026-12-03-r2fix/`). One Codex
  re-check of those seven: 4 clean; obsidian_drake residual fixed; highfin_orca (patch next to the white rim)
  and beluga (melon reads as a separate bulb) deferred with reasons in the review file. No more rounds.
  The minor backlog for the M3 polish gate is listed in that file.
- **Pale eye ring on dark heads:** still an open visual decision for the owner (not asked: owner
  asleep). Options: keep the cream rim; tint it from the body colour; or drop the rim and use a
  larger white catchlight.
- **Shell:** the env-file bloat that blocked Bash is gone in a new session (LESSONS).
- **Checks at b170f68:** `node tools/rbx-check.mjs` PASS; Play `QA runTests` 174 passed,
  0 failed, 1 skipped (placeholder product ids, the release blocker).

## How to test in Studio
Rojo `rojo serve default.project.json --port 34880` (plugin connected). Assert `game.PlaceId == 91425961797923` before any write. Play mode: server systems through the `ServerStorage.QA` BindableFunction; StreamingEnabled, so `PivotTo` the character near a far area before `screen_capture`. `screen_capture` does not draw AlwaysOnTop BillboardGuis (docs/LESSONS.md). HUD checks: Device Simulator in `ActualResolution` (set in Edit), devices "Phone 667x375" (custom), "Samsung Galaxy A06", "iPad 10th Generation", "HD 1080"; switch from a Client `execute_luau` in Play, wait 1.5 s, `StopSimulationAsync()` when done.

## Codex
Standing assistant (owner): gpt-6.2-sol, effort medium, read-only, one resumed thread, checkpoints only, bounded loop (one pass; fix confirmed findings once; re-check High only, at most once).

## Next
1. CAT-03 Studio checks (rev 25 session above; the chase changed), then CAT-02: the owner's phone playtest (AC2) and the Thaw & Catch vs Plan B decision.
2. Then by the plan (`game-plan next`); EXH-01 -> UPG-01 unblock HTR-01's `done` (evidence ready).
3. Pet M3 polish backlog (round-2 file) and the pale eye ring decision; heater visual debt above.
4. Owner decisions for MAT-01 (accept the texture look or source other packs; AC3 map sizes) and ICE-05 (a human-paced FTUE timing).
- Studio pending (coordinator): pet-in-ice LOD swap at 90-110 studs (0b00ecd, walk up from 150 studs; flat, tall and sitting species) and `IceController.stats().peakFrameMs`. GAME_SPEC:429 and DECISIONS:1136 still say the far silhouette is "capped by the hold box": fix in the next spec revision.
5. Aurora: reworked offline 2026-12-04 on branch `worktree-agent-a8b1488be49dabaa0` (P0 item 8; `docs/notes/AURORA.md`: causes, design, the six fixed Studio cameras). Studio pass pending: Aurora Night at 23:00, before/after shots, opus/high visual review, at most 3 rounds, tune `AuroraData.EXPOSURE` first. Earlier: no free Creator Store aurora meets the owner's bar (candidates 4556126742 beams, skyboxes 7996499217 / 134743810580896 in `ServerStorage.NV_Quarantine`, scripts removed); ours is 6/10. 11 unused aurora iteration images (ids in ASSET_LOG) and 16 unused generator maps can be deleted in the Creator Dashboard.
5. Aurora: no free Creator Store aurora meets the owner's bar (candidates 4556126742 beams, skyboxes 7996499217 / 134743810580896 in `ServerStorage.NV_Quarantine`, scripts removed); ours is 6/10. 11 unused aurora iteration images (ids in ASSET_LOG) and 16 unused generator maps can be deleted in the Creator Dashboard.
- Pet-in-ice LOD swap checked in Studio (main 01df1d6, Birch, desktop, a camera dolly from 150 to 45 studs over 6 s toward the block; clips `C:/Noctivane/Sandbox/thaw-a-pet/fol04-studio/ice-lod-*.mp4`): lilynewt (flat lizard) swaps cheap -> full at 88.1 studs, longest side 2.51 -> 2.53, height 0.73 -> 0.74, bottom 0.49 -> 0.49; reedling (tall bird) at 85.0, 1.01 -> 1.01, 1.38 -> 1.38, bottom 0.27 -> 0.26; acorn_squeak (sitter) at 88.5, 1.16 -> 1.16, 1.50 -> 1.50, 0.29 -> 0.29. Size holds through the swap (at most 0.02 studs, engine). The opus/high verdict on these clips was inconclusive (the dolly cuts through trees and never holds the block in frame): recapture with a clear sight line. Client frame at most 19.4 ms during the dolly. Still open: `IceController.stats().peakFrameMs` was not read before Studio was handed to the aurora phase (read it in the next slot: require the controller from a Client `execute_luau` after the same walk-up). GAME_SPEC:429 and DECISIONS:1136 still say the far silhouette is "capped by the hold box": fix in the next spec revision.

## Owner queue: blocky cartoon style (2026-12-04 late, verbatim in `design/owner-input/2026-12-04-blocky-style.md`)
- Now: square blocky clouds (day and night) and a square sun and moon in the sky; routed to the aurora agent after its Aurora Night rounds.
- After the P0 mechanics are built and verified: review every non-pet model (props, landmarks, buildings, heaters) to make it more cartoon-like and square, then a texture pass to more cartoon-like textures (ready-made, commercially usable first). Pets are out of scope (already block-built, rev 32). Plan it as features through a spec revision when it starts.
