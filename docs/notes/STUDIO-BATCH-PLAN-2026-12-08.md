# Studio batch plan for Integration 10 (2026-12-08, offline planning)

Goal: close every feature that is built but not yet verified in Studio. Plan status on integration-10:
38/121 done, 83 not done (81 todo, 1 blocked FOL-04, 1 in progress ICE-06). Desktop only; phone and gamepad checks
are deferred by the owner. Nothing here was run in Studio.

**Owner decisions 2026-12-08 (spec rev 155, `design/DECISIONS.md` "spec revision 155"):** (1) a feature may close on
desktop evidence: a phone, Device Simulator preset or gamepad AC gets its desktop result ending "phone deferred by owner
(2026-12-08)"; a `visual` AC still needs a judged desktop shot with its rubric line; the phone and gamepad checks run later
as one separate pass. (2) The world sub-batch (B7-world: WLD-01..03, ICE-07) and every built feature gated by them (B8, the
world-gated rows of B9-B11) run after the queued world pass, not now. (3) The stale AC text below is restated in rev 155.

Sources: `design/features.json`, `design/PROGRESS.md`,
`docs/notes/COORDINATOR-HANDOFF-2026-12-08.md` (`docs/notes/HANDOFF-2026-12-08.md` does not exist), the feature notes
(line numbers below are the "Studio checklist" heading in that note) and `git log` / `tests/` on integration-10.

## Counts

