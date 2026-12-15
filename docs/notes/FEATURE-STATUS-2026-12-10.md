# Feature status of the 92 `todo` features, 2026-12-10

Branch integration-10, spec rev 164. Read-only analysis. Sources: `design/features.json` ACs (all 92 `todo` features hold empty `evidence`), `docs/qa/*.md` (2026-12-04, 12-05, 12-09), `docs/notes/STUDIO-BATCH-PLAN-2026-12-08.md`, `design/PROGRESS.md`, feature notes, specs (offline lune re-run today for COR-02/03, BST-00 set). Nothing was run in Studio.

Rules used: unit/static = offline spec pass; engine = a named Studio test passed in a 2026-12-05/09 report; playtest/visual = a recorded Studio observation or judged shot on today's code. Phone/gamepad parts are "phone deferred by owner (2026-12-08)" (rev 155). `game-plan done` also refuses a feature whose dependency is still todo, so close in dependency order. Uncertain items are marked.

| id | bucket | group | evidence / what is missing |
|---|---|---|---|
| CAT-03 | B | G4 | Open: AC8 (drawn-pet lag under jitter, fixed offline, not re-seen), AC9 Studio read of close/direct chases zones 7-8, re-check AC3 after rev 162b standing beat. 6 of 8 proven 2026-12-05; AC4 passed 12-05, engine fix 161b. |
| CAT-04 | B | G4 | Escape.spec (rev 73). Open: AC3 engine (16 runners <1.6 ms), AC4 vault arc, blink shimmer, no edge arrow (P+V). |
| FOL-05 | B | G2 | QuickFollow.spec 71be05a offline. Open: AC4 engine half (PetFollow.spec), AC5 strip/toggle/swap on desktop (P+V; phone/gamepad deferred). |
| FOL-06 | B | G2 | Loadouts.spec; AC4 engine fixed and re-run 5/5 in Studio 2026-12-09. Open: AC5 apply/strip/Active-on-top (P+V, desktop). |
| ALB-01 | B | G2 | Studio 2026-12-04 passed most steps; since then Embers removed (rev 151) and 151 species (rev 159). Open: AC7 fresh judged shot (judge scored 3 before), AC8 Ember-free header, AC5 re-run. |
| TTL-01 | B | G2/G6 | Titles.spec + review fixes offline. Open: AC2 First Thaw toast/rejoin (P+E), AC3 two clients (overhead tag, chat prefix), AC4 wardrobe visual. |
| CNT-01 | B | G8 | Catalog.spec pins 151 species; PetBuilder.spec. Open: AC2 no twin species at phone scale, judged from pet-gallery sheets (V). |
| CNT-02 | B | G2/G8 | Cnt02.spec offline; 12-05 partial. Open: AC1 five views (P+V), AC5 Starfall look (V), AC6 equal value (P), AC7 exhibit base scale (V). |
| WTH-02 | B | G1/G3 | Wth02.spec. Open: AC1-3 engine in Studio (spawn 4.5/6 s, x1.15/x0.9, Aurora variants), AC6 chip/toast settle (P). AC4/AC5 offline. |
| WLD-01 | B | G7 | 12-05 r3: lint 0, all 16 bases reached; FAIL hub-spawn first-block silhouette (crater empty then). World changed a lot since. Open: AC1 re-run with judged shot. |
| WLD-02 | B | G7 | 12-05 r3 judged nameable 4/frozen 4 (Coral 3 debt). World rebuilt since (builds 26-56). Open: AC1 entry shots zones 1-4 + judge. |
| WLD-03 | B | G7 | 12-05 r3 frozen 3 debt (Forge dirt, Sanctum yellow). Forge rail/observatory/Scar reworked since; owner open question on observatory dome. Open: AC1 zones 5-8 + judge. |
| ICE-07 | B | G5 | Seams.spec offline (AC1 median times via trace_sim). Open: AC2 pet silhouette visible through ice, every body plan (V). |
| JUI-01 | A | - | Only AC1 (playtest): Studio 2026-12-05 r4 card 1.50-3.36 s (Common<=1.6, Divine<=3.5), repeat catch skips, 2 clients banner once, judged readability 4/escalation 5/layout 4 (docs/qa/2026-12-05-studio-evidence.md); Jui01.spec 13 pass 2026-12-09. Not seen: GamepadB skip (not in AC text). |
| ANM-01 | B | G4 | PetAnim.spec 15 pass in Studio 2026-12-09; 12-05 AC4 judged grounding 3 (debt), AC5 median 1.02 ms (limit 1.0). Open: AC4 re-judge, AC5 re-measure (24 pets). |
| SOC-02 | B | G6 | B1 2026-12-09: AC1, AC2 PASS; AC3 PARTIAL (2 clients same path/impact, Low effects ok). Open: AC3 visual judgement, Reduced Motion (unit only), sound clause is conditional (comet_whoosh has no id; owner picks sounds later) and F5 Ball parts in CometFall. |
| QLT-02 | B | G2 | Qlt02.spec 12/0/0; 12-05 AC2, AC3, AC5 proven. Open: AC1 grade plate visual after rev 152 declutter (V+P). |
| ZON-02 | B | G4 | Seams/Escape specs. Open: AC4 Digger engine, AC5 10 Digger chases in Amber (P+V). |
| ZON-03 | B | G1 | Achievements.spec; sim check. Open: AC2 engine (AchievementsEngine in Studio). |
| ZON-04 | B | G3 | Conditions.spec; 12-05 AC3 had a defect (one eye glowed). Open: AC3 night eyes + Bestiary 'Night only' (P+V). |
| ZON-05 | B | G5 | SeamMechanics.spec. Open: AC2 engine, AC3 Coral shell chip, burst, inner face (P+V). |
| ZON-06 | B | G5 | Vents/Power specs. Open: AC3 engine (warm x1.2 +-2 %), AC4 flame chip + Forge note (P+V). |
| ZON-07 | B | G5 | CoThawEngine passed in B1 (AC1, AC2 offline). Open: AC3 rarity glow, Low effects cap 12 (P+V). |
| ZON-08 | B | G4 | Slick.spec. Open: AC1 engine, AC3 5 min on a sheet (P+E), AC4 judged slick look (V). |
| ZON-09 | B | G5 | SeamMechanics.spec. Open: AC2 engine, AC4 lit seam and star shards (P+V; restated rev 155). |
| ZON-10 | B | G2 | ZoneGate.spec (rev 150). Open: AC2 engine, AC3 'N / 4 species' on barrier ice (P+V). |
| EXH-02 | B | G2 | Activity.spec (rev 150). Open: AC2 engine, AC3 chip in boost row, 180 s end (P+V). |
| TAL-01 | B | G2 | PetMeta.spec; Studio 2026-12-05 AC1-4, AC6; AC3 engine fixed 161b. Open: AC5 on-show line after rev 152 panel (V). |
| SKL-01 | B | G2 | SkillFx/PetMeta specs; 12-05 AC1-6, AC8. Open: AC7 Keen nose outline at 20/50/90/150 studs, Sure-foot puffs (P+V). |
| RAR-01 | B | G6 | Rar01.spec. Open: AC2, AC3, AC6 engine (run Rar01 first on a fresh Play), AC5 beacon two clients (P+V). |
| HDL-01 | B | G2 | 12-05 Studio AC1-5. Open: AC6 rev 129 Put on base / Show best (U+E, SYNERGY-KINDS steps 1-7). |
| HDL-02 | B | G2 | 12-05 AC2 iPad pass. Open: AC1 card once (E+V), AC3 second/third catch (P), AC4 card titles 'Synergy unlocked/active' (P). |
| OVH-02 | B | G5 | Power.spec; AC2/AC7 engine re-run pass 161b; 2026-12-09 AC6 partly (hidden Birch, shown Amber/Forge, 15 px gaps). Open: AC4 keys 1/2/3, AC6 brittle block and no-fail keys case, judged shot. |
| OVH-03 | B | G5/G6 | Ovh03.spec. Open: AC2 engine, AC4 Frost aura 3 clients, AC5 stat rows (P+V). |
| OVH-05 | A | - | Both ACs engine: OverheatEngine 5/5 with 3 players on 4 runs incl. OVH-05-AC1/AC2 (B3 2026-12-09, rev 157 Normal on event ice). Close after OVH-02 and ZON-07 (dependency order). |
| ACH-01 | B | G1 | Achievements.spec; sim check. Open: AC3 engine (AchievementsEngine in Studio). |
| ACH-02 | B | G3 | AchievementsUi.spec. Open: AC3 panel, toast merge, 13 steps (V+P, desktop). |
| STY-01 | B | G3/G6 | Style.spec. Open: AC2 engine, AC3 other client sees the look, pen decor, judged shots (P+V, 2 clients), AC4 wardrobe tiles (V). |
| SEC-01 | B | G3 | Secrets.spec. Open: AC2 engine (19 anchors, Missing_*=0), AC3 Secrets segment tiles (V). |
| SEC-02 | B | G3/G7 | World.spec. Open: AC2 each place reachable on foot + found by rule (P), AC3 each prop reads right, grounded (V). |
| TRD-01 | B | G6 | Trade specs 768e3d2. Open: AC1 swap (P), AC3 invite cases (P), AC4 wishlist star (P), 2 clients. |
| TRD-02 | B | G1/G6 | TradeJournal.spec 19 pass offline. Open: AC2 engine matrix (TradeEngine in Studio). |
| SHP-01 | C | - | Purchases/Products built (AC1 specs) but AC3 restated rev 163 (every offer = voucher grant) not built; AC2 needs real product ids (owner creates products). |
| SHP-02 | D | - | Owner: AC2 needs real developer product ids/prices (approval) and the voucher decision (rev 163). |
| SHP-03 | C | - | Festival + VIP daily built (ShopEngine); AC1 now says 'a second voucher used extends to 30 min' (voucher model not built). |
| QLT-03 | B | G1 | Qlt03/TradeJournal specs. Open: AC1, AC2 engine; AC3 review entry in DECISIONS. Dep SHP-01 not done. |
| ANA-01 | B | G10 | ThawRejects.spec only. Open: AC1 whole-journey run, every funnel step and custom event once in order (P); run last. |
| VOU-01 | D | - | Design draft only (rev 163, docs/notes/VOUCHERS-163.md), no code; 8 owner questions open, no products created. |
| VOU-02 | D | - | Design draft only (rev 163, docs/notes/VOUCHERS-163.md), no code; 8 owner questions open, no products created. |
| VOU-03 | D | - | Design draft only (rev 163, docs/notes/VOUCHERS-163.md), no code; 8 owner questions open, no products created. |
| VOU-04 | D | - | Design draft only (rev 163, docs/notes/VOUCHERS-163.md), no code; 8 owner questions open, no products created. |
| LAUNCH-01 | D | - | Final review gate: needs every M4 feature closed; owner-run launch gate. |
| LAUNCH-02 | D | - | Needs 16 clients and low-end phone profile; phone testing deferred by owner. |
| LAUNCH-03 | D | - | Store icon/thumbnails: art deliverable needing owner art decision (earlier store art rejected). |
| PAD-01 | D | - | Needs the owner's physical controller (AC is hardware). |
| PAD-02 | B | G9 | PadHints.spec offline. Open: AC1-AC3 with Controller Emulator (V+P), step 10 is PAD-01. |
| LAUNCH-04 | D | - | Final fresh-player journey; blocked on LAUNCH-01/02 and PAD-01. |
| LAUNCH-05 | D | - | Release report and private candidate: owner publish approval. |
| SRV-01 | B | G9 | Players16/HubPens/CrowdBudget specs. Open: AC5 own pen per client, YOUR PEN, home trail (P+V), many Local Server clients. |
| JOIN-01 | B | G9 | JoinCover.spec. Open: AC1 cover frame, AC2 lift timing, AC3 first HUD frame (desktop, V/P; phone deferred). |
| COR-02 | A | - | All 5 ACs have Studio evidence: B1 2026-12-09 (1-3 clients, AC1-5) and REV156-160 two-client run (watcher gets nothing, exact 2B); CoreIce.spec 39/0 offline (re-run today). COR-01 is done. |
| COR-03 | A | - | Cor03.spec/CoreIce.spec offline; Studio 2026-12-09: CoreIceEngine COR-03 green, two kits equal beam time, one 'No Core Ice reward' toast, v4->v5 load, 20000-roll tier sample. Caveat: 20 full live events were sampled, not run. |
| SCAR-01 | B | G7 | RadiantName.spec. Open: AC3 every surface reads Radiant Scar (P). |
| SCAR-02 | B | G7 | World.spec. Crater since reshaped (butterfly ejecta, build 45-50). Open: AC1, AC3 engine, AC4 impact read, shards uneven (V). |
| SCAR-03 | B | G7 | World.spec; Polar wall face rebuilt 12-09. Open: AC1 35-60 patches engine, AC2 creeping bloom look (V). |
| SCAR-04 | B | G7/G1 | Heartwood.spec. 12-09: Need 103, opened once, one toast. Open: AC4 closed player returned (E), AC6 gate text 'n / 103 species' not read (P). |
| SCAR-05 | C | - | Built (build 56) but AC2 (195-225 studs, <=450 parts) and AC5 (<=1,600 parts) contradict the build (tree 600-680 tall after owner x3; 2,396/2,800 parts); AC6 far view FAILED build-54 review. Needs restated ACs + Studio. |
| SCAR-06 | B | G6 | GreatIce(Engine).spec; 12-09 2 clients ran on a temp platform. Open: AC5, AC6 engine, AC8 both see tree reactions, Radiant swatch, now on the real Heartwood (P). |
| SCAR-07 | B | G7 | Hazard.spec; molten pool built (world/Landmarks), crater reshaped since. Open: AC1 engine, AC3 damage/death (P), AC4 molten look (V), AC5 hold-still (P). |
| BST-00 | A | - | All ACs unit/static; Album/Catalog/Conditions/PetMeta/Achievements specs 69/0 offline (re-run today). Re-run PetBuilder.spec (AC5) before closing: lune printed no pass line for it here. Needs CNT-01, ALB-01, ZON-04 closed first. |
| BST-01 | B | G8 | Review r2 PASS offline. Open: AC2 six slimes in Studio gallery + blind review (V). |
| BST-02 | B | G8 | Offline review. Open: AC2, AC3 jar/crate/shrine fx parts in Studio (V). |
| BST-03 | B | G8 | Passed blind review r5 offline. Open: AC2, AC3 in Studio gallery (V). |
| BST-04 | B | G8 | Built; Studio 2026-12-09 shows Shieldhorn/Leviathan cute in all views (own verdict). Open: AC2/AC3 blind review of Shieldhorn r4 and Leviathan r3, golems in gallery. |
| BST-05 | C | - | AC2 visual unmet: Will-o'-Wisp and Mist Steed failed all allowed art rounds, left open by owner decision; plants/orrery fine. |
| BST-06 | B | G8 | Orrery passes done; Open: AC2/AC3 Studio gallery + blind review (crown, ball, lure, orrery ring). |
| BST-08 | B | G7 | Roll context area 'inner' exists (SCAR-05 field, Conditions.spec inner tests, 'Heartwood only' line). Not verified: comets/Core roll paths pass ''. Open: AC4 Heartwood playtest, AC3 line. |
| HUD-01 | B | G2 | ChipTip.spec; 12-09 tip logic, real mouse hover, captions PASS. Open: AC4 stacking with FTUE prompt/banner + judged shot (V). |
| EVT-01 | B | G6 | EventGate.spec; 12-09 two clients PASS (comet, Mythic banner, Great Ice, zone unlock). Open: AC4 rare beacon in a closed zone not checked. |
| ANL-01 | D | - | Built (Journal/TradeJournal specs pass); AC2 is read through the admin place, which the owner must create and publish (ADMIN-CONSOLE-164 steps 1-5). |
| ANL-02 | D | - | Built (Journal/TradeJournal specs pass); AC2 is read through the admin place, which the owner must create and publish (ADMIN-CONSOLE-164 steps 1-5). |
| OPS-01 | D | - | Built (LiveOps.spec 11); playtest AC needs the admin place and a published dev place with 2 servers (owner steps 1-6). |
| OPS-02 | B | G2 | LiveOps.spec 11 pass. Open: AC2 chip, tip, toast, Coins doubled via QA 'liveops boost', ends on time (P+V). Admin-side start needs the admin place. |
| OPS-03 | D | - | Built (LiveOps.spec 11); playtest AC needs the admin place and a published dev place with 2 servers (owner steps 1-6). |
| OPS-04 | D | - | Built (LiveOps.spec 11); playtest AC needs the admin place and a published dev place with 2 servers (owner steps 1-6). |
| OPS-05 | D | - | Built (LiveOps.spec 11); playtest AC needs the admin place and a published dev place with 2 servers (owner steps 1-6). |
| ADM-01 | D | - | Built (AdminGate/AdminActions specs); playtest AC needs the admin place published in the universe, allowlist and a second account (owner). |
| ADM-02 | D | - | Built (AdminGate/AdminActions specs); playtest AC needs the admin place published in the universe, allowlist and a second account (owner). |
| ADM-03 | D | - | Built (AdminGate/AdminActions specs); playtest AC needs the admin place published in the universe, allowlist and a second account (owner). |
| ADM-04 | D | - | Built (AdminGate/AdminActions specs); playtest AC needs the admin place published in the universe, allowlist and a second account (owner). |
| ADM-05 | D | - | Built (AdminGate/AdminActions specs); playtest AC needs the admin place published in the universe, allowlist and a second account (owner). |
| ADM-06 | D | - | Built (AdminGate/AdminActions specs); playtest AC needs the admin place published in the universe, allowlist and a second account (owner). |

