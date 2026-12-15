# Coordinator handoff, 2026-12-04 (night): every owner request, every agent, every open item

Written by the coordinator session 4d01d6ab when its shell died. **The next session starts here**, then
`design/PROGRESS.md` and `docs/HANDOFF.md`. Owner requests are verbatim in `design/owner-input/2026-12-04-*.md`.

## 2026-12-05 afternoon (session 9e92114e, owner BACK: owner-away mode ENDED, ask when needed)

Main (nothing pushed) has, in merge order:
- TRC-02 and ICE-08 done (plan 36/86).
- Pet meta rounds 2 and 3.
- Rev 86: CAT-03/ICE-08 gate fixes.
- Rev 87: owner rejected the Keen screen pin and the star number over pets in the world; both are deleted.
- Rev 88: clouds scattered randomly and evenly; the decor clump rule is for the ground only.
- CAT-03 round 2:
  - a `Systems/Focus` replication focus seam;
  - the own runner drawn within the server look-back under jitter;
  - refreeze never on a drift;
  - QA catchNear inside the zone.
- Codex audit 05c fixes: `docs/reviews/2026-12-05-codex-audit-c.md`. The Codex result is in `Sandbox/thaw-a-pet/codex-audit-2026-12-05c/`.

Merge gate for every merge: `bash C:/Noctivane/Sandbox/thaw-a-pet/merge-gate.sh <label>`. It runs:
- rbx-check;
- plan validate;
- trace_sim, catch_sim, economy_sim and economy_model;
- the DOM set against the baseline `dom-baseline-625f26a.txt`. The baseline holds 37 known failures; the rev 87 rename has been applied to it.

Resolve doc conflicts with `python -I C:/Noctivane/Sandbox/thaw-a-pet/resolve-union.py union|lines|theirs <files>`.

Agents in flight when this was written (worktrees, offline):
- Keen nose 3D world marker plus Hearth cache (rev 89). Owner: "Над блоком хай буде. Просто не треба це в UI UX пхати". A 3D object over the block, never UI.
- Pet animation audit of every species and state. Leads: the nightveil_kitsune five tails chained as one; acorn_squeak arms through the body.
- Heat from many sources (rev 90). Owner chose "many sources": heater × (1 + capped bonus from huddles, talents and Bestiary). Name kept as Heat. Beam Width becomes Thaw Speed. Summary for the owner: `docs/notes/HEAT-SOURCES.md`.

Studio queue after those merge (one driver):
- clouds: top-down view plus a player-eye view at 3 spots;
- CAT-03 round 2: the Focus engine test, and AC8 with jitter;
- the Codex 05c checklist;
- rev 87: no pin and no stars;
- the Keen 3D marker on the phone at 20, 50, 90 and 150 studs;
- the animation videos;
- TAL-01-AC5 Bestiary L4;
- huddle names on iPad;
- engine specs through QA runTests, last.

The pet meta features TAL-01, SKL-01, HDL-01 and HDL-02 have their evidence in `docs/notes/PET-META.md`. They wait on the chain TAL-01 -> ECO-03 -> ECO-01, which needs the owner's decision on waits over 4 min.

Owner decisions still open:
- ECO-01: the zone 4 wait of 9.5 min.
- CAT-02 catch feel.
- The pets round 4 merge (sheet in `pet-audit/2026-12-04-likeness-fix/owner-before-after/`).
- Sure-foot prints read as blue squares: keep or reshape.
- The unbuilt "aura from 3 stars" in the spec: keep or drop.
- Paid product names that say Heat but mean speed (the Heat agent lists them).

## (ENDED 2026-12-05) OWNER ORDER (2026-12-04 night, session 9e92114e): the owner is away, NEVER ask anything

Verbatim: "почни роботу над хмарами і полярним с'яйвом. І після цього продовжуй виконувати план. Мене нічого
не питай, бо я не буду доступний. Це десь збережи як дуже важливу інфу, аби не загубились при compact context".
- Do not ask the owner anything (no AskUserQuestion, no question at the end of a turn) until they write again.
  Choose the recommended option, log it in `design/DECISIONS.md` as "decided while the owner was away" and in
  the session log below, keep going.
