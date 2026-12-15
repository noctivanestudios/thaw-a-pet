# Feature closing pass, 2026-12-10

Branch integration-10, spec rev 165, head 32e7c1e. Bookkeeping only: no code, no Studio. Inputs: `FEATURE-STATUS-2026-12-10.md`, `docs/qa/STUDIO-G1-ENGINE-2026-12-10.md`, `docs/qa/STUDIO-G2-PETS-UI-2026-12-10.md`, the 12-09 and 12-05 reports, offline log `coord/allspecs-dom-ac8492b.txt` (1219 pass; PetAnim/PetBuilder failures are the --dom quirk; Cnt02.spec re-run without --dom today: 13 pass, 0 fail, 1 skip).

## Closed

None. `design/features.json` is unchanged: 49/143 done (COR-02 and COR-03, listed as todo in the 12-10 triage, were already done).

Why nothing closes: `game-plan done` refuses a feature whose `depends_on` is not done, and every one of the 12 root todo features (no todo dependency) still has an unproven AC:

| Root | Blocking AC (evidence gap) |
|---|---|
| CAT-03 | AC8 (12-05 FAIL, fixed offline, never re-seen), AC9 (Studio read, zones 7-8), AC3 re-check after rev 162b |
| ALB-01 | AC7 and AC8 name phone/tablet presets (phone deferred); G2 Bestiary evidence is PASS* (numbers not re-run after a context reset) and judged only by `qa-self`; AC5 same |
| CNT-01 | AC2 gallery judge of 151 species (G8) |
| WLD-01 | AC1: last run FAILED hub-spawn silhouette (12-05); world rebuilt since |
| SOC-02 | AC3 PARTIAL (B1 12-09), visual not judged, CometFall Ball parts |
| EXH-02 | AC3: chip in boost row and the 3 min end not recorded with a scored visual (G2 only re-measured the 1.247 ratio) |
| TAL-01 | AC5 names the 13 device frames and phones; G2 has one desktop shot |
| SRV-01 | AC5 multi-client Local Server run |
| JOIN-01 | AC1-AC3 not run (cover frame, lift timing, first HUD frame) |
| SCAR-01 | AC3 (barrier, Bestiary chip, achievements zone 8 page) not read in Studio |
| SHP-01 | AC2 needs real product ids (owner); AC3 restated rev 163 (voucher grants), not built |
| PAD-01 | AC1 needs the owner's physical controller |

## Evidence complete, waiting only on dependencies

These have every AC proven (unit offline plus the named Studio test); `done` is refused until the listed dependency closes. Close in this order once the roots are done.

- JUI-01: AC1 (Studio 2026-12-05 r4 card 1.50-3.36 s, 2 clients banner once, Jui01.spec 13 pass). Dep CNT-01.
- ACH-01: AC1/2/4 unit; AC3 G1 PASS (AchievementsEngine 4/0/0). Deps TTL-01, ALB-01.
- ZON-03: AC1/AC3 unit; AC2 G1 PASS. Deps ZON-02, ZON-04, ACH-01.
- HDL-01: AC1-5 Studio 12-05; AC6 G1 PASS (PetMeta 20/0/0, PetMetaEngine HDL-01-AC2/4/6 passed; the flaky TAL-01-AC3 test is F-1). Dep TAL-01.
- OVH-05: AC1/AC2 OverheatEngine 5/5 with 3 players (B3 12-09). Deps OVH-02, ZON-07.
- BST-00: unit specs 69/0 offline; AC5 PetBuilder 26/0/0 and PetAnim 15/0/0 in Studio (G1; the "plan count pin replaced" clause was not checked separately, so re-confirm when closing). Deps CNT-01, ALB-01, ZON-04.

## Still open, by Studio group (missing ACs)

Proven since the triage (G1, 2026-12-10, Studio, 1 client): ACH-01-AC3, ZON-03-AC2, QLT-03-AC2, WTH-02-AC1/2/3, RAR-01-AC2/3/6, ZON-08-AC1, EXH-02-AC2, ZON-10-AC2, STY-01-AC2, SEC-01-AC2, ZON-05-AC2, ZON-09-AC2, ZON-06-AC3, ZON-02-AC4, FOL-05-AC4, OVH-03-AC2, HDL-01-AC6, SCAR-04-AC4/AC5, SCAR-06-AC6, SCAR-02-AC1/AC3. Not proven by G1: TRD-02-AC2 and QLT-03-AC1 (need 2 players, 13 tests skipped), SCAR-06-AC5 (1 client only), SCAR-03-AC1 (test no longer asserts the AC text: restate), CAT-04-AC3 (see G1 below).

### G1 Engine (remaining)
- CAT-04: AC3 re-run the new 16-runner CatchEngine test (4ba4247, merged after G1) in Studio.
- Ovh03.spec skips: AC1 stats fixed at attempt start and AC4 Frost aura engine (OVH-03).
- Run `QA runTests` for TradeEngine on 2 players (G6) for TRD-02-AC2 and QLT-03-AC1.