## Counts

A 5, B 60, C 4, D 23 (total 92).

So only 5 of the 92 can be marked done now (and only in dependency order). Nearly all of B lack a playtest or visual AC, or a Studio engine run, not code.

## Studio session plan for bucket B (desktop, one Studio owner at a time, QA MCP for multi-client)

Run order follows dependencies. The visual shots of each group go to one opus/high review subagent, and evidence lines need `ref=... judge=... name=1..5 x3+`.

| Group | Setup | Features and ACs | Minutes |
|---|---|---|---|
| G1 Engine spec sweep | 1 Play, 1 client, `QA runTests <spec>` per spec with `catchStop` between (Rar01 first on a fresh Play; QA `weather clear 3600` before exact-coin specs) | ACH-01-AC3, ZON-03-AC2, TRD-02-AC2, QLT-03-AC1/AC2, WTH-02-AC1-3, RAR-01-AC2/3/6, ZON-08-AC1, EXH-02-AC2, ZON-10-AC2, STY-01-AC2, SEC-01-AC2, ZON-05-AC2, ZON-09-AC2, ZON-06-AC3, ZON-02-AC4, CAT-04-AC3, FOL-05-AC4, OVH-03-AC2, HDL-01-AC6, SCAR-04-AC4/5, SCAR-06-AC5/6, SCAR-02/03 engine ACs; plus PetBuilder.spec for BST-00 | 30 |
| G2 Pets panel, Bestiary, pet-meta UI | solo Play, desktop 1365x710 and 1080p | ALB-01-AC5/7/8, FOL-05-AC5, FOL-06-AC5, QLT-02-AC1, TAL-01-AC5, SKL-01-AC7, HDL-01/02 (AC3/AC4, card titles), TTL-01-AC2/4, CNT-02-AC1/6/7, ZON-10-AC3, EXH-02-AC3, HUD-01-AC4, OPS-02-AC2 | 55 |
| G3 Achievements, Style, Secrets, night | solo Play | ACH-02-AC3 (13 steps), STY-01-AC4, SEC-01-AC3, SEC-02-AC2/AC3, ZON-04-AC3, WTH-02-AC6 | 35 |
| G4 Catch and runners | solo Play, honest pace, zones 2, 4, 7, 8 | CAT-03-AC8/AC9 (+AC3 re-check after rev 162b), CAT-04-AC4, ZON-02-AC5 (10 Digger chases), ZON-08-AC3/AC4 (5 min on a sheet), ANM-01-AC4/AC5 (24 pets, <=1.0 ms) | 50 |
| G5 Zone mechanics and tool UI | solo Play | ICE-07-AC2, ZON-05-AC3, ZON-06-AC4, ZON-07-AC3, ZON-09-AC4, OVH-02-AC4/AC6, OVH-03-AC5 | 40 |
| G6 Multi-client | QA MCP `multiplayer_playtest`, 2-3 clients | TTL-01-AC3, RAR-01-AC5, SOC-02-AC3 (+Reduced Motion by unit), STY-01-AC3, OVH-03-AC4 (Frost aura), TRD-01-AC1/3/4, TRD-02 players, SCAR-06-AC8 on the real Heartwood, EVT-01-AC4 (beacon in closed zone) | 55 |
| G7 World and Radiant Scar judged shots | Edit/Play, fixed cameras, `SpatialAudit` + PlacementLint | WLD-01/02/03-AC1, SCAR-01-AC3, SCAR-02-AC1/3/4, SCAR-03-AC1/2, SCAR-04-AC6, SCAR-07-AC1/3/4/5, BST-08-AC3/4, SEC-02-AC3 cameras; run after the owner settles the open world questions (observatory dome, ponds) | 60 |
| G8 Pet art gallery | Edit mode, `tools/studio/pet-gallery.luau`, blind reviews | CNT-01-AC2 (151 species), CNT-02-AC5 (Starfall), BST-01/02/03/04/06-AC2/AC3 | 35 |
| G9 Join, hub, gamepad emulator | Local Server, Controller Emulator | JOIN-01-AC1-3 (desktop), SRV-01-AC5 (as many clients as the machine runs, not 16), PAD-02-AC1-3 | 45 |
| G10 Whole journey | fresh profile, last | ANA-01-AC1 (every funnel step and custom event once, in order) | 15 |