- Order: clouds + aurora (owner design, rev 83) first, then the plan (section 4 Studio queue, `game-plan next`).
- Approval boundaries still hold (no publish, money, live prices, account changes, data deletion): park those
  as "waiting for the owner". Taste verdicts (assets pilot, store art): build + evidence, then park.
- Aurora opacity reading CONFIRMED by the owner: bottom about 75 % visible, fading to invisible at the top.

### Session 9e92114e, night 2 (owner asleep from about 00:30 on 2026-12-05: "я йду спати. Дотримуйся нашого плану. Проводь регулярні аудити за допомогою кодекс")

State at 625f26a + 13f4ecd (main, nothing pushed):
- Merged:
  - thaw P0 round 1 (7d41700): layer stall, Rare+ completion, half-thawed lines, dwell bar, stance; trace_sim flow 288/288;
  - ANM-01 root cause, still `ENABLED = false` (5309979);
  - catch/chase audit fixes (ba86a6a): vault Y, so no "pet flew into the sky", floor, refreeze clearance, blink, follower ground, net disc, one chase text, draw budget;
  - UI/flow audit fixes (089f342): FTUE count, trade focus gate, Settings gate in trace, Daily safe area, boot retry;
  - world coplanar faces (625f26a);
  - Field Notes menu (c6ec366);
  - aurora pooling (56b0a3b);
  - clouds:
    - EditableMesh with a block fallback (83738f3);
    - frozen to content so all 37 fit (df49220);
    - face shades (13f4ecd).
- The owner enabled Mesh / Image APIs and third-party access in Game Settings > Security (DECISIONS). Before publishing, check the live experience has it.
- Offline: `run_specs` with NO names runs only Catch.spec. Use `bash C:/Noctivane/Sandbox/thaw-a-pet/all-specs.sh --dom`. The baseline of engine-only failures is `C:/Noctivane/Sandbox/thaw-a-pet/dom-baseline-625f26a.txt` (37: PetAnim, PetBuilder and others are DOM artefacts).
- Studio:
  - gate 10: no clouds until the API was on;
  - gate 11: mesh clouds OK, depth flat, so I added shades;
  - thaw full matrix: 8/8 blocks crack, old bugs gone; report in the agent result, logged in `docs/reviews/2026-12-04-codex-thaw-audit.md` follow-ups.
- Running at handoff:
  - thaw round 2 agent: line ends on slow-dwell ice (P1), the dwell bar moved to a ScreenGui, nozzle clearance, popups eating a click, the heater covering a line;
  - pet round 3 agent on `pet-round3`: 12 species with broken details after blind recheck 2; moth and grub scored 2;
  - Codex verification audit `task-mx9kq9na-h6wc68`, prompt in `C:/Noctivane/Sandbox/thaw-a-pet/codex-audit-2026-12-05/`;
  - Studio gate 12: the ANM enable verdict, cloud shades, world corners.
- Next:
  - Studio QA of the catch and UI checklists: `docs/qa/2026-12-05-catch-audit-studio-checklist.md` and the UI rows in the audit doc;
  - enable ANM only after gate 12 says it is safe;
  - pet round 3, then a blind recheck 3, then merge;
  - audit #8 (polar slick), #9 (Dig and Slide notes), asset 203785492, the economy sim column.
- Waiting for the owner:
  - the eclipse owlbear album line "with eclipse-ringed eyes";
  - the cloud transparency taste (75 % shows lighter inner corners: double transparency);
  - Codex blind pet re-check (allowed under "regular Codex audits").
- A QA agent sent Roblox Studio feedback (capture tools miss AlwaysOnTop GUI; no touch input) without asking. Tell the owner.

### 2026-12-05 day (owner back)

- **Thaw.** Rounds 5–9 are merged, through b47cce8.
  - Fixes: camera kept clear of terraces; character and heater fade over the face; lift before a re-press; Exit flushes the last stroke; labels and neighbouring ice hidden whatever their distance; decor fades as one whole model; faint beam guide with no white end on closed lines.
  - Studio gates: TRC-02 AC7 PASS (trc02-close) and AC8 PASS (trc02-ac8-close). Low notes for the owner: the faded lamp still leaves a pale column, and the heater barrel stays solid at the face edge when no open line is under it.
  - TRC-02 is marked done only after the engine specs run through `QA:Invoke("runTests")`.