| Class | Count | Features |
|---|---|---|
| Not done | 83 | all below |
| Closable offline (all ACs unit/static/review, evidence ready) | 3 | ECO-01, ECO-03, BST-00 |
| Built + needs Studio (batches B1-B13) | 71 | includes WLD-01..03 (partial) and PAD-01 (owner's real pad) |
| of which after the world pass (decision 2) | 21 | WLD-01..03, ICE-07, ZON-02, ZON-03, ZON-05..09, OVH-02, OVH-03, OVH-05, PAD-02, ACH-02, STY-01, SEC-01, SEC-02, SCAR-02, SCAR-03 |
| Not built (not in this batch) | 9 | SCAR-05, BST-04, BST-07, BST-08, LAUNCH-01..05 |

## How closing works (read before planning agents)

- `tools/game-plan.mjs`: only `start` refuses while another feature is in progress (line 125). `done` has no such check, so
  `done ICE-06 --evidence ...` works at once, and so does `done` on any other feature while ICE-06 is in progress. `validate` rejects a `done` feature whose dependency is not done, so features
  must be closed in dependency order. The batch order below already satisfies that (deps are in the same or an earlier batch).
- Every AC needs an evidence line; a `visual` AC needs `ref=<path|none> judge=<who> <name>=<1..5> x3+` (floor 3, below 4 needs
  `debt`). A phone, preset or gamepad AC gets its desktop result plus "phone deferred by owner (2026-12-08)" (owner,
  rev 155); a `visual` one still needs the judged desktop shot and rubric line. Example:
  `--evidence "SOC-02-AC3=... desktop 1365x710 ... ref=none judge=opus-review readable=4 ... x3; phone deferred by owner (2026-12-08)"`.
- AC and title text is frozen (only a spec revision changes it). Stale AC text found here was restated in spec rev 155
  (`design/DECISIONS.md` "spec revision 155"): CNT-01 title, AC1 (152 species, `Catalog.spec`) and AC3 (six variants);
  ACH-01-AC1/AC2 (52 titles, 55 tiers, 48 non-secret titles: Starstruck and Core Warden were never counted; the "code 51 /
  54" above was before Core Warden); CAT-03-AC1 (78 %-of-walk floor replaced by what `Catch.spec` holds); CAT-03-AC9
  (cut chaser zones 7-8 not gated); ZON-09-AC4 (star shards, Radiant Scar achievements); also ALB-01-AC4 and ANM-01-AC1/AC2
  (152 species).

## Step 0 (before any batch)

1. Offline: refresh sims on integration-10 (`economy_sim --check`, `economy_model`, `bestiary_sim`; economy moved in revs 136,
   150, 151), then close ECO-01 and ECO-03 with the evidence lines in `ECO-01.md` L63 and `ECO-03.md` L190 (refresh the numbers).
2. Rojo serves integration-10 on 34880 (plugin needs the manual Connect). Rebuild the world (`World.BUILD_VERSION` 26 or later).
3. Smoke in Play (the CollectionController compile fix b9338ef was never seen in Studio): client loads, HUD shows, Pets panel and
   Bestiary open, console clean. Then `QA:Invoke("runTests")` full suite; compare with the DOM baseline in `Sandbox/thaw-a-pet/coord/`.
   Specs that load only in Studio: Exhibit, Pets01, `Rar01` (run first on a fresh Play: AC3 reads the server-start fill).
4. Baseline solo checklists that Integration 4-8 indexes (`INTEGRATION-4.md` L47, `-5` L77, `-6` L76, `-7` L109, `-8` L123) still list:
   run each only where a batch below names it.

Per-batch rule: one QA agent (`roblox-qa-engineer`, sonnet/high), one owner of Studio, screenshots to one opus/high visual-review
subagent per batch, checks at player pace across the full matrix (rarities, sizes, first state, end state, timeouts).

## B1 - Ice reservation and shared events (FIRST; Local Server, 2-3 clients, desktop)

| ID | Title | M | Built? | Studio checklist / ACs to prove | Open deps | Phone/pad deferred | Closure |
|---|---|---|---|---|---|---|---|
| ICE-06 | Shared biome blocks with reservation | M2 | yes: `Ice06Engine.spec` 1a2f3a6, merged 1db495b, review fixes c406f1c (spec rev 138-139) | `ICE-06.md` L115 steps 1-10 (2 clients), L175 steps 11-18 (review fixes, helper death, re-freeze window 270 s). AC1 (E+P) | none | none | Studio |
| COR-01 | Core Ice shared event | M3 | yes: `CoThaw.spec` 260a1b4, merge 37f5c84; reworked by COR-02 | `COR-01.md` L43 (where it disagrees with rev 147, `RADIANT-SCAR-147.md` section 8 wins). AC1 (E+P), AC2 (P) | ICE-06 | none | Studio |
| COR-02 | Core Ice rework: strength by players, phases, shares | M3 | yes: `CoreIce.spec` 5aa684b, merge 6f1269a (rev 147) | `RADIANT-SCAR-147.md` L352 (COR-02 Studio checklist). AC4 (E `CoreIceEngine.spec`), AC5 (P, 1 and 2+ clients) | COR-01 | none | Studio |
| SOC-02 | Comet blocks | M3 | yes: `Soc02.spec` 33e59b7, merge 3a2a5d9 | `SOC-02.md` L25 and `COMET-PRIZE.md` L60 (fall, impact, Starfall, prove `comet_impact` / `comet_whoosh`, two clients see one fall). AC1 (E+P), AC2, AC3 (U+E+P+V) | ICE-06 | AC3 667x375 half | Studio; sound ids need proof first |

Order inside: ICE-06 (close it first so `start` works again; `done` never waits on it), COR-01, COR-02, SOC-02.

## B2 - Catching and pets in the world (1 client, desktop)

| ID | Title | M | Built? | Studio checklist / ACs to prove | Open deps | Phone/pad deferred | Closure |
|---|---|---|---|---|---|---|---|
| CAT-03 | Smarter, faster runners | M1 | yes: `Catch.spec` 8abf840 (revs 25-116, QA fixes a36e73c); Studio 2026-12-05 proved 6 of 8 ACs (`HANDOFF.md` L28) | `RUNNER-LOOPS.md` L410 (zones 7-8 rev 116, steps 1-8), `QA-FIXES-2026-12-05.md`. Open: AC4 (replication focus), AC8 (draw lag under jitter), AC9 offline part: `catch_sim --loops --check` (rev 155: cut chaser zones 7-8 printed, not gated) plus the Studio read of close and direct chases (cutting across a zone 7-8 turn is not judged); AC1 restated in rev 155 (`Catch.spec` speed rules) | none | AC3 phone preset half | Studio |
| CAT-04 | Escape styles: Vaulters, Zigzaggers, Blinkers | M3 | yes: `Escape.spec` 1584194 (rev 73) | `RUNNERS-73.md` L73 plus the Blinker/Vaulter rows of `RUNNER-LOOPS.md`. AC3 (E, 16 runners under 1.6 ms), AC4 (P+V: vault arc, blink shimmer, no edge arrow) | CAT-03 | AC4 phone preset half | Studio |
| FOL-04 | Huge followers shrink while moving | M2 | yes: `FollowRest.spec` e27de6e (rev 72), fixes 12a02f6; status blocked | `FOL-04.md` L17 steps 1-9; only three items missing: camera turn while standing, a mix with one huge pet, runner clip in frame. AC3 (P+V) | none | AC3 Galaxy A06 half | Studio (about 5 min) |
| CNT-01 | 152 distinct species with canonical models (rev 155 title) | M3 | yes (code): `Catalog.spec` a11de57 now pins 152, `PetBuilder.spec` | none - needs one: AC2 (V) no twin species at phone scale for all 152, judged from `tools/studio/pet-gallery.luau` sheets (all body plans), plus `NIGHT-EYE-145.md` L78 for Glimmeye (#121). AC1 and AC3 restated in rev 155 (`Catalog.spec`, `PetBuilder.spec` pass offline) | none | AC2 judged at 64 px render, not on a device | Studio gallery + judge |
| JUI-01 | Rarity-escalated reveal and rare-find banner | M3 | yes: `Jui01.spec` 4a85aec | `JUI-01.md` L76. AC1 (P): Common <= 1.6 s, Divine <= 3.5 s, skippable after first time, Mythic+ banner to all clients once (second client) | CNT-01 | none | Studio |
| ANM-01 | Pet animations per body family | M3 | yes: `PetAnim.spec` 7644943, PivotOffset fix e0d0e44, `PetAnimController.ENABLED = true`; AC1/AC2 restated to 152 species in rev 155 | `ANM-01.md` L83 (QA grants one small and one large species per family; `PetAnimQA budget`). AC4 (P+V), AC5 (E+P: 24 pets/frame, <= 1.0 ms median) | CNT-01 | AC4 phone frame, AC5 low-end phone profile and 16 players | Studio |

## B3 - Thaw tool, overheat and sound (1 client, a second for beam audio; desktop, real mouse)

| ID | Title | M | Built? | Studio checklist / ACs to prove | Open deps | Phone/pad deferred | Closure |
|---|---|---|---|---|---|---|---|
| TRC-03 | Thaw rev 105: wider cracks, slip grace, instant weak layers, gamepad cursor | M1 | yes: `TracePath.spec` 8cf1a7c; later revs 115, 121, 125, 149 | `CRACKS-WIDE.md` L164, `BEAM-MODES.md` L163, `THAW-FEEL.md` L63 (steps 1-11). AC5 (P), AC6 (V), AC9 (P+V) | none | AC5 touch and gamepad, AC6 and AC9 phone shots | Studio |
| TRC-04 | Thaw rev 115: thin proportional seams, longer lines | M1 | yes: `SeamLayout.spec`, merge in Integration 6 | `OWNER-LOOK-FIXES.md` L138 steps 1-10. AC6 (V+P) fixed cameras, small and large blocks | TRC-03 | AC6 667x375 cameras | Studio |
| OVH-01 | Overheat meter: errors, zone capacity, failure, cooldown | M3 | yes: `Overheat.spec` c83d423, merge 7c8d2c7; rev 149 aa9af11 (cleared ice counts as a miss) | `OVH-01.md` L68, `HEAT-ACCESS.md` L111 steps 1-6, `OVERHEAT-CLEARED-149.md` L64 steps 1-8. AC3 (E, 2 clients), AC4 (E), AC5 (E), AC7 (U+P) | TRC-03 | none | Studio (overheat matrix per zone and mode) |
| OVH-04 | Strong tools on weak ice: brittle stroke, shatter press | M3 | yes: `OverheatEngine.spec`, merge 7c8d2c7 | `OVH-01.md` L68 (part A covers OVH-04/05). AC2 (E), AC3 (P+V) | OVH-01, TRC-03 | AC3 phone half | Studio |
| AUD-01 | Music and sound effects | M3 | yes: `Aud01.spec` 2bfc430 (other beams, event theme); feel bank unproven (51 feel roles, 5 thaw ids `verified = false`) | `AUD-01.md` L35 (3 clients), `FEEL.md` L203, rev 125 five sound ids probe (`INTEGRATION-8.md` L123 item 2). AC1 (E), AC2 (P) | none | none | Studio + a listen |
| PSND-01 | Pet sounds: one follow, one base | M3 | yes: `PetSounds.spec` 8c79fdb (rev 132) | `PET-SOUNDS-132.md` L49 (ids pet_follow 127044427614984, pet_show 9114175929 to prove). AC3 (E+P) | AUD-01 | pad cases of AC3 | Studio |

Also in B3: `HUD-HEAT-NOTES.md` L31 (Heat pill) and the Heat flame icon redraw bc35d51.

## B4 - Bestiary, titles, achievements engine, variants, rare rest, active play (1 client + 2 clients for tags and rare rest; desktop)

| ID | Title | M | Built? | Studio checklist / ACs to prove | Open deps | Phone/pad deferred | Closure |
|---|---|---|---|---|---|---|---|
| ALB-01 | Bestiary: one dex screen, research | M2 | yes: `Album.spec` 9a47583; Studio 2026-12-04 passed most steps (`ALB-01.md` L109-L175) but AC7 judge scored 3 and later fixes were never seen; rev 148 (152 species) and 151 (Embers removed) came after | `ALB-01.md` L70 (re-run after rev 151), `REMOVE-EMBERS-151.md` L93 steps 1-7, `BESTIARY-RESEARCH.md` L60. AC7 (V) needs a fresh judged set; AC8 (U+P+V) Ember-free header; AC4 restated to 1-152 in rev 155 (`Album.spec` passes offline) | none | AC6-AC8 phone and tablet presets | Studio |
| CNT-02 | Variants: visual size, Frost/Golden/Crystal, stars | M3 | yes: `Cnt02.spec` b806c05, revs 122, 130 | `CNT-02.md` L62, `VARIANT-VISUAL.md` L32, `EMBER-EXHIBIT-JAW.md` L47 part A (exhibit real size; skip the Ember parts, removed in rev 151). AC1 (P+V), AC5 (Starfall), AC6, AC7 | CNT-01, ALB-01 | AC5 667x375 half | Studio |
| TTL-01 | Titles: earn, equip, show | M2 | yes: `Titles.spec` 22e18f6, review fixes a7fe9e0 | `TTL-01.md` L48. AC2 (P+E), AC3 (2 clients: overhead tag, chat prefix), AC4 (V+P) | ALB-01 | AC4 phone half | Studio |
| ACH-01 | Achievements: engine, list, rewards, data v4 | M3 | yes: `Achievements(Engine).spec` afea40d, merge 238f362 | `ACH-01.md` L106, `REMOVE-EMBERS-151.md` step 3 and 7. AC3 (E) | TTL-01, ALB-01 | none | Studio (AC3); other ACs offline with evidence; AC1/AC2 restated in rev 155 (52 titles, 55 tiers, 48 non-secret; `Achievements.spec` passes offline) |
| RAR-01 | Rare rest with a beacon | M3 | yes: `Rar01.spec` 33e59b7, merge 3a2a5d9 | `RAR-01.md` L34 (run `Rar01.spec` first on a fresh Play). AC2 (E), AC3 (U+E), AC5 (P+V, two clients), AC6 (U+E) | ECO-03 (offline, Step 0), ICE-06, ALB-01 | none | Studio |
| QLT-02 | Spark in the Pets panel only; Keep best, titles | M3 | yes: `Qlt02.spec` 656940f, review 92ed78e, rev 152 declutter ab3b2a8 changed the panel | `QLT-02.md` L54, `PETS-PANEL-DECLUTTER.md` (visual; no steps: reuse its fixed views). AC1 (V+P), AC2 (E), AC5 (P+V) | ALB-01, CNT-02, TTL-01, JUI-01 | AC1 667x375, AC5 low-end phone profile | Studio |
| ZON-10 | Zone species gate | M2 | yes: `ZoneGate.spec` 1b2402a (rev 150) | `ACTIVE-PLAY-150.md` L127 steps 1-5 and 8. AC2 (U+E), AC3 (P+V: "N / 4 species" on the barrier ice) | ALB-01 | none | Studio |
| EXH-02 | Active play: exhibit income x1.25 for 3 min | M2 | yes: `Activity.spec` 1b2402a (rev 150) | `ACTIVE-PLAY-150.md` L127 steps 6-8. AC2 (E), AC3 (P+V: chip in the boost row, gaps, 180 s end) | none | none | Studio |

Also in B4: `WISHLIST.md` (3 clients, Bestiary wishlist toggle).

## B5 - Trade, shop and analytics (2 clients; desktop)

| ID | Title | M | Built? | Studio checklist / ACs to prove | Open deps | Phone/pad deferred | Closure |
|---|---|---|---|---|---|---|---|
| TRD-01 | Trade invitations, offers, confirmations | M4 | yes: `Trade*.spec` 768e3d2 | `TRD-01.md` L57 (AC4) and L78. AC1 (P, 2 clients), AC3 (P+U), AC4 (U+P) | ALB-01 | none | Studio |
| TRD-02 | Durable trade commit and recovery | M4 | yes: `TradeJournal.spec` 768e3d2 | `TRD-02.md` L53. AC2 (E, players) | TRD-01 | none | Studio |
| QLT-03 | Spark in trades and paid grants | M4 | yes: `Qlt03.spec` d1d146e (Thaw Charge removed in rev 128) | `QLT-03.md` L37. AC1 (E), AC2 (U+E), AC3 (review) | TRD-01, TRD-02, SHP-01 | none | Studio; AC3 is a review |
| SHP-01 | Products, passes, idempotent receipts | M4 | yes: `Products.spec` 14afcba, rev 128 removed pet sales; placeholder product ids, nothing created on Roblox | `SHP-01.md` L159. AC1 (U+E), AC2 (E), AC3 (U+E). Real product ids and prices are an owner approval, not an agent task | none | none | Studio with placeholder ids |
| SHP-02 | Shop screens and contextual offers | M4 | yes: `Shop.spec` deb972d | `SHP-02.md` L109. AC1 (P), AC2 (P) | SHP-01 | none | Studio |
| SHP-03 | Server festival and VIP daily | M4 | yes: `ShopEngine.spec` deb972d | `SHP-03.md` L60 (two clients for the festival). AC1 (E) | SHP-01 | none | Studio |
| ANA-01 | Funnel and economy events wired | M4 | yes: `ThawRejects.spec` df70306 (ThawRejected only; the rest is hooks) | `ANA-01.md` L30 plus a whole-journey run (every funnel step and custom event once, in order). AC1 (P). Run last in the batch | TRD-01, SHP-01 | none | Studio |

## B6 - Pets panel, followers and pet meta (1 client, desktop first; Pets panel after rev 152)

| ID | Title | M | Built? | Studio checklist / ACs to prove | Open deps | Phone/pad deferred | Closure |
|---|---|---|---|---|---|---|---|
| FOL-05 | Quick follow: strip, toggle, one-step swap | M3 | yes: `QuickFollow.spec` 71be05a, merge b6fd102 | `QUICK-FOLLOW.md` L41 steps 1-6, `PETS-PANEL-DECLUTTER.md`. AC4 (E), AC5 (P+V) | QLT-02 | AC5 667x375 and gamepad | Studio |
| FOL-06 | Pet builds, Active on top | M3 | yes: `Loadouts.spec` 0496841, merge in Integration 9 | `PET-LOADOUTS-133.md` L62. AC4 (E), AC5 (P+V; the spec itself says desktop first, phone and gamepad deferred) | FOL-05 | AC5 phone and gamepad | Studio |
| TAL-01 | Talents: Epic-or-rarer pets give a bonus on show | M3 | yes: `PetMeta.spec` 05b4c5b; Studio evidence 2026-12-05 for AC1-4, 6 (`PET-META.md` L215) | open AC5 only: Bestiary L4 abilities line on screen, panel text after rev 152 (`PET-META.md` L247, `PETS-PANEL-DECLUTTER.md`). Re-run `PetMeta`/`PetMetaEngine` | ECO-03 (offline) | AC5 phone text size | Studio (small) |
| SKL-01 | Follower skills | M3 | yes: `SkillFx.spec` 67dbf69; Studio evidence 2026-12-05 for AC1-6, 8 (`PET-META.md` L282) | open AC7: Keen nose marker at 20/50/90/150 studs, Sure-foot puffs on snow (`PET-META.md` L396, desktop camera) | TAL-01 | AC7 phone frame | Studio (small) |
| HDL-01 | Huddles (hidden sets) | M3 | yes: `Huddles.spec` d7af100, rev 129 synergies | Studio evidence 2026-12-05 for AC1-5; AC6 (rev 129 Put on base / Show best) needs `SYNERGY-KINDS.md` L69 steps 1-7. AC6 (U+E) | TAL-01, ECO-03 | none | Studio (AC6) |
| HDL-02 | Huddles: reveal card and tab | M3 | yes: `Huddles.spec` d7af100 | Studio evidence 2026-12-05 for AC1-3; AC4 (card titles "Synergy unlocked!/active!", rev 129) via `SYNERGY-KINDS.md` L69. AC2 (U+V) iPad/1080p desktop frames | HDL-01, TTL-01, JUI-01 | AC2 and AC3 phone frames | Studio (small) |

Also in B6: `PET-SOUNDS-132.md` base-build tell (`Exhibit.tellSet`), `NIGHT-EYE-145.md` Pets panel steps if not done in B2.

## B7 - World final pass, ice looks, weather (1 client)

Owner 2026-12-08 (rev 155, decision 2): **WTH-02 and ZON-04 run now** (not world-gated). **B7-world (WLD-01..03, ICE-07)
runs after the queued world pass**, not now (houses at player scale, observatory bridge, lava nook, Amber follow-ups), and so
does every built feature gated by WLD-01..03: all of B8, the rows marked "after the world pass" in B9-B11.

| ID | Title | M | Built? | Studio checklist / ACs to prove | Open deps | Phone/pad deferred | Closure |
|---|---|---|---|---|---|---|---|
| WLD-01 | Lobby: Thawing Square final pass | M3 | partial: lobby built and judged through revs 2-142 (`HUB-PENS.md`, rev 142 pens), no WLD evidence | none - needs one: AC1 (P+V): avatar reaches all 16 bases, south promenade, Core Ice crater, zone 1 gate; PlacementLint 0, SpatialAudit clean, hub-spawn shows first block silhouette. Use the `HUB-PENS.md` L57 camera table and `PLAYERS-16.md` L114 steps 1-3 | none | none | Studio + judge |
| WLD-02 | Zones 1-4: frozen look, landmarks, barriers | M3 | partial: Birch..Grotto built and linted; Forge cave/Amber quarry revs 140-146 | none - needs one: AC1 (V+P): entry shot of each zone with UI hidden, a judge names the zone and calls it frozen; bounds hold; PlacementLint 0; SpatialAudit clean (LogicLint advisory) | WLD-01 | none | Studio + judge |
| WLD-03 | Zones 5-8: frozen look, landmarks, barriers | M3 | partial: Forge rail 134, observatory 135, Radiant Scar 143/147 built | none - needs one: same AC1 for zones 5-8; pick up `FORGE-RAIL-134.md` L258, `SANCTUM-137.md`, `AMBER-QUARRY-146.md` open debt | WLD-02 | none | Studio + judge |
| ICE-07 | Zone ice looks, class seams, low graphics | M3 | yes: `Seams.spec` 8c9dde0, merge 7424b35 | `ICE-07.md` L57, `SILHOUETTE-LOD.md` L54 steps 1-5. AC2 (V): pet silhouette visible through the ice, every body plan | ICE-06, WLD-03 | none | Studio |
| WTH-02 | Weather effects apply on the server | M3 | yes: `Wth02.spec` d7049a2, merge 3a2a5d9 | `WTH-02.md` L33 (QA `weather clear 3600` before exact-coin suites; per-weather checks). AC1-3 (E), AC6 (U+P) | ICE-06, CNT-02, ECO-01 (offline) | AC6 controller case | Studio |
| ZON-04 | Night and Aurora species | M3 | yes: `Aurora`/`Conditions.spec` 599e86e | `ZON-04.md` L54, `CLOUDS-2026-12-05.md` L64, `AURORA.md` gates. AC3 (P+V) | WTH-02, CNT-01, ALB-01 | none | Studio |

After ZON-04 (offline): close BST-00 (deps CNT-01, ALB-01, ZON-04; none world-gated, so it does not wait for B7-world).

## B8 - Zone mechanics (1 client, desktop; zones 2, 5, 6, 7, 8 and the Sanctuary) - after the world pass (every row)

| ID | Title | M | Built? | Studio checklist / ACs to prove | Open deps | Phone/pad deferred | Closure |
|---|---|---|---|---|---|---|---|
| ZON-02 | Zone levers: seam styles, tolerance, Diggers | M3 | yes: `Seams.spec` 8c9dde0 (rev 92), Diggers rev 73 | `ZON-02.md` L47. AC4 (U+E), AC5 (P+V: 10 Digger chases in Amber) | ICE-07, CAT-03 | AC5 phone playtest | Studio |
| ZON-03 | Zone achievements | M3 | yes: restated to achievements (merge 238f362) | `ZON-03.md` L68 and L87 evidence. AC2 (E) | ZON-02, ZON-04, ACH-01 | none | Studio (AC2) |
| ZON-05 | Coral shell blocks | M3 | yes: Seams merge 7424b35 | `ZON-05.md` L45. AC2 (U+E), AC3 (P+V, Coral) | ZON-02, ZON-03 | AC3 phone | Studio |
| ZON-06 | Forge warm vents | M3 | yes: `Vents.spec` 6d45df4, `Power.spec` | `ZON-06.md` L59. AC3 (U+E), AC4 (P+V: Thaw focus in the Forge) | ZON-02, ZON-03, WLD-03 | AC4 phone and gamepad | Studio |
| ZON-08 | Polar slick ice and sliding pets | M3 | yes: `Slick.spec` 951b70a, merge 3a2a5d9 | `ZON-08.md` L24, `RUNNER-LOOPS.md` zones 7-8. AC1 (U+E), AC3 (P+E, 5 min on a sheet), AC4 (V) | ZON-02, ZON-03, CAT-03, WLD-03 | AC3 phone half, AC4 judged at phone size | Studio |
| ZON-09 | Radiant Scar rite seams and star shards | M3 | yes: Seams merge 7424b35, shards in SCAR-02 | `ZON-09.md` L54. AC2 (E), AC4 (P+V: rite block, star shards viewed from the zone entry; AC4 restated in rev 155: star shards and the Radiant Scar achievements "Thaw a rite block" / "Light a star shard") | ZON-02, ZON-03, ALB-01, TTL-01, WLD-03 | AC4 phone | Studio |

## B9 - Co-thaw, power modes, tool stats, gamepad hints (2-3 clients for co-thaw; Controller Emulator) - after the world pass (every row)

| ID | Title | M | Built? | Studio checklist / ACs to prove | Open deps | Phone/pad deferred | Closure |
|---|---|---|---|---|---|---|---|
| ZON-07 | Co-thaw and the Grotto glow | M3 | yes: `CoThaw(Engine).spec` 0a0a858, merge 37f5c84 | `ZON-07.md` L45 (3-4 clients). AC1 (E, multi-client), AC3 (P+V, Low effects off/on) | ICE-06, ZON-02, ZON-03, WLD-03 | AC3 phone | Studio |
| OVH-02 | Power modes Low/Normal/Overdrive, tool cluster | M3 | yes: `Power.spec` 0c58572, merge in Integration 5 | `OVH-02.md` L88, `BEAM-MODES.md` L163. AC2 (E), AC4 (U+E, keyboard 1/2/3), AC6 (P+V) | OVH-01, ZON-03, TRC-03 | AC4 gamepad, AC6 667x375 and gamepad | Studio |
| OVH-03 | Tool stats: rows, pet talents, huddles | M3 | yes: `Ovh03.spec` 7bf308c, merge 9db8f51 | `OVH-03.md` L109 steps 1-5, `SYNERGY-KINDS.md` L69 (prices). AC2 (U+E), AC4 (E, 3 clients, Frost aura rings), AC5 (P+V) | OVH-01, OVH-02, TAL-01, SKL-01, HDL-01, ECO-03, TRC-03 | AC5 667x375 | Studio |
| OVH-05 | Overheat with co-thaw and Core Ice | M3 | yes: `OverheatEngine.spec`, merge 7c8d2c7 | `OVH-01.md` L68 (co-thaw overheat, 3 clients). AC1 (E), AC2 (E) | OVH-01, OVH-02, ZON-07, COR-01 | none | Studio |
| PAD-02 | Gamepad glyph hints, menu discoverability | M4 | yes: `PadHints.spec` fe5c750, merge 95c75f1 | `PAD-HINTS.md` L89 steps 1-9c with the Controller Emulator (`PadQA state`); step 10 is PAD-01 (owner's pad). AC1 (U+V), AC2 (U+P), AC3 (U+V) | OVH-02 | emulator only; TV view is a desktop preset | Studio (emulator) |

## B10 - Achievements panel, Style wardrobe, secrets (1 client, 2 for Style beams; desktop) - after the world pass (every row)

| ID | Title | M | Built? | Studio checklist / ACs to prove | Open deps | Phone/pad deferred | Closure |
|---|---|---|---|---|---|---|---|
| ACH-02 | Achievements panel, rail button, toast | M3 | yes: `AchievementsUi.spec` da67c9b | `ACH-02.md` L75 steps 1-13 (desktop 1365x710 and 1080p; gamepad step 9 by emulator). AC3 (V+P) | ACH-01, ZON-03 | AC3 phone, iPhone, Galaxy, iPad frames | Studio |
| STY-01 | Style: beam looks, pen decor, wardrobe | M3 | yes: `Style.spec` 18a988e; rev 149 beam look from the first frame | `ACH-02.md` steps 10-13 and `OVERHEAT-CLEARED-149.md` L64 steps 5-8. AC2 (E), AC3 (P+V, A and B clients), AC4 (U+V) | ACH-01, TTL-01, AUD-01, WLD-01 | AC3/AC4 phone half | Studio |
| SEC-01 | Secrets: server-checked finds, chains | M3 | yes: `Secrets.spec` c860e31, merge 43866eb | `SEC-01.md` L75 steps 0-8 (19 anchors, `Missing_* = 0`, finds by rule, dig secret, no client leak). AC2 (E), AC3 (U+V) | ACH-01, ACH-02, ZON-02 | AC3 phone half | Studio |
| SEC-02 | Secret props in the hub and zones | M3 | yes: `SecretsEngine.spec` c860e31 | `SEC-01.md` L75 (cameras per prop, SpatialAudit; `tools/studio/secret-views.luau`). AC2 (P), AC3 (V) | SEC-01, WLD-01..03 | none | Studio |

## B11 - Radiant Scar (zone 8 world and events; 1 and 2+ clients, desktop) - SCAR-01, SCAR-04, SCAR-06 now; SCAR-03, SCAR-02 after the world pass

| ID | Title | M | Built? | Studio checklist / ACs to prove | Open deps | Phone/pad deferred | Closure |
|---|---|---|---|---|---|---|---|
| SCAR-01 | Rename every player-facing name | M3 | yes: `RadiantName.spec` e0fe5ef, merge 7b10934 | none - needs one: AC3 (P) every surface (zone card, barrier sign, Bestiary, achievements, chip, toasts, QA) reads "Radiant Scar", no clipped text; list = rename map `RADIANT-SCAR-147.md` L19 | none | none | Studio |
| SCAR-04 | Heartwood gate: 70 % rule, bounds, open stamp | M3 | yes: `Heartwood.spec` a245728, 70 % d53379b | `RADIANT-SCAR-147.md` L512. AC4, AC5 (E), AC6 (P) | ALB-01 | none | Studio |
| SCAR-03 | Polar gate wall bloom | M3 | yes: `World.spec`, e38c177 (61 parts, build 26); visual round 3 "partial" | none - needs one (only the "Checks" in `RADIANT-SCAR-147.md` L736 section 12): AC1 (E) 35-60 patches on the Polar face, no Light/Neon, <= 70 parts; AC2 (V) reads as creeping bloom, no row/grid/mirror | WLD-03 | none | Studio + judge |
| SCAR-06 | Great Ice: Heartwood chapter-end event | M3 | yes: `GreatIce(Engine).spec` c46bfb2, merge 35d65b7 | `RADIANT-SCAR-147.md` L697. AC5, AC6 (E, players), AC8 (P, 2 clients) | SCAR-04, COR-02 | none | Studio |
| SCAR-02 | Radiant Scar part 1: crater, star-core, shards | M3 | yes: build 26, e38c177/37fe611; visual round 3 A/B/E/F "partial" | none - needs one (section 12 L736 has the cameras in `Sandbox/thaw-a-pet/scar-crater/`): AC1 (E) 8 SunRay parts, no old models; AC3 (E) budgets; AC4 (V) crater reads as an impact, shards uneven | WLD-03, ZON-09 | none | Studio + judge |

## B12 - Bestiary 148 art gallery (Edit-mode gallery in Studio, opus/high blind reviews)

All five were judged on offline renders (`tools/pet-audit`); each note says the Studio batch must repeat the check in Studio
(glass sorting, neon heart, small details at 64 px) with an independent read. Use `tools/studio/pet-gallery.luau`. AC1/AC3-unit parts
are offline-done.

| ID | Title | M | Built? | Studio checklist / ACs to prove | Open deps | Phone/pad deferred | Closure |
|---|---|---|---|---|---|---|---|
| BST-01 | Batch A: six zone slimes | M3 | yes: 8aeea94, review r2 fc74a07 (PASS, low notes) | none - needs one (note `BESTIARY-148-A.md` L89): AC2 (V+review) six slimes cute, readable at card/64 px, in Studio | BST-00 | AC2 phone size via 64 px render | Studio gallery + blind review |
| BST-02 | Batch B1: living objects, Clockwork Centipede | M3 | yes: 89c692f | none - needs one: AC2 (V+r), AC3 (U+V) fx parts (jar beads, mimic tongue, wind key) | BST-00 | none | Studio gallery + blind review |
| BST-03 | Batch C: infected woodland (Hallow kit) | M3 | yes: 7b68fc4, round 5 f7c8cde (passed blind review r5) | none - needs one: AC2, AC3 (V+r) in Studio | BST-00 | none | Studio gallery |
| BST-05 | Batch D: spirits, plants, Mist Steed | M3 | partial: ebe627a; Will-o'-Wisp and Mist Steed failed the 3 allowed rounds (`BESTIARY-148-D.md`) | none - needs one: AC2 (V+r), AC3 (U+V); another art round for the two first | BST-00 | none | Studio + one more art round |
| BST-06 | Batch E: six critters | M3 | partial: ea89f76; Orrery Beetle fix unjudged | none - needs one: AC2 (V+r), AC3 (V) crown, ball, lure stalk, orrery ring | BST-00 | AC3 touch half | Studio gallery + blind review |

## B13 - Join, hub scale, hardware (last; mostly device-bound)

| ID | Title | M | Built? | Studio checklist / ACs to prove | Open deps | Phone/pad deferred | Closure |
|---|---|---|---|---|---|---|---|
| SRV-01 | 16 players: 16-pen hub, nearest-gate pens, crowd slots | M3 | yes: `Players16.spec` b0df137, merge aac9d7c; pens redone in rev 142 (`HubPens.spec`) | `PLAYERS-16.md` L114, `HUB-PENS.md` L57, `OUT-OF-WORLD.md` L102. AC5 (P+V; Local Server with as many clients as the machine runs, dev place Max Players 16) | none | none | Studio (WLD-01 shares the hub cameras) |
| JOIN-01 | Join loading cover, correct first HUD frame | M4 | yes: `JoinCover.spec` 797d58a, merge 6cc2c8b; min cover time 1 s (owner) not built | `JOIN-LOADING.md` L48 steps 1-8 (written phone first; desktop 1970x1100 with the `[Hud] top strip waits` line, Reduced Motion, slow network, 15 s timeout, respawn). AC1 (U+V), AC2 (U+P), AC3 (U+V) | none | AC1 phone, tablet, TV frames | Studio (desktop part) |
| PAD-01 | Gamepad Thaw focus on a physical controller | M4 | yes: ICE-03 code, moved here in rev 16 | `PAD-HINTS.md` step 10 (owner's real pad). AC1 (P) | none | whole AC (needs hardware) | Owner session only |

## Not in this batch (not built or not agent-closable)

| ID | Title | M | Why | Needed first |
|---|---|---|---|---|
| SCAR-05 | The Heartwood: area, giant tree, roots, field | M3 | not built: no commit; queued Studio task 6 (`RADIANT-SCAR-147.md` section 10) | SCAR-04, SCAR-02 merged and verified (B11) |
| BST-04 | Batch B2: golems and Scar's armoured beasts | M3 | not built (no commit after BST-00 registration) | BST-03 (B12), then art rounds |
| BST-07 | Mimic twist: Mimic Crate hides among decoys | M3 | not built (`mimic_crate` species exists; no twist code or tests) | BST-00, ZON-02 |
| BST-08 | Inner-part species: rolls and Bestiary line | M3 | not built (`area` hook only, rolls pass "") | ZON-09, SCAR-05 |
| LAUNCH-01 | Security, data, purchase review clean | M4 | final review gate, not a Studio check | all of M4 closed (TRD-02, SHP-03, ANA-01, COR-01) |
| LAUNCH-02 | Performance budget with 16 players | M4 | needs 16 clients and the low-end phone profile; not buildable now | LAUNCH-01; phone testing deferred |
| LAUNCH-03 | Store page assets | M4 | art deliverable, not built | WLD-03, JUI-01 |
| LAUNCH-04 | Fresh-player full journey | M4 | final playtest | LAUNCH-01, -02, PAD-01 |
| LAUNCH-05 | Release report and private candidate | M4 | final report; publishing needs owner approval | LAUNCH-03, -04 |

## Cross-cutting revision checklists (not plan features; run inside the named batch)

| Checklist | Batch |
|---|---|
| `THAW-FEEL.md` L63, five sound ids proof, `HEAT-ACCESS.md` L111, `OVERHEAT-CLEARED-149.md` L64, `HUD-HEAT-NOTES.md` L31 | B3 |
| `FEEL.md` L203 (feel bank, 51 roles silent), `PET-SOUNDS-132.md` L49 | B3 |
| `REMOVE-EMBERS-151.md` L93, `VARIANT-VISUAL.md` L32, `EMBER-EXHIBIT-JAW.md` L47 (exhibit size part only), `WISHLIST.md` | B4 |
| `PETS-PANEL-DECLUTTER.md` (3 review rounds, phones not verified), `SYNERGY-KINDS.md` L69, `QUICK-FOLLOW.md` L41 | B4 / B6 |
| `FORGE-RAIL-134.md` L258, `AMBER-QUARRY-146.md`, `SANCTUM-137.md`, `HUB-PENS.md` L57, `SILHOUETTE-LOD.md` L54 | B7 (before the WLD judges) |
| `NIGHT-EYE-145.md` L78 (Glimmeye) | B2 |
| `INTEGRATION-3.md` L82, `FIXES-R4.md` L28, `FIXES-R5.md` L42, `AUDIT-B-QA.md` L16 | Step 0 baseline, only where not covered above |

## Ambiguities and owner calls

1. Phone-only ACs: `done` needs evidence for every AC. About 30 features have an AC that names a phone frame, a Device Simulator
   preset or a gamepad (column "Phone/pad deferred"). Proposal: record desktop evidence with the text "phone deferred by owner
   2026-12-08" on `playtest`/`engine` ACs; `visual` ACs still need a judged desktop shot with a rubric line. Owner to confirm,
   or those features stay open until the phone pass.
   **Resolved (owner 2026-12-08, rev 155):** confirmed for every phone, preset or gamepad AC: desktop evidence ending "phone
   deferred by owner (2026-12-08)"; visual ACs need the judged desktop shot; the phone and gamepad checks are one later pass.
2. WLD-01..03 gate half the plan (ICE-07 -> ZON-02..09 -> OVH-02/03/05, SEC-02, SCAR-02, ACH-02 chain) but the world is still
   changing (houses at player scale, observatory bridge, lava nook, Amber follow-ups). Run B7 after that work, or accept debt.
   **Resolved (owner 2026-12-08, rev 155):** B7-world (WLD-01..03, ICE-07) and the 17 other built world-gated features
   (Counts table) run after the queued world pass; WTH-02 and ZON-04 run now.
3. Stale AC text (CNT-01-AC1, ACH-01-AC1/2, CAT-03-AC1) needs a spec revision before honest evidence; CAT-03-AC9 (zones 7-8
   cut chaser) needs the owner's call from the Studio clip.
   **Resolved (owner 2026-12-08, rev 155):** all restated (see "How closing works"); for AC9 the owner chose to match the game
   as it is (the cut chaser's zone 7-8 loop and orbit cells are printed, not gated) rather than change the runners. Also
   restated: CNT-01-AC3, ZON-09-AC4, ALB-01-AC4, ANM-01-AC1/AC2.
4. ECO-01/ECO-03 evidence lines were written under older spec revisions (55-60, 100); the sims must be re-run and the numbers
   refreshed (rev 136 thaw x2 and refit, rev 150, rev 151). PET-META Studio evidence (2026-12-05) predates revs 106, 129, 152.
5. SHP-01 and SHP-02 can only be proven with placeholder product ids; creating real products or prices is an owner approval.
6. BST-05 and BST-06 contain species that failed or were not judged; B12 cannot close them without one more art round each.
7. PAD-01 and the phone halves of JOIN-01, ANM-01, QLT-02 and LAUNCH-02 stay open until the owner lifts the phone deferral
   or runs the pad. Rev 155: JOIN-01, ANM-01 and QLT-02 may now close on desktop evidence (decision 1); PAD-01 (the whole
   feature is a physical controller) waits for the later phone and gamepad pass; LAUNCH-02 is not built.