Total about 420 minutes (about 7 h); G1 to G5 and G8 are single-client and could run in about 4 h before the multi-client and world groups.

## Items that need the owner (bucket D, plus C items waiting on a decision)

- Vouchers rev 163 (VOU-01..04): 8 open questions; SHP-01, SHP-02, SHP-03 are restated to vouchers, so they cannot close until the owner decides. Real product ids and prices are an approval.
- Admin place (ANL-01/02, OPS-01/03/04/05, ADM-01..06): the owner creates and publishes the admin place in the game universe, sets the allowlist, optional kill-switch config and RTBF templates (`docs/notes/ADMIN-CONSOLE-164.md` section 4), then a second account is needed.
- PAD-01: owner's physical controller.
- LAUNCH-03: store art; LAUNCH-05: publish/private candidate approval; LAUNCH-01, LAUNCH-02 (16 clients plus phone profile, phone testing deferred), LAUNCH-04 follow the others.
- C items: SCAR-05 (restate the stale ACs for the x3 tree and 2,396-part budget), BST-05 (accept or redo Will-o'-Wisp and Mist Steed art).
- Also open: observatory dome (round or not) and large-pond proposals, which gate the WLD-01..03 judged shots.

## Uncertain points

- Engine ACs are counted proven only where a 2026-12-05/09 report names the test; the other engine ACs are in G1. No full-suite Studio result for 2026-12-09 exists in the reports (only per-spec runs).
- The full offline spec run did not finish here, so offline unit ACs are taken from the AC-tagged specs and the reports, not re-run, except COR-02/03 and the BST-00 set.
- BST-08 and SCAR-04 depend on code merged after the 12-08 plan (SCAR-05 field), checked only by grep.
- `design/features.json` has no evidence for any of the 92; closing needs `game-plan done` evidence lines per AC.