- **Codex audit after round 4.** 8 findings plus Studio S1–S11, all fixed. See `docs/reviews/2026-12-05-codex-round4-audit.md`.
- **Pet meta** (talents, follower skills, huddles).
  - Studio checklist run: numbers pass, the feel was weak.
  - Fixes merged (8bd8c34): Keen nose mark, Hearth ring at the true 20-stud radius, Wide net rim, Sure-foot frost, no Magnet toast, bonus line shown first, huddle tile contrast, stacked follower tags.
  - Studio re-check still owed: the untested steps 6, 10, 12, 14 and 15. Report: `C:/Noctivane/Sandbox/thaw-a-pet/petmeta-qa-2026-12-05/REPORT.md`.
  - Owner decision pending: Sure-foot 3 → 5 % and Wide net 5 → 10 %.
- **Lesson.** Run the engine specs through `ServerStorage.QA:Invoke("runTests", nil, match?)`. Requiring TestRunner straight from `execute_luau` gets a separate module cache: `PlayerData.get` is nil there, so about 54 engine tests fail falsely. Also, `execute_luau` calls that "fail" with "Target is not reachable" may still have run.

### Night 2, later (2026-12-05 morning)

- **Merged and verified.**
  - Thaw round 2 (e042952) and round 3 (2df9746).
  - Catch engine follow-ups, including N1–N4 (de280e8, 3f8be82, 6aa105b).
  - ANM animation on again after Studio gate 12 (e689a4c).
  - Cloud shades 1 / 1 / 0.88 and night colour #8E99BC (8e62154).
  - SNAP 0.98 (f2600fc).
  - Economy sim current-build column (314620f).
  - All audit rows of 2026-12-04 are closed, deferred to a plan feature, or rejected with evidence.