### G2 Pets panel, Bestiary, pet-meta UI (desktop; phone deferred by owner)
- ALB-01: AC5, AC7, AC8: independent opus/high verdict on fresh shots; phone/tablet parts are in the AC text.
- FOL-05: AC5 scored visual of strip, toggle, swap. FOL-06: AC5 scored visual of builds and Active on top.
- TTL-01: AC2 client "Title unlocked" toast not captured; AC4 wardrobe scored visual (AC3 is G6).
- CNT-02: AC1/AC6 scored visuals; AC7 pen scale NOT TESTED; AC5 Starfall look (G8).
- QLT-02: AC1 independent verdict on the grade plate. TAL-01: AC5 on 13 frames. SKL-01: AC7 Keen outline at 20/50/90/150 studs and Sure-foot puffs.
- HDL-02: AC1 card once (E+V), AC4 "Synergy active" title forced in Studio (only read), AC3 second/third catch.
- ZON-10: AC3 scored visual of the gate sign (PASS recorded, no judged line). EXH-02: AC3 chip/pen board visual, 3 min end, Core/Great Ice does not start it.
- HUD-01: AC4 PASS with debt (layout 3, spacing 3); needs a real-mouse hover re-check (D2). OPS-02: AC2 PASS*, end of the boost on time and the admin-side start (admin place).

### G3 Achievements, Style, Secrets, night
- ACH-02 AC3 (13 steps); STY-01 AC4 (wardrobe tiles; AC3 is G6); SEC-01 AC3 (Segment tiles); SEC-02 AC2 (on foot) and AC3 (props read right); ZON-04 AC3 (night eyes, Night only line); WTH-02 AC6 (chip/toast settle).
- STY-01 also depends on AUD-01, which is blocked (owner picks sounds): it cannot close until the owner unblocks or drops that dependency.

### G4 Catch and runners
- CAT-03 AC3/AC8/AC9; CAT-04 AC4 (vault arc, shimmer, no edge arrow; P+V); ZON-02 AC5 (10 Digger chases in Amber); ZON-08 AC3 (5 min on a sheet) and AC4 (slick look); ANM-01 AC4 (grounding re-judge) and AC5 (median <= 1.0 ms for 24 pets).

### G5 Zone mechanics and tool UI
- ICE-07 AC2; ZON-05 AC3; ZON-06 AC4; ZON-07 AC3; ZON-09 AC4; OVH-02 AC4 (keys 1/2/3, L1/R1) and AC6 (judged shot, brittle block, no-fail ice); OVH-03 AC5 (stat rows).

### G6 Multi-client
- TTL-01 AC3; RAR-01 AC5; SOC-02 AC3 (visual, Reduced Motion by unit); STY-01 AC3; OVH-03 AC4; TRD-01 AC1/AC3/AC4; TRD-02 AC2; QLT-03 AC1; SCAR-06 AC5 (3 players) and AC8; EVT-01 AC4 (beacon in a closed zone).

### G7 World and Radiant Scar judged shots (after the owner settles the observatory dome and ponds)
- WLD-01, WLD-02, WLD-03 AC1; SCAR-01 AC3; SCAR-02 AC4 (impact read, shards uneven); SCAR-03 AC1 (restate to the current test) and AC2; SCAR-04 AC6 (gate text 'n / 103 species'); SCAR-07 AC1/AC3/AC4/AC5; BST-08 AC3/AC4 (Heartwood playtest, line); SEC-02 AC3.

### G8 Pet art gallery
- CNT-01 AC2; CNT-02 AC5; BST-01 AC2; BST-02 AC2/AC3; BST-03 AC2/AC3; BST-04 AC2/AC3; BST-06 AC2/AC3 (blind reviews).

### G9 Join, hub, gamepad emulator
- JOIN-01 AC1-AC3; SRV-01 AC5; PAD-02 AC1-AC3.

### G10 Whole journey
- ANA-01 AC1 (needs TRD-01 and SHP-01 closed first).

## Owner action (not coverable by a Studio group)

- SHP-01 AC2/AC3, SHP-02, SHP-03, VOU-01..04: voucher decision (rev 163, `VOUCHERS-163.md`, 8 questions), real product ids and prices (approval).
- ANL-01/02, OPS-01/03/04/05, ADM-01..06: create and publish the admin place, allowlist, second account (`ADMIN-CONSOLE-164.md`). OPS-02 admin-side start too.
- PAD-01: physical controller. LAUNCH-01 (all M4 closed), LAUNCH-02 (16 clients, phone profile, deferred), LAUNCH-03 (store art), LAUNCH-04, LAUNCH-05 (publish approval).
- SCAR-05: restate stale ACs (195-225 studs, <= 450 parts, <= 1,600 parts vs the x3 tree) then Studio far-view review. BST-05: accept or redo Will-o'-Wisp and Mist Steed art.
- Blocked in the plan: FOL-04 (AC3 clips: camera turn, huge pet mix, runner in frame), AUD-01 and PSND-01 (owner picks sounds), BST-07 (shelved).
- Evidence quality rule for the G2/G3 rerun: scored visual lines should come from an independent opus/high reviewer, not `qa-self`, and ref images must exist under the project root.