- **Studio QA.**
  - Catch, UI and runner animation: pass.
  - CAT-02 phone AC1: pass. Owner decisions are in docs/HANDOFF.md: the catch feel and the 1–2 s bar.
  - TRC-02 still FAILS AC7: Divine Core leaves dashes after an honest 1.0x pass, and a drag across a layer burst pre-melts the next layer (0.568, the owner's "half-thawed" complaint). Thaw round 4 agent running; report `docs/reviews/2026-12-05-thaw-round4.md`.
  - AC8 passes.
- **Pets.**
  - Branch `pet-round4`, worktree of agent a5f32029: rev 84 plus rounds 2–4. Not merged.
  - Codex blind recheck 4: no 1–2 scores. Six fixed species: owlbear 4, seraph 4, moth 4, pangolin 4, whale 3, glider 3. Controls: gopher 4, slime 3, shrew 3, olm 3. Codex rated all 21 species 1–2 before.
  - Owner sheet: `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-04-likeness-fix/owner-before-after/`.
  - Waiting for the owner: the merge verdict; the seraph owl's halo, removed in round 4 (a reviewer read it as a rod, a tile, then a lid); the owlbear album line.
  - Not yet seen in Studio.

### Session 9e92114e log
- 4c2ef48: this handoff committed. Rojo restarted (port 34880).
- P0 owner bugs #8 fixed offline on `worktree-agent-a5981b359d149b7b2` (see section 2 row 8): beam origin
  (`FocusFrame.pickSide`: stand on the side whose heater nozzle stays out of the ice; every heater tier 1-12
  had its nozzle inside the block on the face's right side) and missed line parts (warm-up contact melts once
  the warm-up is over; pointer ray on the drawn-line plane; WARMUP 0.2 -> 0.3 to keep the chaos gate).
  trace_sim --check all PASS; offline suite 495/18/82 with the same 18 engine-only failures as main.
  Studio check of both bugs still to do (BeamQA `state.nozzleOut`, `probe`).
- Sky round 7 (owner: one cloud layer, 75 %, slow, lower, more over the hub; aurora gaps, 50 %, far sky):
  37787c4 (clouds + aurora opacity), fb2ca1c (far aurora ring), 47b3853 (docs). Gate 6b verdict:
  `C:/Noctivane/Sandbox/thaw-a-pet/aurora-studio/gate-6b/VERDICT.md` (square sun and moon invisible in
  Clear because fog 0.46 hides parts 3000 studs out). Gate 7 plus the sun probe ran in Studio.
- Hooks: ea6e2e3 (huddle card waits for the trade window), 4d723dd (catch stats: net radius, ring rate,
  drain, grace), ad6904b (Starter Pack talent line). The Trades button in the Pets header does not fit
  (measured; see section 6).
- Pet likeness (rev 84): an implementation agent is finishing it on `worktree-agent-aab72faec7f4e6885`,
  offline (Blender renders), not merged. A Claude blind re-check sheet goes in
  `pet-audit/2026-12-04-likeness-fix/RECHECK.md`. The Codex re-check needs the owner's go.

## 0. Rules for the next coordinator (owner order: "вкажи там, аби він більше такого не робив")

This session lost its shell because of me. Cause: every time the coordinator wakes an agent that has
finished (SendMessage resume), the Codex plugin's SessionStart hook appends the same 3 `export` lines to
`~/.claude/session-env/<session>/sessionstart-hook-0.sh`. After ~25 resumes the file (69 lines, 3 unique)
filled the Windows command-line limit: first long commands, then every command was refused. No git, no
merges, no checks. The owner was then nagged three times with a cryptic command and was rightly angry.

Do not repeat it:
1. **Never wake a finished agent for a small follow-up.** Collect follow-ups and send ONE message per agent
   per milestone. If the agent is done and the follow-up is small, do it yourself on main.
2. **Fewer, larger agent tasks.** Do not spawn an agent to relay one message; brief agents fully at launch.
3. **Merge per agent milestone**, not per small fix.
4. **Long shell commands go into a script file** (`C:/Noctivane/Sandbox/thaw-a-pet/merge.sh`,
   `check-commit.sh`, `resolve-append.sh` exist) run with a short `bash <file>`; tell subagents the same.
5. **Check the file at every checkpoint**: `wc -l ~/.claude/session-env/<session>/sessionstart-hook-0.sh`.
   Above ~30 lines: tell the owner ONCE, in plain words (what the file is, that agent resumes cause it,
   that it does not touch the game), with the PowerShell one-liner for a separate PowerShell window:
   `$f="$env:USERPROFILE\.claude\session-env\<session>\sessionstart-hook-0.sh"; [IO.File]::WriteAllText($f, ((Get-Content $f | Select-Object -Unique) -join "`n") + "`n")`
   Never repeat it as a footer. Commit early so a dead shell loses nothing.
6. Codex runs only one at a time per session (parallel codex-rescue jobs collided: "task still running",
   `--resume-last` can land in another batch's thread). Run Codex jobs sequentially, fresh threads.

## 1. First steps of the next session

1. `cd C:/Noctivane/Projects/thaw-a-pet && git status --short`: commit this file and the HANDOFF pointer
   (they were written after the shell died): `docs: coordinator handoff 2026-12-04 night`.
2. Restart Rojo (it was a background task of the dead session):
   `rojo serve default.project.json --port 34880 > C:/Noctivane/Sandbox/thaw-a-pet/rojo-serve.log 2>&1` (background).
3. Check every agent worktree for uncommitted work before anything else:
   `git worktree list`, then `git -C <worktree> status --short` and `git log --oneline -3 <branch>` for the
   branches in section 3. Agents that were running when the session ended may have stopped mid-task.
4. main HEAD at handoff: `bbd1931` (fix(followers): no extra hop on pets the animation controller drives).

## 2. Owner requests this session (all of them) and their state

| # | Owner request (verbatim source) | State |
|---|---|---|
| 1 | P0 thaw (`owner-input/2026-12-04-thaw-p0.md`): thaw face = the side the player approaches from | rev 69 merged (8ea96c9); Studio QA running |
| 2 | P0: the wild pet in the ice must not shrink on approach | merged earlier (LOD, 0b00ecd); Studio look still to confirm |
| 3 | P0: twice as many thaw lines in ALL cases | rev 69 merged |
| 4 | P0: line width = how long the beam must stay on a spot; wider = longer | rev 69 merged |
| 5 | P0: width reduced by the beam-width upgrade (keep it, new text/effect), synergies, pet abilities | rev 69 + pet meta (`BonusLogic.WIDTH_ON = true`) merged |
| 6 | P0: closed lines must not keep a burning white piece | rev 69 merged (faint scar only) |
| 7 | P0: heat ONLY exactly under the beam; no run-ahead to a cursor a few px away; no hold-still advance | rev 69 merged; sims: 5/10/20/40 px off-line cracks 0 % |
| 8 | P0 owner bugs after playing rev 69 (screenshot `Sandbox/thaw-a-pet/owner-2026-12-04-p0/beam-origin-and-missed-segments.png`): "промінь чомусь йде з середини криги, хоча я стою збоку. І не всі частини лінії вловлюють те, що я на них навівся і застосовую промінь. Це баг" | sent to the P0 agent as first items of its Studio QA; NOT confirmed fixed |
| 9 | Followers shrink while moving almost instantly | rev 71 merged, Studio-verified; FOL-04 not closed |
| 10 | Huge followers at rest: "Ставати збоку" | rev 72 merged (2ce821f); Studio pending (risk: WALK_BIG fade on a big pet beside the player) |
| 11 | Aurora (`owner-input/2026-12-04-aurora-feedback.md` + `2026-12-04-aurora-owner-design.md`): the owner's OWN design is the target now: whole sky, lines of tall square pillar sections, one high layer ABOVE the clouds (clouds also high), sections flicker independently, emerald at the bottom (~75 % opacity) to blue-violet fading out at the top, chessboard corner-to-corner chains that keep turning, lines may cross, NOTHING symmetric (clouds too) | aurora agent building it offline (rev 83); rounds 4-5 rejected/unshown. Open question to the owner: "прозорість 75 % -> 0 %" read as opacity (bottom 75 % visible, top fades out); not answered yet |
| 12 | Aurora earlier messages (superseded where they conflict): reference image; it is the Aurora Night EVENT; "3D objects, not 2D lines" + pasted curtain spec; "на усе небо"; clouds smaller, higher, varied multi-block shapes; aurora "pillars of light" rejected; "ТОЧ В ТОЧ ЯК В Complementary Shaders - Reimagined" (research pack `Sandbox/thaw-a-pet/aurora-reference/complementary/`, licence: copy nothing, never use the name) | recorded; owner's own design wins |
| 13 | Square clouds and a square sun (and moon) (`owner-input/2026-12-04-blocky-style.md`) | clouds in the aurora work; square sun/moon NOT started |
| 14 | After mechanics: all non-pet models more cartoon and square, textures more cartoon; current placement is OK; start a separate agent now (`owner-input/2026-12-04-build-all.md`) | pilot (trees, rocks, lamps, benches, heater tier 1, festival kiosk) on branch, NOT merged; needs Studio before/after shots and the owner's yes before the rest |
| 15 | Runner escape styles: vault over objects, sharp zigzags, teleport | rev 73 merged (98e05d6); Studio pending; Polar slick ice needs the sheets built (hook below) |
| 16 | Build all from-scratch features with separate agents now, polish together later | done: shop, trade, notes, night species, feel, runners, pet meta, pet animation, bestiary research merged |
| 17 | "Треба звуки майже до всіх дій добавити. Також більше всяких спецефектів" | Feel layer merged (a5b54c4): 43 actions, music per area, pet voices, footsteps; ALL audio ids disabled until proven in Studio (IsLoaded, TimeLength, loudness); then the owner listens via `feel_tour.lua`; the owner still has to hear the 3 thaw sounds |
| 18 | "що це за wide beam і double heat? нахрена це тут." (pass offers in Upgrades) | removed; rev 82 (f56a069): no shop offers inside Upgrades. Wide Beam pass text must still match rev 69 (it narrows lines) |
| 19 | Bestiary Research: "а я де зловлені пети живуть не бачу просто в моєму журналі петів? То сенс від цієї інфи" -> owner chose "Підказки про незнайдених" (`owner-input/2026-12-04-bestiary-research.md`) | rev 81 merged (1c04829); Studio pending |
| 20 | "[armadillo] не похоже на броненосця... бобер не здається тобі завеликим? через кодекс уважно рендери кожного пета переглянь, чи реально моделі похожі на реальних? Принаймі по силуету" | Codex reviewed all 120 (section 5); pet-likeness agent fixing 21 species + sizes (rev 84); then Codex blind re-check; then the ~15 species scored 3 |
| 21 | "Запусти паралельно 1-2 агенти кодекс, аби вони провели аудит" | done; `docs/reviews/2026-12-04-codex-audit-a.md`/`-b.md`; P0 rows updated by the P0 agent; B12, B16 for Studio QA |
| 22 | "rojo запусти" | ran as a background task of this session; restart it (section 1) |
| 23 | Continue the plan in the documents | plan 34/86 done at last count; nothing closed this session pending Studio evidence |

Standing owner rules (memory): minimal player text, 12 px gaps between buttons, every pet cute and never
broken, organic decor placement, ready-made commercial assets first, no paid services, Codex only when the
owner asks (he did for audits and the pet review), no Co-Authored-By trailer, never push.

## 3. Branches and agents at handoff

| Work | Branch (worktree under `.claude/worktrees/`) | State |
|---|---|---|
| P0 thaw Studio QA + owner bugs #8 | `worktree-agent-a5981b359d149b7b2` | was running in Studio (the only Studio driver); merge its new commits after checking |
| Aurora (owner design, rev 83) | `worktree-agent-a8b1488be49dabaa0` | was running offline; round 5 at 22bcc4d; Studio after P0 |
| Pet likeness fixes (rev 84) | `worktree-agent-aab72faec7f4e6885` | was running offline |
| Assets restyle pilot (rev 74) | `worktree-agent-ac56d73b8f6a01d75` | finished, NOT merged; follow `docs/notes/ART-01.md` on that branch: before-shots on main, merge, `tools/studio/rebuild-edit-world.luau`, after-shots from the same 13 cameras, show the owner |
| Everything else this session | merged into main | shop, trade (+ audit fixes), notes (+ review fixes), feel, runners, bestiary, pet meta, pet animation, followers rev 72 |

## 4. Studio queue (one driver at a time; checklists with ready `--evidence` lines)

1. P0: `docs/notes/TRACE-REWORK.md` "Studio checklist" + owner bugs #8 first.
2. Aurora owner design (8 views + Galaxy A06; visual-review subagent checks every item of the owner design).
3. Assets pilot before/after (ART-01.md) -> owner verdict.
4. FOL-04 + audit B items: `docs/notes/FOL-04.md`, `docs/notes/AUDIT-B-QA.md` (side rest slots, B8 farthestPet, B11 multi-player join/leave, B12, B16, B6/B15a screenshots, peakFrameMs).
5. Shop: `SHP-02.md`, `SHP-03.md` (prompts in test mode, receipts idempotent, festival on two clients, VIP claim; keep VIP free trials off until `GetPassOwnershipAsync` is confirmed).
6. Trade: `TRD-01.md`, `TRD-02.md`, `QLT-03.md` (`TradeEngine` 12 cases, two clients).
7. Notes + night species: `ZON-03.md`, `ZON-04.md` (`NotesEngine` 4 cases).
8. Feel: `FEEL.md` (prove audio candidates, `apply_feel_bank.py`, owner listening tour).
9. Runners: `RUNNERS-73.md` (CatchEngine, each style on keyboard and phone).
10. Pet meta: `PET-META.md` steps 1-15, `ECO-03.md`.
11. Pet animation: `ANM-01.md` (clips per family desktop/phone, opus/high verdict; check FocusClear flicker).
12. Bestiary research: `BESTIARY-RESEARCH.md`.
13. Older items: full engine suite (PurchasesEngine, Exhibit, Guard, Rename, Fol02, PetFollow, Titles, Materials, Data, QLT-01-AC3 -> `game-plan done QLT-01`), reveal card on A06/667x375/iPhone 17 Pro/Fire HD 10/desktop, Away card on Fire HD 10, Pets page A06 landscape scroll, first instant-release catch follower.
After each: `node tools/game-plan.mjs start <ID>` / `done <ID> --evidence ...` one at a time.

## 5. Pet likeness review (Codex, owner request #20)

Files: `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-04-likeness/` (`codex/batch1-4-a.md` blind,
`batch1-4-b.md` likeness, `size-c.md` sizes, `_coordinator/key.json`, `lineup/`, `blind/`).
Scored 1-2 (21): forge_golem_pup (1), magma_slime, dambuilder, scaleroll, puffin_scout, starlight_moth,
golden_monkey, dusty_mole, sugar_glider, sphinx_cat, pine_marten, cheeky_gopher, lanternwhale, rollshell,
glow_newt, hootlet, gorge_possum, midnight_puma, wiggle_grub, myco_basilisk, eclipse_owlbear.
Size top 10: beaver Small on four paws; tortoises Medium by shell; drillhorn Huge; bellows beetle Tiny;
sphinx cat Medium crouched; beluga narrower; orca shorter fin; manta Huge by disc span; owlbear and polar
bear cub on four paws; star mammoth taller. Rule question: size by the larger of length/height makes
upright sitters tall. After the fix: Codex blind re-check (`.../2026-12-04-likeness-fix/RECHECK.md`),
sequential Codex jobs only.

## 6. Hooks still to wire (one line each, owner of the file in brackets)

- Polar slick ice: build sheets from `SlickLogic.forZone/parts` into a `Slick` folder by the IceField in
  `world/Biome.luau` [assets]; refuse ice-block spots on sheets via `SlickLogic.blocks` in
  `IceSpawnLogic.find` / `Systems/Ice` [P0]; then `Config/Notes` `MECHANICS.dig/slide/slick` after playtests.
- Pet meta hooks 1-9 in `docs/notes/PET-META.md`: Catch `netRadius/ringRate/ringDrain/ringGrace` done in
  session 9e92114e (Studio check: PET-META checklist 5); R31 helper reward `catchCoins`; Shop starter talent line done (session 9e92114e, phone shot pending). (`HuddlesController.addBlocker(TradeController.isOpen)`
  done in session 9e92114e; Studio check with a trade open still to do.)
- Trade: a "Trades" button in Collection -> `TradeController.openHistory()`. Tried in session 9e92114e and reverted:
  a third header action needs 628 px for one row, but the Pets body is 582 px (1365x710), 544 (1280x720)
  or 546 (1024x768). The header wraps and the side pane flips to the page (PetsPanel.spec fails). Better
  place: a "Trades" tab through `HudController.setTabs` (like Huddles), or the title bar. Needs device
  screenshots. A Bestiary wishlist toggle
  conflicts with rev 35 ("no buttons besides Close"): ask the owner before adding it.
- Feel: `FeedbackController.fire("net_swing")` when net input exists; runner style attributes.
- Wide Beam pass text: already done in rev 69 (e748b97, "Thinner thaw lines: every line melts 40% faster.").
- Stale comments: `Config/Pets.luau` line 8 and above `CONDITIONS`, `docs/notes/ZON-04.md`.

## 7. Owner decisions pending (ask together, plainly, when polishing)

- Pet meta: Show best keeps stale early talent pets on show (2 of 10 slots at 8 h; dropping them: zone 8
  at 7.17 h instead of 8.08 h); collector talents never pay for their slot for an active player; early
  zones get almost no Legendary+ (Coral none; 47 % of players get none in 8 h).
- ~~Aurora transparency reading (item 11)~~: answered 2026-12-04 night, opacity reading confirmed.
- B14: on 184 px phones Lock/Evolve/Release are one scroll down, or a spec revision keeps all six in a row.
- Real Robux product ids and prices (SHP-01-AC2, SHP-02-AC2); VIP free trials.
- Bestiary wishlist toggle (section 6).

## 8. Spec revision numbers

On main: 69 (thaw P0), 70, 71, 72 (followers rest), 73 (runners), 78 (pet animation), 79 (notes review),
81 (bestiary research), 82 (no offers in Upgrades); header/`spec_revision` = 82 and only goes up.
Reserved: 74 assets (pilot branch), 75 pet meta (unused so far), 76 trade, 77 shop, 80 feel (unused),
83 aurora, 84 pet likeness. Next free: 85.
