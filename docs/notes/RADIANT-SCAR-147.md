# Radiant Scar, the Heartwood, the Great Ice and the Core Ice rework (spec revision 147)

Owner decisions of 2026-12-08: `design/owner-input/2026-12-08-sanctum-expansion.md` (verbatim there), name "Radiant Scar" chosen by the owner. Rules: GAME_SPEC R12, R13, R34, R35, R46, R47, §3, §4, §5, §7, §8, §11–§14. Reversible calls and owner questions: `design/DECISIONS.md` "spec revision 147". Plan: COR-02, SCAR-01 to SCAR-06 (ZON-09 renamed). Aligned with rev 148 (`spec/bestiary-148`): the Heartwood is its inner area (`area = "inner"`), and the 75 % leaves out its 4 inner-only species (owner decision, 2026-12-08).

Offline spec work: no Studio, nothing built. Every number below is a design target or a model result, not a measurement.

## 1. What changes, in one screen

| Owner decision | Design | Rule / feature |
|---|---|---|
| Rename the zone | Radiant Scar on every player-facing text; id `sanctum` and every other id stay | SCAR-01 |
| Remove the monument, a crater in its place, keep the hanging shards | Crater of the star-core; the 8 Sun Gate rays become 8 star shards over it; the part 1 heart tree goes | R34, §7, SCAR-02 |
| Holy patches on the wall before the entrance | Static creeping bloom patches on the Polar face of the Polar–Scar wall | §7, SCAR-03 |
| A second part, opened at 75 % of the Overworld (owner: the set is every species outside the inner area) | The Heartwood = rev 148's inner area (part id `inner`), 300 × 340 behind the Scar; ceil(0.75 × set) found (spec rev 154: ceil(0.70 × set)), checked live, never re-locks | R46, SCAR-04 |
| Exactly one big tree, no hints of future zones | One original blocky tree about 210 studs, climbable roots, Persistent | §7, SCAR-05 |
| A great random ice block by the tree, no server hopping | The Great Ice: occupied-time memoryless clock, 10 min presence, 2 a day, Radiant Legendary+ pet | R47, SCAR-06 |
| Core Ice stays but is fixed | Strength by players, phases, shared progress, share reward, Core Warmth | R12, COR-02 |

## 2. Names and the rename map

Internal ids do not change: the biome id `sanctum`, the achievement ids `sanctum.*`, the title id `sunkeeper`, the analytics zone fields, the `SunRay` tag and `SunGateLogic`. Renaming the id would migrate `zones`, `album`, `emberZones`, achievement records, dashboards and tests for no player-visible gain.

| Where | Before | After |
|---|---|---|
| `Config/Biomes` name (barrier sign, Bestiary, achievements page, every zone label) | Sanctuary of the First Thaw | Radiant Scar |
| Title `sunkeeper` (UiText) | Sunkeeper | Starkeeper |
| `sanctum.legendary` | Temple Treasure / "...in the Sanctuary" | Radiant Treasure / "Catch a Legendary or better pet in the Radiant Scar" |
| `sanctum.large5` | Terrace Five / "...in the Sanctuary" | Crater Five / "Thaw 5 Large blocks in the Radiant Scar" |
| `sanctum.catch80` | Sanctuary Regular | Scar Regular / "Catch 80 pets in the Radiant Scar" |
| `sanctum.ray` | First Ray / "Light a Sun Gate ray" | First Shard / "Light a star shard" |
| `sanctum.core` | Heart of the Sun / "...in the Sanctuary" | Heart of the Star / "Thaw a Core block in the Radiant Scar" |
| `sanctum.found12` | Sanctuary Naturalist / "Find 12 Sanctuary species" | Scar Naturalist / "Find 12 Radiant Scar species" |
| `Config/Pets` lore that names the zone ("the sanctuary pond", "waterfall", "sky", "the first sanctuary") | sanctuary | the Scar's pond / waterfall / sky; "Carried the first shrine on its back" |
| `design/ACHIEVEMENTS.md` | Sanctuary rows | renamed rows (ids unchanged) |

Unchanged: Rite of Thaw, Rite Keeper, Pure Spark, the beam look "Sunrise Halo", and the "First Thaw" stamp, which is not the zone. Older revision notes in the spec keep their wording.

## 3. Part 1: the crater

The crater replaces the rev 143 source hill, the Sun Gate, the cleft crystals and the heart tree at the same landmark spot (depth 0.52, pushed to the side away from the path).

- **The bowl.** Lopsided, about 80 × 70 studs.
  - The far rim is thrown up 6–10 studs (tilted rock and earth masses, snow on the tops).
  - The sides are low broken lips of 2–3 studs.
  - A ploughed furrow about 60 × 14 studs opens toward the zone path, the way the core came in.
  - The floor sinks up to 3 studs where the ground parts can be cut; otherwise it stays level and the rim gives the depth.
  - Turned stone (gold, pearl) rings the rim; the furrow is bloom gold.
  - No even ring: the rim's height, width and gaps vary all the way round.
- **The star-core.** A half-buried faceted mass, about 14 studs out of the ground: pearl-white blocks with gold seams, split by two glowing cracks, with one warm light inside. A few spalled fragments lie in the bowl. The rev 143 light column rises from it.
- **Over it.**
  - The **8 star shards** (R34): the same per-player, per-biome lighting as the Sun Gate rays, the same tag and logic. They hang 40–90 studs up at uneven heights and spacing, never an even ring.
  - Floating earth chunks: rock with a snow cap and hanging roots.
  - The rev 143 floating crystal shards stay.
  - All of these are `Floating` (ConnectLint skips them) and tagged `HallowFloat`, so each client bobs them.
- **Unchanged.** The bloom field, its heart (now the crater), the pockets and their wild, turning and hallowed stages (rev 137, 143), the veins, the cold grade and the no-clouds rule.
- **Secrets.** The Hidden Shrine moves to the crater's far rim and Lantern 4 to the furrow's head.

## 4. The Polar gate wall

The owner's "as if it slowly spreads, but for now it is still OK" is a look, not an animation. The patches are static.

- **Where.** Only the Polar face of the Polar–Scar border wall round the gate. Not its top beyond the cap, not the Scar's side, not the side walls.
- **What.** 35–60 flush blocky patches standing 0.3 studs proud of the face: rectangles and L-shapes of 2–14 studs in matte gold, pearl and turned stone, with a few small crystal points. No two touch. No decals, Neon, light or emitter.
- **Spread.** A creep field: dense round the gate opening, thinning to about 70 studs out on one side and less on the other, and up to two thirds of the wall's height, with a few small outliers ahead of the front.
- **Check.** The patch area within 25 studs of the gate is more than twice the area beyond 50 studs (SCAR-03-AC1).

## 5. The Heartwood (part 2)

- **Geometry** (`Shared/HeartwoodLayout`, owned by SCAR-04):
  - Area: x −150..150, z −3906..−4246, centre (0, −4076), 300 × 340 studs.
  - Gate passage: through the Scar's far wall (z −3882..−3906) at x = 0, 36 wide, boundary lid at 25. That is the standard gate size.
- **Why this size.**
  - Width: 300 (a zone is 240) so the tree is framed from the gate.
  - Length: 340 fits the tree (roots to 48 studs), the court (radius 34), a 16-block field and two or three pockets.
  - Smaller than the coordinator's 360 × 400 to hold the part budget and keep the walk from the gate to the court at about 150 studs.
- **The gate.** A root arch sealed by living radiant ice. The seal collides for everyone and is made passable locally for an open player, like a frost barrier. A SurfaceGui on the arch shows "The Heartwood" and, to a player not yet in, "n / 90 species".
- **The tree.** Exactly one, original, blocky. Minor Erdtree is only the scale and mood reference.
  - Trunk: stacked box segments, each turned 8–15° from the last so the trunk twists, splitting into three limbs. Pale grey-gold bark with glowing seams (the star's radiance rising through the wood).
  - Crown: broad and layered, flat leaf plates in gold and pearl stacked unevenly like a cedar's tiers, with hanging crystal-leaf clusters. About 210 studs tall, the crown about 130 across.
  - Roots: 6–8 huge roots arch out up to 48 studs. The climbable ones are walkable ramps: at least 6 studs wide, rough steps, tops at most 28 studs.
  - The court: radius 34, level and clear, between two roots on the gate side; the Great Ice rises there.
  - Place: about 60 % of the way in, off the centre line, so the path bends to it.
  - Streaming: trunk and crown are one model with `ModelStreamingMode.Persistent` (Roblox docs: sent to every client at join and never streamed out), at most 450 parts.
  - Visibility: the crown clears the far wall and is seen from the whole Scar, and through the haze from Polar's far end (about 900 studs).
  - It names nothing beyond itself: no doors, stairs, holes, portals, root tunnels or sky platforms.
- **Tree reactions** (contract with SCAR-06). The world tags the reacting parts `GreatTreeGlow` with the attribute `Stage` 1 (root veins), 2 (crown buds) or 3 (crown blaze). The Great Ice client controller brightens them by stage and plays the petal emitter at the crack. With no tags present (before SCAR-05), the controller does nothing.
- **Ground and decor.** Hallowed bloom, a winding path from the gate to the court, and two or three surviving pockets of old frozen woodland near the walls, built from the Hallow kit with organic placement. Backdrop: crags and spires beyond the walls. The far side rises with no gap, so nothing reads as a way onward.
- **Field.**
  - 16 blocks in the clearings (spawn keys `inner#1..16`), never in the court or on the roots.
  - They roll the Scar's tables and spawn weights with the area `inner` (rev 148, R25 area condition), so the 4 inner-only species (Radiant Sentinel, Gildhorn Stag, Lumenbark Bear, Wandering Bellshrine) spawn here and nowhere else.
  - They share the Scar's R35 clocks. The Heartwood is the same zone, so it adds play while players wait for the Great Ice, not extra rare chances.
  - Embers of an inner-only species join a player's pool only once their Heartwood is open, and the Ember block spawns in the Heartwood's entry band (rev 148).
- **As built:** see "SCAR-05 as built" at the end of this note (2026-12-09).

## 6. The unlock rule (R46) and the sim

**Rule.** The Heartwood opens when found ≥ ceil(0.70 × |Overworld set|), checked at the time of the check (spec rev 154, owner 2026-12-08: "Знизити до 70 %"; rev 147: 0.75). `HeartwoodLogic.PERCENT` = 70 and the target is worked out in whole numbers, ceil(70 × size / 100), because 0.7 is not exact in binary.
- The Overworld set (owner, 2026-12-08: "the 75 % counts every Overworld species outside the inner area"): the species of the 8 chain zones, minus every species with `area = "inner"` (rev 148: Radiant Sentinel, Gildhorn Stag, Lumenbark Bear, Wandering Bellshrine), minus any species flagged event-only (none).
- The Heartwood is rev 148's inner area. One id, `inner`, serves the part (`partAt`), the profile stamp (`areas.inner`) and the species condition (`area = "inner"`); "the Heartwood" is its display name.
- An inner-only species a player got by trade is not in the set and adds nothing.
- Found = `album[sp].d`, the Bestiary's own count. It includes trades and Core Ice, comet and Ember pets.
- The checks run on each new discovery and on each load.
- The first time the rule holds, the server writes `areas.inner = os.time()`, and the Heartwood never closes again.
- Target sizes, computed from the catalogue (never hard-coded): at 70 % (rev 154) 104 of today's 148 (rev 148 after BST-00: 152 species less the 4 inner-only ones), 84 of 120, 85 of 121 with rev 145's Glimmeye. At rev 147's 75 % they were 111, 90 and 91.
- Rev 154 and saves: a profile stamped under the 75 % keeps its stamp (never re-locks), and an unstamped profile between 70 % and 75 % opens on its next discovery, or quietly on its next load (`Zones.checkHeartwood` on `PlayerData.onLoaded` runs the live rule; `tests/Heartwood.spec` "rev 154").

**Server-authoritative.**
- `ZoneLogic.areaAt` returns `sanctum` inside the Heartwood (prices, zone rules and fields stay the Scar's), and the new `ZoneLogic.partAt` returns `inner`.
- `ZoneLogic.allowed` refuses a Heartwood position without `areas.inner`. So the 1 Hz presence check returns the player at once, with no toast, R21 refuses their remotes, and the out-of-world rule (`WorldLimits`, 19 boxes) holds.
- No remote can open it.

### Sim

`tools/sim/overworld_sim.mjs` (100 runs per case, 45-minute sessions, each session a new server).

How the sim models a player:
- Zone and heater times come from the economy model's free profile (`economy_model.mjs`); the Scar unlocks at about 8.2 h.
- Fields: 30 blocks per zone with the real class and tier weights and the R35 rests. A new server starts resting.
- R25 night and Aurora Night conditions apply.
- Embers come from the found-10, found12, global and freed milestones; Ember blocks waive conditions.
- The player takes "???" blocks first.
- Cycle per block: 5 s, plus the thaw, plus the catch ring, calibrated to about 15 s for a Small Common in the Scar.

What it leaves out: Core Ice pets, comets, trades, research hints and paid boosts. Each would only make the target come sooner.

Profiles:
- "progressor" farms its top zone.
- "collector" does the same until the Scar opens, then farms the zone with the most expected new species per second.

Solo server (`node tools/sim/overworld_sim.mjs --runs 100`):

| Catalogue | Profile | Found at Scar unlock | 70 % | 75 % median | P25–P75 | P90 | 75 % after Scar | 80 % | Legendary+ at 75 % | via Embers |
|---|---|---|---|---|---|---|---|---|---|---|
| 120 (79 Common–Epic) | collector | 74 | 10.9 h | **19.9 h** | 16.5–22.4 h | 29.8 h | 11.3 h | 38.8 h | 11 | 15 |
| 120 | progressor | 74 | never | never (plateau 79) | | | | | | |
| rev 148: 148 in the set (152 less 4 inner-only; 101 Common–Epic) | collector | 88 | 9.8 h | **19.0 h** | 15.6–22.5 h | 25.3 h | 10.8 h | 47.4 h | 10 | 18 |
| rev 148 | progressor | 88 | never | never (plateau 102) | | | | | | |

Busy server, 8 other players reshuffling the fields (`node tools/sim/overworld_sim.mjs --runs 100 --crowd 8`):

| Catalogue | Profile | 70 % | 75 % median | P25–P75 | P90 | 75 % after Scar | 80 % |
|---|---|---|---|---|---|---|---|
| 120 | collector | 9.4 h | **14.9 h** | 12.8–16.9 h | 18.8 h | 6.6 h | 26.2 h |
| rev 148 (148) | collector | 8.8 h | **12.8 h** | 11.1–14.7 h | 17.5 h | 4.4 h | 27.3 h |

Sensitivity (solo, collector, 75 % median / P90):
- `--session 90` (longer sessions): 19.4 h / 28.1 h at 120 and 19.6 h / 26.6 h with rev 148.
- `--slow 1.5` (every block cycle 1.5× slower): 23.9 h / 38.7 h at 120 and 23.9 h / 33.8 h with rev 148.
- A player 1.5× slower still gets there at a median of about 24 h of play.
- The rev 148 scenario is the real rev 148 list (`spec/bestiary-148`, `docs/notes/BESTIARY-148.json`: Glimmeye and #122–#152 with their zone, tier, size and condition), embedded in the sim; it replaced an earlier guessed +31 list (24.1 h solo, 17.2 h busy, recorded in the first rev 147 commit).

`--debug` prints per-zone diagnostics for a few seeds of today's catalogue (add `--extra` for rev 148's).

Reading:
- **Not a wall.** 75 % needs some Legendary-or-rarer species: 79 Common–Epic species are fewer than 90, so a player needs 11 of them, which the median player has when they reach 75 %. The curve's knee lies between 75 % (19.9 h) and 80 % (38.8 h), and 90 % is not reached in 80 h. So 75 % is long but bounded, while 80 % would be a wall.
- **The way is breadth.** A player who farms only the Scar stops at about 79–82 species. The older zones' "???" blocks and Embers finish the share, which suits a chapter-end gate.
- **The rule survives growth.** Rev 148 raises the target from 90 to 111 but the median barely moves (19.9 → 19.0 h solo, 14.9 → 12.8 h busy): 22 of its 28 counted additions are Common–Epic, so the player needs only 10 Legendary-or-rarer species instead of 11. Leaving out the 4 inner-only species keeps the gate reachable: counting them would ask for 114 of 152 with 4 unreachable before the gate.
- **Alternative.** 70 % (solo 10.9 h, busy 9.4 h) if playtests show the post-Scar stretch drags. "75 % of Common–Epic only" would open at 2.3 h, before the Scar itself, which is meaningless.
- **Recommendation.** Keep the owner's 75 %.

**Spec rev 154 (owner decision 2026-12-08: "Знизити до 70 %").** Rev 151 removed the Embers, and the 75 % moved to about 30 h of solo play, so the owner lowered the gate to 70 %. Re-run on `integration-10` at 7a60071 (148 in the set, 100 runs, collector):

| Server | Rule | Median | P25–P75 | P90 | After the Scar unlock | Legendary+ at the gate |
|---|---|---|---|---|---|---|
| solo | 75 %, 111 of 148 (before) | 27.6 h | 24.5–31.6 h | 36.4 h | 19.7 h | 9 |
| solo | **70 %, 104 of 148** | **14.2 h** | 12.2–15.7 h | 17.7 h | 6.5 h | 3 |
| 8 others (`--crowd 8`) | 75 % (before) | 19.8 h | 17.2–22.3 h | 25.3 h | 12.1 h | 9 |
| 8 others | **70 %** | **11.3 h** | 10.2–12.5 h | 13.8 h | 3.8 h | 3 |
| solo | rev 159: **70 %, 103 of 147** (the Mimic Crate shelved) | **14.6 h** | 12.3–16.5 h | 18.1 h | 6.9 h | 3 |
| 8 others | rev 159: **70 %, 103 of 147** | **11.0 h** | 9.8–12.4 h | 13.8 h | 3.5 h | 3 |

Spec rev 159 rows: re-run on `feat/shelve-mimic-159` (from `integration-10` 6cbc085); the before run on 6cbc085 gave
the rev 154 rows again (solo 14.2 h, P90 17.7 h; 8 others 11.3 h, P90 13.8 h). The medians move by less than the
spread: one species fewer is needed, but the set lost one of its easier Epics.

- The collector has found a median of 75 species at the Scar unlock, so 70 % asks for about 29 more, mostly the older zones' Common–Epic species: 102 Common–Epic species are only 2 short of 104. The gate now measures breadth more than rare luck.
- It is still not a Scar-only grind: a player who farms only their top zone stops at 88 species (92 on a busy server) and never opens it.
- 80 % is unchanged at 69.5 h solo (42.8 h busy), so the curve's knee stays above the gate.

## 7. The Great Ice (R47)

### Event

- **Clock.** One per server. It counts occupied minutes only: while at least one player whose Heartwood is open stands in the Heartwood.
  - Gap = min(120, 10 + Exp(mean 50)) minutes, drawn from the server's own Random stream when the clock starts and after every event.
  - Nothing about the next event is replicated before its announcement.
- **Announcement, 45 s lead.** The tree's crown brightens and its root veins pulse, and everyone sees it. Players whose Heartwood is open get one toast, "The Great Ice is rising".
- **Strength.** n = the eligible players in the Heartwood at the rise, at least 1.
  - Work = 165 × n^0.9 player-seconds at the reference rate (rev 156b; was 180), in 3 layers of n + 4 lines (8–20; a face holds 10).
  - At each burst n is set again to the players who melted on the last layer, and the remaining work is rescaled.
  - Rev 156b (owner 2026-12-09): every tracer melts at the reference pace, as on Core Ice, so each participant spends 165 × n^−0.1 s of beam at the closing pace whatever their kit. Twin Beam and the power mode still apply per tracer. Lengths below.
- **Phases.** The tree reacts at each burst:
  1. the root veins light;
  2. the crown buds open;
  3. at the crack the crown blazes and petals of light fall.
- **Melt.** Like Core Ice: one shared melt, a line held 2 s by whoever last advanced it, one line per player at a time. No Heat need, no overheat, no brittle band.
- **End.** It is cracked, or it sinks back after 3 min without progress (at most 10 min after the rise).

Strength by participants (`node tools/sim/great_ice_sim.mjs`; model: everyone melts at the reference rate for 75 % of the time, with 2.5 s per phase break):

| Event | n | Work (player-s) | Lines per layer | Duration (s) | Work per participant (s) |
|---|---|---|---|---|---|
| Core Ice | 1 | 75 | 7 | 108 | 75 |
| Core Ice | 4 | 244 | 7 | 89 | 61 |
| Core Ice | 8 | 439 | 11 | 81 | 55 |
| Core Ice | 16 | 792 | 19 | 73 | 49 |
| Great Ice | 1 | 180 | 8 | 248 | 180 |
| Great Ice | 4 | 627 | 8 | 216 | 157 |
| Great Ice | 8 | 1170 | 12 | 202 | 146 |
| Great Ice | 16 | 2183 | 20 | 189 | 136 |

Exponents below 1 make a bigger group finish a little sooner and do a little less work each, so joining feels good. A solo block still takes about 4 minutes.

Rev 147 modelled every participant at the reference rate, but each tracer actually melted at their own R14 rate until rev 156b, so a zone 8 kit (×213 the reference) cracked a solo Great Ice in 0.8 s. With the reference pace (rev 156b) the length follows the strength. The line-level model (`node tools/sim/great_ice_sim.mjs`, part 2; hands at 0.75–0.95 of the closing pace, 0.6–1.4 s between lines, a start 0–5 s after the rise, 2.5 s per burst, one tracer per line, line lengths ±6 % as `great_ice_probe.luau --lengths` measured, n re-set at each burst) at the rev 156b strength, 1,000 events per cell, seconds from the rise to the crack (median, P10–P90):

| n | Lines per layer | Work (player-s) | Work per participant (s) | Length | Beam per participant (s) | One Twin Beam owner | All own Twin Beam |
|---|---|---|---|---|---|---|---|
| 1 | 8 | 165 | 165 | 222 (204–244) | 196 | 113 (105–124) | 113 |
| 2 | 8 | 308 | 154 | 208 (190–219) | 182 | 150 (137–163) | 106 |
| 3 | 8 | 443 | 148 | 209 (197–225) | 174 | 151 (141–158) | 133 |
| 4 | 8 | 575 | 144 | 195 (184–203) | 170 | 180 (170–193) | 100 |
| 6 | 10 | 828 | 138 | 211 (200–221) | 161 | 201 (192–213) | 104 |
| 8 | 10 | 1072 | 134 | 248 (241–259) | 156 | 240 (234–249) | 114 |
| 9 | 10 | 1192 | 132 | 265 (258–274) | 155 | 166 (160–170) | 119 |
| 10 | 10 | 1311 | 131 | 182 (176–187) | 155 | 171 (165–177) | 123 |
| 16 | 10 | 2001 | 125 | 211 (205–217) | 114 | 205 (197–212) | 153 |

- **Why 165.** The typical Heartwood group is 1–4 eligible players (an endgame area behind 70 % of the Overworld and 10 min of presence). At 180 a solo event took 239 s (P90 263 s), on the 4-minute edge; 165 puts 1–4 players at 195–222 s, the middle of the designed 3–4 min. 160 put 4 players at 190 s and 10 at 177 s; 170 put a solo player at 228 s (P90 251 s). The model's solo case at rev 147's strength (239 s) is close to rev 147's own aggregate model (248 s), so its hands match the original design assumption. `--check` and `great_ice_sim.test.mjs` gate the 1–4 medians inside 180–240 s.
- **Beam per participant** is the time on the lines at the hand's own pace (work per participant ÷ 0.85 on average). With 12–16 players at most 10 melt a layer (one line each), so the next layers are set for the ones who melted and an idle player's beam is lower.
- **7–9 players: 3.8–4.4 min.** A face holds 10 lines, so they melt each layer in two rounds, most of them idle in the second. Not changed here (the line rule is not the work constant); one line each from 7 players up would fix it if such groups become common.
- **Twin Beam** halves a solo event (113 s) and shortens a group's by up to 10 % per owner while free lines last.

### Eligibility and reward

- **Eligible:**
  - the Heartwood is open;
  - the player has at least 10 min cumulative in this server's Heartwood since joining this server, counted when the announcement fires;
  - they have had fewer than 2 full rewards this UTC day (`greatIce = { day, n }`).
- **Full reward:** an eligible player who closed a line or melted at least half a fair share, 1/(2n) of the total line length (n = the participants at the end), gets:
  - one sleepy pet from the Scar's Core pool, tiers below Legendary removed: Legendary 58.0 %, Mythic 26.4 %, Celestial 10.6 %, Transcendent 4.0 %, Divine 1.1 %. It rolls with the area `inner`, so the inner-only Lumenbark Bear (Mythic) and Wandering Bellshrine (Divine) are in its pools. The Epic Radiant Sentinel and Gildhorn Stag are below the floor and come only from the Heartwood's field;
  - always the Radiant look;
  - Coins = max(300 s of income, 400 × the Scar base × coin mult) × clamp(share × n, 0.5, 1.5).
- **Partial:** a melter who is not eligible, is over the cap or is under half a share gets half the Coins.
- **Nothing:** for a watcher, or anyone who left before the crack. Their melt stays in the total, so nobody else's share inflates.
- **R35.** Exempt: it neither checks nor starts a rest.

The Radiant look follows the Starfall precedent: event-only, visual only (rev 122). The Bestiary shows a "Great Ice" swatch and "X% of Great Ice" lines on the Scar's Legendary-or-rarer species.

### Anti server hopping, alts, AFK, leaving at 99 %

`node tools/sim/great_ice_sim.mjs` (20,000 players per strategy). The model:
- The Heartwood is never empty, which is the case that favours hoppers most.
- Presence 10 min, lead 45 s, an event of 4 min.
- A hop costs 2 min (join plus the walk of about 3,900 studs).
- A blind hopper leaves every 12 min. The cap is 2.

| Gap rule | Strategy | Minutes to the 1st reward (mean / median / P90) | Minutes per reward over 6 | Minutes to the daily cap | vs stay |
|---|---|---|---|---|---|
| rev 147: 10 + Exp(50), max 120 | stay | 56.9 / 49.1 / 105.6 | 58.9 | 116.4 | — |
| rev 147 | hop after each event | 56.3 / 49.2 / 102.5 | 56.5 | 112.8 | −4 % |
| rev 147 | blind hop every 12 min | 414.6 / 296.9 / 928.3 | 414.0 | 830.7 | +603 % |
| plain uniform 45–75 (rejected) | stay | 49.8 / 49.1 / 77.0 | 62.2 | 114.5 | — |
| plain uniform 45–75 | hop after each event | 47.0 / 46.3 / 71.1 | 47.0 | 93.8 | −25 % |
| plain uniform 45–75 | blind hop every 12 min | 459.3 / 324.8 / 1040.6 | 454.5 | 912.3 | +630 % |

- **Hopping.**
  - With a fixed or uniform timer, a server that just had its event is the worst place to be, so leaving pays (25 %).
  - With a memoryless gap, every server's next event is equally far away whatever happened, so leaving after an event gains only the remainder of the 10-minute presence it already had to rebuild. Net, 4 % is less than the friction this model leaves out (load times, the walk on a slower phone, losing a field run).
  - A blind hopper resets their own presence every time and is 7× worse.
  - Gains are bounded anyway: the cap is 2 full rewards a day, so hopping can at best reach the cap a few minutes sooner.
  - Nothing to time from outside: no attribute or remote carries the next event until its 45 s announcement, and the announcement goes only to players already in this server.
- **Alts.** Each alt needs its own open Heartwood (70 % of the Overworld since rev 154, about 14 h of solo play in `overworld_sim`) and has its own cap.
  - An idle alt standing in the Heartwood raises n only for the first phase; from the second phase n counts only players who melted.
  - An alt that melts is a real participant: it takes a line and a share like anyone.
  - Rewards are per account; Radiant pets can be traded like any pet, so an alt farm costs about 20 h per account for at most 2 pets a day.
- **AFK.** Presence alone earns nothing: a full reward needs a closed line or half a fair share. The Roblox idle kick (20 min) also applies.
- **Leaving at 99 % and rejoining.** Eligibility is server memory, set at the announcement, and lost on leaving. A rejoin starts presence at 0, so the rejoiner is a non-eligible melter (half Coins) at best. The leaver's earlier melt stays in the total, so the remaining players' shares are not inflated.
- **Rejoining to roll a new gap.** Every server draws its own gap and the draw is memoryless, so a fresh server is no better than staying. The presence requirement makes it worse.
- **Purchases and boosts.** None move the clock, the presence or the cap (R47 "Not sold").

## 8. Core Ice rework (R12, COR-02)

The owner felt "no difference from an ordinary block". The rework gives Core Ice a rhythm and a reason, without the Great Ice's rarity.

| | Before (rev 93/112) | After (rev 147) |
|---|---|---|
| Announcement | HUD chip countdown only | 20 s lead: crater ice glows and cracks, one toast "Core Ice rising", chip "Soon" |
| Strength | fixed: Epic layout, 2 layers of 7 lines | 75 × n^0.85, 3 layers of n + 3 lines (7–19); n re-set at each burst |
| Phases | 2 shell bursts | 3 bursts, the Heat Tower's ring glow steps up each phase |
| Shared progress | none visible | ring of light round the court fills; thin fill bar on the chip (no number) |
| Contributor | a line or 25 % of the total (16 players cannot all reach it) | a line or half a fair share, 1/(2n) |
| Reward | 3 min income Coins (floor) + Titan-table pet | Coins × clamp(share × n, 0.5, 1.5) + the same pet roll, one Legendary+ per event, lobby rests |
| Reason to join | the reward | + **Core Warmth**: melt ×1.2 for 5 min (refreshed, not stacked, session only, never sold) |
| Clock | every 7 min, first at 2 min, fades after 3 min idle | unchanged |

Core Ice vs the Great Ice:
- Core Ice: the lobby, everyone, every 7 min, about 1.5 min, a small reward plus Core Warmth.
- The Great Ice: the Heartwood, endgame, random about once per occupied hour, 3–4 min, a Radiant Legendary-or-rarer pet, at most 2 a day.

### COR-02 as built (2026-12-08, branch `feat/cor-02-core-ice`, offline)

**Design as built.**
- **Clock.** Unchanged: first at 2 min, every 7 min, fades after 3 min without progress. 20 s before each rise the server sets `CoreIceSoon` (the rise's server time). QA `coreIce('soon', s)` moves the announcement closer.
- **Rise.** n = players whose characters stand within 28 studs of the crater centre (flat), at least 1 (`CoreIceLogic.inCourt`). The block is an 11-stud cube. Its 3 layers have clamp(n + 3, 7, **10**) lines each, from `IceLogic.layout`'s count override. The `LineCounts` attribute carries the counts so every client draws the same lines.
- **Strength.** The block's melt factor is dwell / (75 × n^0.85). `dwell` is the layout's own melt at the reference rate (`EventIceLogic.dwell`). `Ice.setThawFactor` rescales the canon and every tracer's seconds per spot and sends each tracer a traceSync. The factor applies inside R14's ×40 cap.
- **Phases.** At each layer burst (`Ice.onShareProgress`), n is set to the players still in the server who melted on that layer, at least 1 (`CoThawLogic.meltersOn`). The remaining lines are then rescaled to 75 × n^0.85 × their share of the length. `CoreIcePhase` (1..3) changes with each burst.
- **Progress.** `CoreIceProgress` is the block's shared melt (0..1). It is published at most 4 times a second and never goes down while the block is live.
- **Reward.**
  - A contributor closed a line or melted at least 1/(2n) of the total length, where n is the players still here who did any work (`CoThawLogic.shareContributor`).
  - Coins = the rev 93 amount × clamp(share × n, 0.5, 1.5).
  - The Titan-table pet roll, the one-Legendary-per-event rule and the lobby rests are unchanged.
  - `stats.coresJoined` + 1, then `Titles.check`.
  - Core Warmth: `Perks.setCoreWarmth`, 300 s from now. It is refreshed, never stacked, and session only.
  - Notify `coreIce` sends `{ coins, full, cores, title, goal }`.
- **Core Warmth.** Config/Modifiers `coreWarmth` multiplies `thawSpeed` by 1.2 when the `coreWarmth` perk flag is set. It sits inside the cap. Only `Systems/Perks` sets the flag, from the end time `Systems/CoreIce` gives. The state sync carries `coreWarmthUntil` for the boost chip ("Core Warmth 4:59", `ShopLogic.boostChips`). QA `coreIce('warmth')` works only in Studio and for allowlisted players.
- **Counter toward a title.** Owner, "both": the reward toast is followed by "Core Warden 26/100", the next Core Ice title and its count (`CoreIceLogic.nextTitle`). A third tier, **Core Warden** (Legendary, 100 rewards), joins Core Breaker (1) and Core Crew (25) in `gen.cores`. That makes 52 titles and 55 general tiers in code.
- **Client.** The chip reads "Core Ice" with the countdown, then "Soon", then "Now". While the block is live, an upright 6 × 26 px fill bar sits at the chip's right end (`HudController.setChipFill`). One "Core Ice rising" toast per announcement. `Effects/CoreIceFx` draws:
  - the announcement glow disc and cracks;
  - the court ring: 24 segments at r 22 between the rim stones and the court edge, lit in order (an event stage, marked `Architectural`);
  - a shell burst (`IceBreak`) at each phase;
  - the Heat Tower's `CoilGlow1..3` stepping up one per phase, all three at the crack, restored 4 s after the end.

  Low effects drops the light and the pulse.
- **Analytics.** `CoreIceEnd` is sent once per event. Its value is the seconds from the rise; its fields are the participants at the end and the outcome (`cracked` or `faded`).

**Numbers.**

| n | work (player-s) | per player (s) | lines per layer (built) | spec 7–19 |
|---|---|---|---|---|
| 1 | 75.0 | 75.0 | 7 | 7 |
| 2 | 135.2 | 67.6 | 7 | 7 |
| 4 | 243.7 | 60.9 | 7 | 7 |
| 7 | 392.1 | 56.0 | 10 | 10 |
| 8 | 439.2 | 54.9 | 10 | 11 |
| 12 | 620.0 | 51.7 | 10 | 15 |
| 16 | 791.7 | 49.5 | 10 | 19 |

**Deviation (AC1, reversible, put to the owner).** Lines per layer stop at 10, not 19. One face cannot hold more under the rev 115 layout rules: no crossing, the 0.45 gap, MIN_SEAM, `SEAM_FILL`. `lune run tools/sim/core_ice_probe.luau 24` gives:

| lines | short layers (of 72) |
|---|---|
| 7–10 | 0 |
| 11 | 8 |
| 12 | 52 |
| 13 | 69 |
| 14 | 72 |

The strength (work) still scales with n, because the work is set through the melt factor, not the line count. Above 7 players, players share lines; the 2 s line lock already handles that. Alternatives for the owner:
- (a) Spread the lines over the cube's four side faces: the trace UI and FocusFrame would need to change.
- (b) A bigger face: the layout is in face units, so this gains nothing without a new metric.
- (c) Keep 10.

`EventIceLogic.lines` keeps the spec's formula with `hi` as a parameter, so the Great Ice can pass 19 if its block allows it.

**Economy (Core Warmth, `economy_sim`, report only, not gated).** `docs/ECONOMY_SIM.md` "Core Warmth (COR-02)": `node tools/sim/economy_sim.mjs --check`, 200 seeds, the same seeds as the gated free model (g). Upper bound: every Core Ice is joined, Warmth is on 71 % of the time, and the walk and the event cost nothing.

| | catches per hour (median) | zone 8 |
|---|---|---|
| free (g) | 269.0 | 8.50 h |
| free + Warmth, every event | 276.6 (+2.8 %) | 8.43 h (0.9 % sooner) |
| free + Warmth, 1 in 3 | 272.5 (+1.3 %) | 8.30 h (2.4 % sooner, run noise) |
| all passes | 306.0 | 4.74 h |
| all passes + Warmth, every event | 310.1 (+1.3 %) | 4.66 h |

Every rev 39 window holds and the gate passes. Pacing is bound by prices and income, not by the thaw, so ×1.2 melt for 5 of every 7 min moves catches by about 3 % at most, below the spec's rough +5–8 % estimate. Core Ice's own Coins (the share reward) are not modelled; they were not modelled before either. The baseline (g) moved from 8.44 to 8.50 h only because `docs/ECONOMY_SIM.md` was stale since Glimmeye (10bb759) and rev 139 (b9c9b95). The model does not change without `opts.coreWarmth`.

**Evidence (offline).**
- AC1–AC3: `lune run tools/sim/run_specs.luau CoreIce.spec` (11 tests).
- COR-01 and RAR-01 unchanged: `CoThaw.spec` and `Rar01.spec` pass, and so do `Shop`, `Power`, `Integration`, `SeamLayout`, `Seams` and `Beam`. `Arc01.spec`'s engine-side test needs HttpService (Studio), as before.
- `node --test tools/sim/` 45/45.
- `trace_sim --check` and `economy_sim --check` PASS.
- Title counts: `Achievements.spec` and `Titles.spec` updated to 52 titles and 55 tiers.
- `node tools/rbx-check.mjs` PASS.
- AC4 has an engine spec, `tests/CoreIceEngine.spec.luau`, which needs Studio Play (it skips offline).
- AC5 is a playtest.

COR-02 stays **in progress** until the Studio checklist below passes.

**Studio checklist.** Run in the batch QA after merge, at player pace.

*1 client:*
1. Run QA `coreIce('soon', 20)`. Check:
   - one "Core Ice rising" toast;
   - the chip reads "Soon";
   - the crater glows and its cracks grow for 20 s;
   - no duplicate toast after a respawn mid-announcement.
2. At the rise, check:
   - the cube stands on the crater ice, not floating or sunk;
   - `LineCounts` is "7,7,7";
   - the chip reads "Now" with an empty fill bar;
   - the ring shows 24 unlit segments on the court with no clipping into the rim stones or the lamps.
3. Trace it solo. Check:
   - three phase bursts;
   - the Tower's coils step up 1, 2, then all 3;
   - the ring and the chip's bar fill without stepping back;
   - the solo time is about 75 s of melt plus moves;
   - the reward toast, then "Core Crew n/25" (or the next title);
   - a "Core Warmth 4:59" boost chip with the boost icon;
   - `coreIce('state')` shows `rewards.share` about 1 and Coins = the rev 93 amount.
4. During Core Warmth, thaw a zone block and check the speed in `state.speed` (×1.2 within the cap). Check the chip ends at 0:00 and the speed returns. Check a rejoin has no Warmth (session only).
5. Leave one untraced for 3 min. Check:
   - it fades;
   - `CoreIceEnd` is logged once with `faded`;
   - the ring and coils are restored 4 s later.
6. Low effects on: the glow has no light and no pulse; the ring and bursts stay.
7. Check `CoreIceEnd` on the crack (`cracked`, participants 1).
8. Run `require(game.ServerStorage.Tests.TestRunner).run(...)` with `CoreIceEngine.spec`: the AC4 engine test.

*2+ clients (Server + 2 or 3):*
1. Stand 2 players in the court at the rise. Check `LineCounts` "7,7,7" and `strength.n0` 2. For 5+ in court, check "8,8,8" and higher, capped at "10,10,10".
2. Trace together. Each client sees:
   - the three bursts;
   - the ring and their chip's bar fill at the same pace;
   - no HUD overlap: chip row, boost chips, toasts.
3. Check `coreIce('state').strength.bursts`: n after each burst equals the players who melted on that layer. A player who stops tracing on layer 2 lowers n for layer 3, and the remaining time shortens accordingly.
4. Check rewards:
   - each contributor gets their own share Coins (unequal tracers get different Coins, within ×0.5–×1.5);
   - a watcher who only stood there gets nothing;
   - at most one Legendary-or-rarer pet in the event;
   - each contributor sees Core Warmth and their own counter toast.
5. Leaving mid-event (a contributor quits) neither stalls nor errors the event. `participants` at the end excludes them.
6. Check the server and client consoles for errors and warnings from `[coreIce]`, `[coreIceFx]` and `[ice] share progress hook`.

### Rev 156 (COR-03, 2026-12-09, branch `feat/core-ice-156`, offline)

Owner decisions 2026-12-09: every 15 min; equal effort whatever the player's strength; a fixed reward table; no server hopping. Also Studio batch B1 F1 and F4 (`docs/qa/STUDIO-BATCH-B1-2026-12-09.md` on integration-10).

| | Rev 147 | Rev 156 |
|---|---|---|
| Clock | every 7 min, first at 2 min | every 15 min, first at 5 min (`CoreIceLogic.FIRST` 300, `EVERY` 900) |
| A tracer's pace | its own R14 seconds per spot (Heat, speed up to ×40, line width, P ease) | the canon's (nominal Heat, speed 1, width 1, no ease) for everyone; a power mode still scales it |
| Beam time per participant | starter 75 s, zone 8 kit 0.7 s alone (layers instant) | 75 × n^−0.15 s for every kit: 75 s alone, 61 s with 4, 55 s with 8, 50 s with 16 |
| Reward pet | the best zone's Titan table | Uncommon 52 %, Rare 37 %, Epic 10.5 %, Legendary 0.5 % of the best zone's species |
| Repeat rewards | every event in any server | one per account per 15 min of event clock (`coreIce.rise`, profile version 5) |
| Contributor | a closed line or 1/(2n) of the melt | the same, a closed line only with own melt, and a trace begun on the event's block |

**First appearance: 5 min.** A fresh server's first players get time to finish the guided start and walk to the crater; a 10-minute session still sees one event. The cooldown makes the first event of a fresh server worth exactly one reward, like any other, so an early first rise is no exploit (see the hop table).

**Equal effort (the reference pace).** `EventIceLogic.tracerPace` gives a Core Ice tracer the canon thaw's need, melt and width; `tracerSpeed` gives speed 1. The block's work stays 75 × n^0.85 player-seconds at the reference rate (n at the rise, re-set at each burst), so n tracers take 75 × n^−0.15 s each. The rejected alternative (scale the block's work by the participants' summed R14 rates) keeps the strong player's lead in the share Coins and lets a strong player who stops tracing stall the block. `EventIceLogic.rate` still computes each tracer's R14 rate (shown in `coreIce('state').rates` and the Studio work log); a zone 8 kit (heater 12 + Double Heat × Heat Rush, speed 4, width floor) is ×213 the reference, ×2133 at the ×40 cap. Core Warmth and the zone kit no longer speed Core Ice itself; Twin Beam (its second spot) and the power mode still apply per tracer (the owner kept both, 156b below). Offline evidence: `tests/Cor03.spec` (beam time per kit and n, never an instant layer, never brittle, every mode).

**Reward table.** `CoreIceLogic.roll(zone, rng, resting)`: a tier from `TABLE` among the tiers the zone has species of (every release zone has all four), a closed tier (resting or outside the table) redrawn from the open ones, then `IceLogic.fitTier` with the titan class for size and reach, a uniform species, a variant and the Spark grade in `Systems/CoreIce`. The species conditions (night, Aurora Night, inner) replace only inside the open tiers (`CoreIceLogic.closed`). One Legendary per event (`CoreIceLogic.pick`) and the lobby rests are unchanged. Per hour for a player who joins every event: 2.08 Uncommon, 1.48 Rare, 0.42 Epic, 0.02 Legendary (one per 50 h), the same at the start and in zone 8 (only the species differ).

**Cooldown and the anti-hop argument.** The profile stores the os.time of the rise of the last event that rewarded the account. A reward needs this event's rise ≥ 895 s (900 − 5 s grace for clock skew) after it. A stayer's rises are exactly 900 s apart, so a stayer is never refused. Any sequence of rewarded rises is ≥ 895 s apart, so no order of servers pays more than 3600 / 895 = 4.02 rewards an hour, against 4.00 for staying; a hopper also pays every trip in time. A rejoin into the same event or an older one is refused (its rise is not later). `tools/sim/core_ice_hop_sim.mjs --check` (60 public servers at random phases, a 45 s hop, a 90 s event, 10 h):

| Strategy | Rewards/h, no cooldown | Rewards/h, cooldown | Refused | Hours spent hopping |
|---|---|---|---|---|
| stay | 4.00 | 4.00 | 0 | 0.00 |
| hop (to the earliest rise that would pay) | 24.00 | 4.00 | 0 | 0.50 |
| blind hop (the earliest rise, pay or not) | 24.00 | 4.00 | 200 | 3.00 |
| fresh server each time (first rise at 5 min) | 8.20 | 4.00 | 0 | 0.50 |

A participant on the cooldown may trace (it counts for n and the shares, so it helps the others finish) and gets nothing: no pet, Coins, Core Warmth, `coresJoined` or title count. It sees one toast per event, "No Core Ice reward this round", when it begins its trace (or at the crack if it was not told yet), and `CoreIceRested` (value: seconds left) is logged.

**Studio batch B1 F1 (a watcher got share 0.16).** Audit: `share.work` is credited only in `CoThawLogic.spread`, from the reporting player's own `TraceUpdate` replay, after the reach, face, movement, layer and sight checks in `Systems/Ice`. Presence, the court, attachment and co-thaw copies credit nothing (a watcher's state receives the melt but `spread` credits the reporter only). No code path gives a share to a non-reporter, so the Studio case most likely had real reports from the watcher's client (a harness or input mis-target; not reproduced). Hardening: a closed line counts only with own melt (`EventIceLogic.contributor`), a reward needs a trace begun on the live event's block (`joined`; work without it is logged as a fault), only the live event pays, and each share counts the reports that melted (`CoThawLogic.reportsOf`). In Studio the server prints every worker at the reward: `[coreIce] <block> work <player>: began, reports, lines, length, share, contributor, present, rate`, and `began true, no work` for a tracer who began but melted nothing. `coreIce('state')` shows the same.

**Studio batch B1 F4 (one Coin short at share 1.000).** `share × n` came out a hair under 1 (float sums), so `floor(2e9 × 0.9999…)` gave 1,999,999,999. `EventIceLogic.coinFactor` snaps share × n to 6 decimals before the clamp; a full share pays exactly the amount (`tests/Cor03.spec` F4).

**Economy (`node tools/sim/economy_sim.mjs --check`, report variants, not gated).** `node tools/sim/economy_sim.mjs --check` passes (200 runs; every gate unchanged, gate failures none). New report variants (not gated): a free player, same seeds as (g), who walks to the hub and spends 90 s on each event it joins, Core Warmth on. Joining every event moves zone 6 to 103.9 min (window from 108 min), zone 7 to 3.41 h (from 3.60 h) and zone 8 to 6.76 h (window 7.0–9.5 h; (g) 7.43 h), although catches per hour fall 19 % (244.5 → 197.7). The Coins alone move nothing out of range (zone 8 7.50 h): each payout is 19–20 % of the income the player earns in 15 min. The table pets do it, and not through the rev 150 species gate: with their finds left out of the gate zone 8 is still 6.76 h. An Uncommon–Epic of the best zone beats the best pet on show in 29.5 % of the early events (median ×0.62 of it) and adds income and pet meta through the middle zones; in zone 8 it beats it in 1.8 % (×0.03). Joining one event in three keeps every window except zone 7 at the edge (3.59 h, as Warmth alone at 1 in 3 gives 3.56 h). Pets per hour from the table at 4 events an hour: 2.08 Uncommon, 1.48 Rare, 0.42 Epic, 0.02 Legendary; drawn in the runs: early (Birch or Amber best) 2.23 / 1.23 / 0.52 / 0.02 (176 draws), zone 8 2.07 / 1.50 / 0.41 / 0.02 (10,434 draws). As briefed, the Coins stay and nothing is retuned: whether an every-event player may reach zones 6–8 about 9 % sooner is an owner question.

**156b: the owner's answers (2026-12-09).**
- **Every-event players 9 % early: accepted** as a bonus for social play; nothing retuned.
- **Twin Beam and the power modes stay** on event ice. Twin Beam is not a pace: the reference pace sets the tracer's seconds per spot, and Twin Beam's spill (`TraceLogic` `twin`, set from `Perks.hasAbility(player, "twinBeam")` in `Systems/Ice.beginShared` and `twinBeam()` in `BeamController.newMelt`) melts the same share of the next open line nobody else holds, which then becomes its owner's for 2 s. So its owner melts up to two lines at once at the same pace: one layer alone takes 25.0 → 14.2 s on Core Ice and 53.7 → 26.9 s on the Great Ice (the game's melt with `TraceHand`, `tests/Cor03.spec`, `tests/GreatIce.spec`). In a group its share can reach twice a fair share; the Coins factor stops at ×1.5 and the other shares fall. Lengths with Twin Beam: §7 and the Core Ice table below. Rev 157 (parallel, `feat/power-ui-157`) hides the power control on no-fail ice and melts it in Normal; that stays.
- **The Great Ice gets the equal-effort rule**: `EventIceLogic.REFERENCE` = { core, great } (the same switch, no copy); work 165 × n^0.9 (was 180); 165 × n^−0.1 s of beam each. Numbers and the choice of 165: §7.

Core Ice at the reference pace in the same line model (information, not retuned; rev 147 modelled 108 s alone): 114 s alone, 103 with 2–3, 95–101 with 4–7, 108–114 with 8–9 (two rounds), 79–89 with 10–16; with Twin Beam alone 67 s. `economy_sim` charges 90 s per joined event.

**Studio checklist (batch QA; QA player, Studio Play).**
1. `CoreIceEngine.spec` COR-03 engine test: a zone 8 cursor's `melt.base` equals the canon's need and its speed is 1; the cooldown refuses (no Coins, pet, count; stamp kept) and a cleared stamp pays and stamps the rise.
2. `CoThawEngine.spec` Core reward test (clears and restores the stamps) and `CoreIceEngine.spec` AC4 still pass.
3. Two clients, one with QA heater 12 and every zone, one a starter: both trace one Core Ice. Their beam time is about the same (75 × n^−0.15 s); no layer bursts instantly; the zone 8 player's `rate` in `coreIce('state')` is far above 1.
4. Reward: 20 events' tiers stay in Uncommon–Legendary (QA spawn + `ready` between); never Common or Mythic.
5. Cooldown: after a reward, spawn another event (`coreIce('spawn')`) and trace it: one toast "No Core Ice reward this round" (at the begin and not again at the crack), no card, no Coins; `CoreIceRested` in the log; `coreIce('ready')` then pays.
6. Rejoin: rejoin the place after a reward and trace the next QA event within 15 min: refused. Kick, wait 15 min of os.time (or `ready`): pays.
7. F1: a third client stands in the court without tracing (and once presses the block without tracing); the reward log shows no work line for it (or `began true, no work`) and it gets nothing. Repeat 6 events; if a watcher ever shows work, its `reports` count and the client's input are the lead.
8. F4: a solo Scar player (income floor 2e9) cracks it alone: "+2B" exactly (2,000,000,000).
9. Profile: an old (version 4) dev profile loads as version 5 with `coreIce.rise = 0`; nothing else changes.
10. Consoles: no errors or warnings from `[coreIce]`, `[ice]` or the toast.
11. 156b, `GreatIceEngine.spec` SCAR-06-AC9: a zone 8 QA cursor on the Great Ice has the canon's `melt.base` and speed 1, `twin` true with the QA Twin Beam pass, and `GreatIce.rateOf` > 2.
12. 156b, the Great Ice at the reference pace: two clients, one at QA heater 12 with every zone and Twin Beam off, one weaker (e.g. heater 6): `greatIce('spawn', 2)` and both trace to the crack. Their beam time is about the same (165 × 2^−0.1 ≈ 154 s at the closing pace, about 3–3.5 min of trace each); no layer bursts instantly; `greatIce('state').rates` shows the strong player far above 1. The `[greatIce] ... cracked after N s` log line gives the length: expect about 200–220 s.
13. 156b, solo: `greatIce('spawn', 1)` alone with a zone 8 kit: about 3.5–4 min to the crack (model 222 s); then again with the QA Twin Beam pass: about 2 min (model 113 s), and the trace visibly melts the next line alongside.
14. 156b, Twin Beam on Core Ice: a Twin Beam client next to a plain one on one Core Ice: the Twin Beam client closes about twice the lines and its share Coins are at most ×1.5 of the event amount; neither is refused or shows an error.
15. 156b, the hand model: note each run's length, lines per layer and n so the model's hands (`HAND` in `tools/sim/great_ice_sim.mjs`) can be checked against real play.

## 9. Budget (design targets; the Studio tasks measure and record them)

| Area | Parts | Lights | Emitters | Neon parts | Materials | Notes |
|---|---|---|---|---|---|---|
| Radiant Scar zone (unchanged caps) | landmark ≤ the rev 143 landmark (hill, gate, heart tree) | ≤ 6 | ≤ 10 | ≤ 110 | ≤ 8 | crater, star-core (1 light), 8 shards, chunks |
| Polar gate wall patches | ≤ 70 | 0 | 0 | 0 | ≤ 3 | static |
| Heartwood without ice | ≤ 1,600 | ≤ 5 | ≤ 6 | ≤ 60 | ≤ 8 | tree ≤ 450 (Persistent), decor ≤ 700, ground, walls, gate and backdrop ≤ 450 |
| Heartwood field | ≤ 704 ice parts | — | — | — | — | 16 blocks × ≤ 44 (rev 127) |
| Great Ice block (live only) | ≤ 60 | 1 | 1 | ≤ 10 | — | shell, layers, crust |
| Core Ice progress ring | ≤ 24 | 0 | 0 | ≤ 24 | — | segments, architectural |

The Heartwood's lights: 2 in the crown, 1 at the court, 1 at the gate, 1 spare. Emitters: 2 crown motes, 1 falling petals, 1 court, 1 gate, 1 spare.

Server: the Great Ice replays at most 16 tracers on one shared block, as Core Ice does. The presence counter reads the existing 1 Hz Zones pass, and the occupied clock adds one check a second.

## 10. Implementation breakdown

Six independent agent tasks: four offline, two in Studio. At most one Studio agent at a time. Each task runs `node tools/rbx-check.mjs`, its tests, and `node tools/game-plan.mjs` status changes.

| # | Task | Feature | Kind | Depends on | Owns (files) |
|---|---|---|---|---|---|
| 1 | Rename | SCAR-01 | offline | — | `src/shared/Config/Biomes.luau` (the sanctum name line only), `src/shared/Config/UiText.luau` (title and sanctum achievement strings), `src/shared/Config/Pets.luau` (lore strings naming the zone), `design/ACHIEVEMENTS.md`, `tests/` string assertions, new `tests/RadiantName.spec.luau` |
| 2 | Core Ice rework | COR-02 | offline | COR-01 (built) | new `src/shared/Logic/EventIceLogic.luau`; `Logic/CoreIceLogic.luau`; `Logic/IceLogic.luau` (layout count override only); `Logic/CoThawLogic.luau` (a new share contributor function; R31's stays); `src/server/Systems/CoreIce.luau`; the melt-rate hook for Core Warmth (one line where R14 boosts multiply); the Core Ice chip controller (`src/client/Controllers/CoThawController.luau` reads `CoreIceLive`); UiText keys `coreIceSoon`; analytics `CoreIceEnd`; `tests/CoreIce*.spec` |
| 3 | Heartwood gate and bounds | SCAR-04 | offline | ZON-01, ALB-01 | new `src/shared/HeartwoodLayout.luau` (rect, passage, gate, court, field rect); new `src/shared/Logic/HeartwoodLogic.luau`; `Logic/WorldLimits.luau` (19 boxes); `Logic/ZoneLogic.luau` (`partAt`, `allowed`); `src/server/Systems/Zones.luau` (open check, presence part, replicate `areas`, gate `Need`); the discovery hook in `Systems/Pets.discover` (one call); `src/server/Data/Template.luau` and `Data/Migrate.luau` (`areas`); `src/client/Controllers/ZonesController.luau` (seal, gate count); `world/Bounds.luau` (invisible walls on the new boxes, the far wall's gate opening, a placeholder seal part); `World.BUILD_VERSION`; QA `heartwood open/close`; analytics `HeartwoodOpened`; UiText keys |
| 4 | Great Ice | SCAR-06 | offline | SCAR-04, COR-02 | new `src/shared/Config/GreatIce.luau`, `src/shared/Logic/GreatIceLogic.luau`, `src/server/Systems/GreatIce.luau`, `src/client/Controllers/GreatIceController.luau` (toast, tree reactions by tag `GreatTreeGlow`, the court block view); `src/shared/Config/Variants.luau` and `EconomyData.json` variants (radiant); `Logic/AlbumLogic.luau` LOOKS and the Bestiary chance line; `Data/Template.luau`, `Data/Migrate.luau` (`greatIce`, `stats.greatIce`, `va` radiant); `src/server/init.server.luau` (start); QA commands; analytics; UiText keys; tests |
| 5 | World part 1 and the Polar wall | SCAR-02, SCAR-03 | Studio | WLD-03, ZON-09 | `world/Landmarks.luau` (BUILDERS.sanctum, `Landmarks.SANCTUM`), `world/Hallow.luau` (no heart tree in part 1; floating chunks), `world/Secrets.luau` (Shrine, Lantern 4), new `world/WallCreep.luau` + one call in `world/World.luau`, `World.BUILD_VERSION`, `tests/World.spec.luau` additions |
| 6 | Heartwood world and the tree | SCAR-05 | Studio | SCAR-04, task 5 merged; COR-02 merged (Systems/Ice) | new `world/Heartwood.luau` (area, tree, roots, court, pockets, gate art, `GreatTreeGlow` tags), one call in `world/World.luau`, the Heartwood `IceField` and the 16-block field in `src/server/Systems/Ice.luau` (spawn keys `inner#n`, rolled with the area `inner`), `world/Bounds.luau` only for keep-offs, `World.BUILD_VERSION`, `tests/World.spec.luau` additions |

**Order and waves** (max 5 agents):
- **Wave 1, in parallel:** tasks 1, 2 and 3 offline, and task 5 in Studio. Their files do not overlap except:
  - `UiText.luau`: tasks 1, 2 and 3 add keys in different blocks. Merge task 1 first; the others rebase.
  - `World.BUILD_VERSION`: tasks 3 and 5. The integrator takes the next free number.
- **Wave 2:**
  - Task 4 starts when tasks 2 and 3 are merged: it reuses `EventIceLogic` and follows task 3's Data fields.
  - Task 6 starts in Studio when tasks 3 and 5 are merged and task 2 has landed its `Systems/Ice` change.
- **Then:** one Studio QA batch covering COR-02, SCAR-01 to SCAR-06: the full matrix at player pace, with 1 and 2+ clients for both events.

**Contracts between tasks.**
- `HeartwoodLayout` (task 3) is the only source of the Heartwood's coordinates, the court and the field rect.
- `GreatTreeGlow` + `Stage` (task 6) is the only coupling to the Great Ice client (task 4), and task 4 tolerates its absence.
- `EventIceLogic` (task 2) is read-only for task 4. A change it needs goes back through task 2's owner or a follow-up.
- `Logic/HeartwoodLogic` (task 3) leaves out species whose `Pets.CONDITIONS` entry has `area = "inner"`. Until rev 148 lands no species has it, so the set is the whole catalogue (120, or 121 with Glimmeye), and the rule needs no change when rev 148 merges.
- `areas.inner` and `ZoneLogic.partAt` (task 3) are read-only for task 4. Rev 148's `SpeciesConditions` area context (its F2 task) reads `partAt` to pass `inner` for Heartwood blocks; whichever lands second wires the call.

**Risks.**
- The Heartwood's runners (R19 chases) must stay inside its rect. `Catch` uses the zone's rect for the leash, so task 3 exposes the part rect and task 6 checks a chase near the gate.
- An old server repairs `va = "radiant"` to normal. Ship task 4's variant with or before the event.
- The tree's visibility through Polar haze depends on the zone's Atmosphere. If it is not visible, keep it visible from the whole Scar (required) and record the Polar view as debt.

## 11. Owner questions not settled

1. Count trades (the Bestiary's found flag) toward the 75 %, or only own catches? *Answered 2026-12-08:
   trades count (owner answer relayed in the SCAR-04 brief; design/owner-input/2026-12-08-sanctum-expansion.md).*
2. 75 % (recommended) or 70 %? *Answered 2026-12-08 (spec rev 154): 70 % ("Знизити до 70 %"), after rev 151
   removed the Embers and moved the 75 % to about 30 h of solo play.*
3. Is a Legendary-floor Radiant pet, at most twice a day, the right size of reward?
4. Core Warmth (melt ×1.2 for 5 min) as Core Ice's reason to join, or a cosmetic instead?
5. Names: the Heartwood, the Great Ice, star shards, Starkeeper, Radiant: keep or rename?

## SCAR-04 as built (2026-12-08)

Branch `feat/scar-04-heartwood-gate` from integration-10 1a5af9f, offline (no Studio). Plan status stays
`todo` (ICE-06 is in progress; design/DECISIONS.md "SCAR-04 Heartwood gate and bounds").

**Contracts for SCAR-05 and SCAR-06.**
- `src/shared/HeartwoodLayout.luau` is the only source of the Heartwood's numbers: `RECT` (x -150..150,
  z -3906..-4246), `CENTRE`, `SIZE`, `FACES` (the wall faces, 3 studs past the rect like a zone),
  `PASSAGE` (x -18..18, z -3903..-3885), `GATE_X`, `GATE_Z`, `GATE_TOP` 25, the seal (`SEAL_SIZE`,
  `SEAL_CFRAME`), `ARRIVAL`, `ENTRY_BAND` (the Ember block, rev 148), `TREE` (40, -4110) with
  `ROOT_REACH` 48, `COURT` (centre (26, -4058), radius 34; both moved west on 2026-12-09, see "Heartwood west
  move"), `FIELD_RECT`, `FIELD_BLOCKS` 16 and
  `fieldSpot(pos)` (out of the court and the roots), plus the tags `GATE_TAG` "HeartwoodGate" and
  `SEAL_TAG` "HeartwoodSeal".
- `Logic/HeartwoodLogic`: `set(catalogue?)`, `target(n)`, `found`, `progress(profile)`, `opens`,
  `isOpen(areas)`, `reachable(zones, areas)`, `stamp`, `sanitize`. The client and SCAR-06 read
  `isOpen` / `reachable`; nothing else writes `areas`.
- `ZoneLogic.partAt(pos)` is `"inner"` in the Heartwood and its gate passage (else nil);
  `ZoneLogic.partBounds("inner")` returns `(CENTRE, SIZE)` in `CatchLogic.bounds`' shape for the catch
  leash (§10 risk: SCAR-05/06 pass it for Heartwood blocks). `areaAt` there is `sanctum`.
- The world: `Workspace.World.Heartwood` (attribute `Part` = "inner") holds `Boundary` (invisible walls
  on `FACES`, a gate on the Scar side) and `Gate` (tag `HeartwoodGate`, attribute `Need` set by the
  server) with `Seal` (tag `HeartwoodSeal`, invisible placeholder, collides). SCAR-05 builds into this
  model: a `Sign` part in `Gate` (the client's sign moves onto it) and a folder `Ice` in `Gate` (melted
  locally for an open player).

**Server.** The R13 presence check and R21 (`Movement.allowedAt`) treat the part like a locked zone
unless `areas.inner` is stamped and the Scar is unlocked: a closed player there is returned at once to
the last safe spot (reason `part`, no toast) and nothing they send counts. `Zones.checkHeartwood` runs on
every new discovery (`Pets.onDiscovered`, deferred, one call in `Pets.discover`) and quietly on load;
it stamps once, replicates `areas` (Sync provider), logs `HeartwoodOpened` (value found; fields the
set's size and play hours) and sends one Notify `heartwood` (toast "The Heartwood is open" and the
zone-unlock effect). No remote opens it. QA: `heartwood(userId, 'open'|'close'|'check'|'move'|'state')`
(QA allowlist + Studio, like the other commands; marks the session QA).

**Data.** `areas = {}` in the template (additive, `Migrate.CURRENT` unchanged); sanitize keeps only
`inner` with a whole, finite, non-negative stamp.

**World.** `World.BUILD_VERSION` 25 (24 is the Amber branch's). The Scar's boundary opens its far wall's
gate; the Heartwood's own boundary and placeholder seal stand behind it. The Scar's visible far wall
(world/Biome) is still solid, so the Heartwood is unreachable in play until SCAR-05 cuts it; the
Heartwood is not in `Bounds.areas()` / `footprints()` / `World.lint` yet (SCAR-05 adds it and moves the
Scar's backdrop out of its footprint).

**Target today:** 91 of 121 (Glimmeye merged) when SCAR-04 was built; since BST-00 and spec rev 154 (70 %) it was
104 of 148, and since spec rev 159 (the Mimic Crate shelved) it is 103 of 147. Tests (rev 154): 84 of 120, 85 of
121 and 104 of 148 on fixtures; rev 159 pins today's 103 of 147.

**Offline checks (2026-12-08).**
- `node tools/rbx-check.mjs`: PASS (format, lint/types 0/0, compile 432 files, Rojo build).
- `lune run tools/sim/run_specs.luau Heartwood.spec WorldLimits.spec Zones.spec Data.spec`: Heartwood
  12 ok / 3 engine skips, WorldLimits 6 ok, Data 13 ok, Zones 7 ok / 4 engine skips and the baseline
  "ZON-01 analytics" failure (AnalyticsService is not emulated offline, unchanged code).
- `--dom World.spec`: 41 ok, 0 failed (incl. the new "SCAR-04 the Heartwood's boundary ..." test).
- Related specs (Album, Trade, TradeHooks, Achievements, Titles, Ui, Rename, Style, Huddles, HubPens,
  Cnt02): 102 ok; Analytics, Pets01, Pets02 and Weather fail to load offline (AnalyticsService,
  HttpService, Workspace not emulated), the known baseline class.

**Studio checklist (the batch QA; not run here).**
1. Engine specs with one player in Play: `Heartwood.spec` (AC4: closed player back in the Scar within
   1 s, reason `part`, `Movement.check` false; open player stays; AC5: one stamp, one toast, one
   HeartwoodOpened, `Need` = 91) and `Zones.spec`, `WorldLimits.spec`, `World.spec`.
2. Two clients, A open (`heartwood open`), B closed: from the Scar, A walks through the seal and B is
   stopped by it (after SCAR-05 cuts the visible wall; before that, `heartwood move`): B is back in the
   Scar at once with no toast, A stays. AC4's "seal collides only for the closed player".
3. AC6: at the gate B sees "THE HEARTWOOD" and "n / 91 species"; A sees the name only. Grant B the 91st
   species: one toast, the zone-unlock effect, the seal opens (and melts its `Ice` once SCAR-05 adds it);
   more finds and a rejoin bring no second toast or event.
4. Rejoin: `areas.inner` saved and loaded; the seal is open on join. A profile at 91+ found without the
   stamp opens quietly on join (one HeartwoodOpened, no toast).
5. From inside a closed Heartwood (QA move): a trace, a ring tick and an unlock are refused (R21).
6. SCAR-05: the visible far-wall cut matches `PASSAGE` (x -18..18, lid 25); the Scar's backdrop leaves the
   Heartwood footprint; the Heartwood joins `Bounds.areas()`, footprints and `World.lint`; Heartwood
   blocks pass `ZoneLogic.partBounds("inner")` to the catch leash (a chase near the gate stays inside).
   The far-wall cut needs an owner: world/Biome (the last zone's solid "N" run and its foot ledges) is in
   no task's file list; SCAR-05 is the natural one (gate art). World.spec "every area is closed" accepts
   the walled opening only while `World.Heartwood.Gate` has no `Sign` part, so SCAR-05's arch turns the
   full gate check back on.

## SCAR-06 as built (2026-12-08, branch `feat/scar-06-great-ice`, offline)

Branch `feat/scar-06-great-ice` from integration-10 9cb2cbe, offline (no Studio). Plan status stays `todo`:
`game-plan start SCAR-06` refused while ICE-06 is in progress. Calls: design/DECISIONS.md "SCAR-06 Great
Ice built".

**Files.** New: `Config/GreatIce` (numbers), `Logic/GreatIceLogic` (pure rules), `Systems/GreatIce` (clock,
presence, eligibility, rise, bursts, settlement, QA), `Controllers/GreatIceController` (toasts, tree
reactions, court view), `tests/GreatIce.spec`, `tests/GreatIceEngine.spec`, `tools/sim/great_ice_probe.luau`.
Changed: `Logic/EventIceLogic` (additive `KINDS` / `isEventKind`), `Systems/Ice` (minimal hook, below),
`IceController` and `BeamController` (the same predicate), `Config/Variants`, `EconomyData.json`,
`Config/Economy` (source "great"), `Logic/AlbumLogic`, `Logic/BestiaryLayout` (`CELL_W` 80),
`Data/Template`, `Data/Migrate`, `Analytics`, `init.server`, `Config/UiText`, and the tests that pinned
five looks (Album, BestiaryResearch, Cnt02, Economy, Soc02).

**Design as built.**
- **Clock.** `Systems/GreatIce.step` runs at 1 Hz. In one pass it reads each player's spot:
  `ZoneLogic.partAt(root) == "inner"` and `HeartwoodLogic.isOpen(areas)`. Occupied seconds count down only
  while at least one player is both inside and open. A step adds at most 2 s, so a stalled loop never jumps
  the clock. The gap is `GreatIceLogic.gap(u)` = min(120, 10 − 50 ln(1 − u)) minutes from the server's
  own `Random`. It is drawn at start and after every end.
- **Nothing before the announcement.** The clock (`left`) lives in server memory only. Its only reader is
  QA `state`. The system writes four Workspace attributes:
  - `GreatIceSoon`: the rise's server time, set only during the 45 s lead.
  - `GreatIceLive`: true while the block stands.
  - `GreatIcePhase`: 1..3 while live.
  - `GreatIceProgress`: 0..1, never down, at most 4 Hz; 1 for 8 s after a crack.

  It has no remote of its own. Clients trace through the usual TraceBegin / TraceUpdate.
- **Presence.** Seconds inside with an open Heartwood, counted in the same pass. It lives in server memory
  keyed by the Player and is dropped on `PlayerRemoving`, so a rejoin starts at 0.
- **Announcement.** Eligibility is fixed at the announcement: open, presence ≥ 600 s, and under 2 full
  rewards this UTC day (`profile.greatIce`). `Notify greatIceSoon` goes only to players whose Heartwood is
  open.
- **Rise.** A Kind `"great"` 16-stud cube stands on the court floor (ground raycast at
  `HeartwoodLayout.COURT.centre`; y 0 until SCAR-05 builds the court). It is a shared event block:
  `Ice.openShared`, with no reserver, no Heat need, the Core tool (no meter, never brittle), and the
  2-second line hold. A stand-in roll fills the block record; its `Species` attribute is "" and it shows no
  pet.
  - **Strength.** n = the eligible players in the Heartwood at the rise, at least 1. The plan is
    `EventIceLogic.plan({ w1 180, exp 0.9, plus 4, lo 8, hi 10 })`. The melt factor is layout dwell /
    (180 × n^0.9). (Rev 156b: w1 165, every tracer at the reference pace; §7.)
  - **Layout.** Built with the `lobby` styles and metric (`LAYOUT_BIOME`). The block's zone stays
    `sanctum`.
- **Bursts.** At each layer burst (`Ice.onShareProgress`), n is set to the players still here who melted
  on that layer, at least 1, and the remaining work is rescaled. Then `GreatIcePhase` + 1.
- **End.**
  - **Cracked** (`Ice.onShareCracked`, kind "great"): every melter is settled once (a per-block guard).
  - **Sunk**: 180 s after the rise or the last progress, at most 600 s after the rise. The block is
    removed and nothing is granted.

  Either way, one `GreatIceEnd` is logged, eligibility is cleared and a new gap is drawn.
- **Settlement** (`GreatIceLogic.settle`; inputs are server state only).
  - **Who counts.** The present participants who melted, n of them (at least 1). A leaver's work entry is
    already gone (`Ice.playerLeft`), but their melt stays in the total.
  - **Full reward:** eligible, with the Heartwood still open, under the cap now, and a contributor (a
    closed line or at least 1/(2n) of the length). It gets:
    - Coins = max(300 s of income, 400 × the Scar base × coin mult) × clamp(share × n, 0.5, 1.5), source
      `GreatIce`;
    - a sleepy pet: `GreatIceLogic.roll`, a Scar Core roll with the tiers below Legendary resting, the
      species conditions applied with `area = "inner"`, then `va = "radiant"`, `cls = "core"`, 1 star and
      a Spark grade from the event's own stream. It is granted through `Rewards.create(src "great")` +
      `release("instant")` + `BlockCracked`, so the reveal card shows it.
  - **The cap.** It counts a pet actually granted (`greatIce.n` + 1). A full collection gets the Coins and
    the toast "Great Ice: Collection full, Coins only." and keeps the day's count. `stats.greatIce` + 1
    for every full reward.
  - **Coins only:** any other melter gets half the Coins (reason presence, cap or share).
  - **Nothing:** a watcher, AFK or a leaver.
  - **R35.** No rest is checked or started. No Ember reward, no title, no achievement.
- **Client** (`GreatIceController`, order 72).
  - **Toasts.** "The Great Ice is rising"; "Great Ice reward! +X"; "Great Ice +X"; the collection-full
    line.
  - **Tree reactions** on `GreatTreeGlow` parts by `Stage`. During the lead, stage 1 pulses (steady at
    0.6 with Low effects) and stage 2 is lit 45 %. Phase p lights the stages below p. The crack lights all
    three, and every ParticleEmitter under a stage-3 part `Emit`s 24 (8 with Low effects). The world's own
    colour and material come back when `GreatIceProgress` clears, with an 8 s fallback. With no tags,
    nothing happens.
  - **Court.** One warm PointLight (brightness 2, range 28) and one gold-mote emitter (rate 6) on the
    live block's hitbox. With Low effects there are none. `IceBreak` shell chunks fly at each burst.
  - The block's chip reads "Great Ice" (IceController).
- **Radiant.**
  - **Palette** (`Config/Variants` order 6): two-tone tint `#D2A452`, highlight `#FFF7E6`, k 0.78,
    sparkle `#FFF1C8` rate 6, ice `#B59A5A`, swatch `#D2A452`. That gives pale parts → pearl, dark parts →
    warm gold, and a mid grey ≥ 60 RGB from Golden's.
  - **Data.** EconomyData `{ radiant, chance 1, source "great" }` goes to `Economy.GREAT_VARIANTS` and
    `VARIANT_IDS`, never the ordinary roll or comets. It has no income effect.
  - **Bestiary.** The swatch reads "Great Ice". `AlbumLogic.greatChanceTable` adds an "X% of Great Ice"
    line, with no rest text, for the Scar's Legendary-or-rarer species.
- **QA** (Studio + allowlist; marks the session QA on profile changes): `greatIce('now' [lead] | 'spawn'
  [n] | 'presence' userId s | 'cap' userId n | 'reset' userId | 'sink' | 'state')`.
- **Analytics.** Three custom events:
  - `GreatIceRise`: value = eligible players here; fields n and lines.
  - `GreatIceEnd`: value = seconds; fields participants, phases and outcome (cracked or sunk).
  - `GreatIceReward`: value = share %; fields kind and reason.

  Economy source `GreatIce` (17 types).

**Numbers.**

| n | work (player-s) | per player (s) | lines per layer (built) | spec clamp(n + 4, 8, 20) |
|---|---|---|---|---|
| 1 | 180.0 | 180.0 | 8 | 8 |
| 2 | 335.9 | 167.9 | 8 | 8 |
| 4 | 626.8 | 156.7 | 8 | 8 |
| 6 | 902.8 | 150.5 | 10 | 10 |
| 8 | 1169.6 | 146.2 | 10 | 12 |
| 12 | 1684.8 | 140.4 | 10 | 16 |
| 16 | 2182.6 | 136.4 | 10 | 20 |

**Deviations (reversible).**
- **Lines per layer stop at 10, as for COR-02.** The work still scales through the melt factor, so the
  modelled durations of `great_ice_sim.mjs` are unchanged. `lune run tools/sim/great_ice_probe.luau 24 lobby
  sanctum` gives the short layers of 72 below.

  | lines | lobby (metric 1 × 1) | sanctum (0.79 × 0.77) |
  |---|---|---|
  | 7–8 | 0 | 0 |
  | 9 | 0 | 12 |
  | 10 | 0 | 48 |
  | 11 | 8 | 72 |
  | 12 | 52 | 72 |
  | 13 | 69 | 72 |
  | 14 | 72 | 72 |

- **Layout biome `lobby`, not `sanctum`.** It holds 10 lines against sanctum's 8, and sanctum Core blocks
  would be rite blocks. The `Biome` attribute is "lobby"; reward, analytics and `Zone` stay sanctum.

**Reward odds** (100,000 rolls, seed 2026). The configured shares are in brackets; every value is within
0.15 pp of the spec.

| Tier | Rolled | Configured |
|---|---|---|
| Legendary | 58.12 % | 58.05 % |
| Mythic | 26.36 % | 26.39 % |
| Celestial | 10.58 % | 10.55 % |
| Transcendent | 3.89 % | 3.96 % |
| Divine | 1.05 % | 1.06 % |

The inner-only Lumenbark Bear (Mythic) and Wandering Bellshrine (Divine) join the live pools once BST-00
registers them. Today a fixture proves the area is passed.

**Economy.** `node tools/sim/economy_sim.mjs --check` PASSED, with no gate failures. Every reported number is the same as in COR-02's report: G1 10/10 windows, zone 8 at 8.50 h, the first Legendary-or-rarer catch at 7.08 h. The sim keeps sourced variants out of the ordinary roll, so Radiant changes nothing there. The Great Ice itself is not modelled: it starts only once the Heartwood opens (about 19 h, after every gated window).

Bounds, analytic and not modelled:
- **Full reward.** About 5 min of the player's income (at least 400 × the Scar base) × 0.5–1.5, plus the instant pet's 15 s catch Coins. At most 2 a day.
- **Coins only.** Half of the full Coins, with no daily limit, about once per 57–59 min of occupied Heartwood time (`great_ice_sim`). That is about +4 % to +13 % of income while a player stays there.
- **Pets.** At most 2 Legendary-or-rarer Scar pets a day. Radiant is visual only.

`tools/sim/great_ice_sim.mjs` is unchanged, because the gap, presence, cap and work numbers did not change. Rerun with `--runs 2000`: stay 59.2 min per reward, hop after each event −4 %, blind hop +589 %, as in the spec.

**Shipping order.** A server older than this build repairs an unknown variant to `normal` on load and
saves it. A Radiant pet that loads on an old server would lose its look. Publish the Radiant variant with
or before the event, and restart every old server when this build goes live ("Shut down all servers", or
migrate to the latest update), so that no old server can load a profile that holds a Radiant pet.

**Offline checks (2026-12-08).**
- `node tools/rbx-check.mjs`: PASS. Format ok; lint/types 0 errors and 1 warning, the existing selene shadowing warning in `tests/Heartwood.spec`; compile 443 files; Rojo build ok.
- `lune run tools/sim/run_specs.luau --dom GreatIce.spec`: 19 ok. 100,000 rolls: Legendary 58.12, Mythic 26.36, Celestial 10.58, Transcendent 3.89, Divine 1.05 %.
- Related set (`--dom`): GreatIce, GreatIceEngine, CoreIce, CoreIceEngine, Heartwood, Data, Titles, Achievements, Cnt02, BestiaryResearch, Album, Soc02, Economy, PetBuilder, IceSilhouette, PetsPanel, CoThaw, RareRest, Analytics and Overheat. Result: 187 ok, 17 engine skips, 13 failed. All 13 fail the same way on the base commit 9cb2cbe: Analytics.spec cannot load (AnalyticsService is not emulated); 10 PetBuilder and 2 Cnt02 model tests have no PrimaryPart or particles offline.
- Full offline suite (all 141 specs, `--dom`): branch 979 ok / 38 failed / 145 skipped; base 9cb2cbe 960 / 38 / 144. The failing tests are identical by name (the offline emulation class).
- `node tools/sim/economy_sim.mjs --check`: PASSED, with no gate failures.
- `node tools/sim/great_ice_sim.mjs --runs 2000`: matches the spec table.
- `node tools/game-plan.mjs start SCAR-06`: refused ("ICE-06 is still in progress"), so the status is left `todo`.

**Studio checklist (the batch QA; not run here).**
1. **Engine specs.** `GreatIceEngine.spec` in Play needs no player and changes no profile. It covers:
   the announcement at 2 s; the toast list (only open players); the rise (cube, court, `LineCounts`,
   factor); monotonic progress at ≤ 4 Hz; a refused trace from a player outside the court; the sink after
   FADE (one `GreatIceEnd` "sunk", nothing granted, new gap 600..7200 s, attributes cleared); the reward
   guard.
2. **One client, open Heartwood.** Set up with `heartwood(uid,'open')`, `heartwood(uid,'move')`,
   `greatIce('presence', uid, 600)`, then `greatIce('now', 5)`.
   - One toast, "The Great Ice is rising".
   - The tree's root veins pulse and the buds glow (after SCAR-05 tags the tree; before that nothing, and
     no error).
   - The block rises in the court 5 s later: chip "Great Ice", no pet inside, a warm light and motes.
   - Melt it alone, in about 4 min at n = 1, 8 lines. Each burst throws shell chunks and lights one more
     stage.
   - At the crack the crown blazes, petals fall, the Radiant pet's reveal card shows the Radiant swatch,
     and the toast reads "Great Ice reward! +X".
   - `greatIce('state')`: `today` 1 and `total` 1; the tree is back to its own colours after 8 s.
   - Repeat with `greatIce('cap', uid, 2)`: Coins only (half) and no pet.
   - Check the Bestiary: the Radiant swatch reads "Great Ice" and fits its cell; a Scar Legendary species
     shows "X% of Great Ice".
   - With Low effects: no light, no motes, no pulse; the stages and bursts stay.
3. **Two or more clients (AC8).** Both open, both at presence 600, then `greatIce('now', 5)`.
   - n 2: 8 lines.
   - Both see the three tree reactions and the progress.
   - Both get a Radiant pet and Coins by share, and their numbers match `greatIce('state').rewards`.
   - A third client who only stands there gets nothing.
   - A third client who melts but has presence < 600 gets half the Coins and no pet.
4. **Hopper scenario.**
   - Client C joins with an open Heartwood, enters the Heartwood during the 45 s lead or after the rise,
     and melts a full share: Coins only (reason presence).
   - C leaves at about 99 % progress: nothing, and the others' shares are not inflated (`state.work`).
   - C rejoins: `presence` reads 0 in `state`.
   - Before any announcement, C's client sees no `GreatIce*` attribute.
   - A closed player (R21) standing in the Heartwood via QA move cannot trace the block.
5. **Daily cap across servers.** After 2 full rewards, `today` reads 2. A fresh server (rejoin) loads 2
   and gives Coins only. Moving the clock past 00:00 UTC gives the next reward. `greatIce('reset', uid)`
   clears the count.
6. **Visual.** Radiant on several species (pale, dark, patterned) in the follower, card, trade and exhibit
   views reads as pearl and warm gold, not Golden. The pale gold ice is readable.
## 12. SCAR-02/03 as built

Branch `feat/scar-02-crater` (from Integration 10 1b8a0e0), `World.BUILD_VERSION` 26. Builders: `world/Landmarks`
(`BUILDERS.sanctum`, `Landmarks.SANCTUM`, `craterXZ`), `world/Hallow` (crater frame, `earthChunk`, bark),
`world/Secrets` (Shrine, Lantern 4), `world/WallCreep` (new, called once from `world/World` after every zone).

**Part 1 (SCAR-02).**
- **Bowl.** The ellipse 76 × 66 (`Hallow.CRATER`), centred behind the old landmark spot along the core's travel. The
  zone's ground is one flat part, so the floor stays level (§3 fallback): three overlapping gold discs at 0.5.
- **Walls and rim.** A berm of 19 wedge pairs (`BERM`, `crestAt`) rings the bowl: a brown torn-earth slope up from
  the floor (a few gold-turned stretches) to a crest on the rim line, 4.5–6 on the far side, about 1.5 on the sides,
  and a longer snow slope outside, capped at 62 studs from the centre (`APRON_REACH`). It is open at the furrow's
  mouth and at the shrine's notch (−6…1 and 45…56 slopes shortened). 21 rim slabs (`RIM`) stand on the crest:
  far ones 3.6–10.4 high with snow, side lips 2–3.3; warm brown earth, gold, pearl and a few warmed rocks (the zone
  folds Rock into its pale sandstone, which read grey and mauve). Three ejecta blocks lie outside.
- **Furrow.** Two bloom-gold strips from the head (32 studs past the rim) into the bowl, between three brown lips a
  side whose crests rise 0.9 → 2.3 towards the bowl.
- **Star-core.** A tilted warm-pearl diamond with a gold side piece and four pearl and gold points; two orange-gold
  Neon crack plates through it, showing as glowing lines round the pieces, and three glowing cracks running on into
  the floor; one PointLight (36 studs, 2.4) on an attachment 15 studs over the core; one motes emitter; four spalled
  fragments. The light column's foot is inside the body (9.5).
- **Over it.** 8 star shards (R34): a gold or pearl crystal (7.8–11.1 long) with the `SunRay` band round its
  middle (the part `SunGateController` paints), a pearl shell base and a gold tip, 42–90 studs up at hand-set
  heights and bearings; 5 earth chunks (`Hallow.earthChunk`); the rev 143 crystal floaters. All `Floating`, tagged
  `HallowFloat`. Landmark models carry axis-aligned pivots, so Biome reads their boxes in world x/z (round 1 found a
  Glacier slab on the furrow's mouth).
- **Secrets.** Hidden Shrine in the far rim's notch, 40.6 studs from the core, facing it; Lantern 4 beside the
  furrow's head.

**Polar gate wall (SCAR-03).** `WallCreep.build` reads the built wall (runs, gate, and everything standing against
the face: posts, plinths, ledges, icicles) and lays, from its own stream (seed 147): 10 big blocks round the gate,
3 fingers on the long side and 2 on the short side that sink and shrink as they go (reach 70 / 40), a fill that
thins with distance, flecks in the gaps, and 4 outliers. Three golds and pearl, SmoothPlastic, 0.25–0.44 proud (legs
0.06 more), gaps of 0.5, L and step shapes (11 at most), 7 crystal points at most. Studio: 48 patches, 61 parts.
Offline seed sweep 140–155: 47–48 patches, ≤ 63 parts, near/far area 2.46–3.53, reach difference ≥ 18.

**Budget (§9), Studio Edit build.**

| | Before (v24) | Round 1 | As built (round 3) | Cap |
|---|---|---|---|---|
| Sanctum landmark parts | 313 | 282 | 257 | ≤ 313 |
| Sanctum zone parts | 4,724 | 4,737 | 4,675 | — |
| Sanctum lights / emitters / Neon | 4 / 9 / 59 | 3 / 7 / 50 | 1 / 7 / 50 | ≤ 6 / ≤ 10 / ≤ 110 |
| Sanctum materials | 8 | 8 | 8 | ≤ 8 |
| Wall patches parts / lights / emitters / Neon / materials | — | 46 / 0 / 0 / 0 / 2 | 61 / 0 / 0 / 0 / 1 | ≤ 70 / 0 / 0 / 0 / ≤ 3 |

**Checks.** Strict PlacementLint 0 failures; ConnectLint 0 (sanctum, polar); CoplanarLint 0 (sanctum, polar);
SpatialAudit on the landmark: Crater "floating gap 60" (its buried core corner reads as a floating box: false
positive) and Crater ↔ LightColumn clip 2.0 (intended); SmoothPlastic 70 % of the landmark's surface (the bloom's
painted look, by design).

**Visual review.** Fixed cameras, images in `C:/Noctivane/Sandbox/thaw-a-pet/scar-crater/` (`before_*`, `after1_*`,
`after2_*`, `after3_*`). Round 1 by an opus visual-review subagent; rounds 2 and 3 judged in the world agent (the
5-agent cap refused the review subagent three times).
- Round 1: A fail (raised round plaza, even dark slabs, grey floor, flat furrow), B partial (chunks pass; shards as
  charcoal pegs, core as a crate), C mostly pass (Glacier slab on the furrow), D pass, E fail (tan and grey mid-wall
  band, nearly mirrored), F partial.
- Round 2: the slab gone; the core and shards still pale; berm slopes in the floor's colour, so still a plaza; the
  wall still a tan, grey and white mosaic band.
- Round 3 (kept): A partial (brown earth walls and a gold floor read as a crater from the rim and the furrow; from
  high it is still a flat gold disc ringed by rubble), B partial (glowing gold crack lines now read; the body still
  white-grey under the cold grade; shards larger), C pass, D pass (Lantern 4 grounded at the furrow head; shrine on
  the rim by measurement), E partial (clumps by the gate, uneven sides; the patches read as flat stickers at player
  eye, the points as grey dice), F partial.

**Open debt (ranked).**
1. The crater reads as a flat gold disc from high cameras: a real dip needs the zone's ground cut under the bowl
   (Biome-owned base part) or a sunk floor ring.
2. Wall patches read as flat stickers at player eye: give big patches a second inset relief slab, brighter yellow
   gold, crystal points as gold prisms (the blizzard grade tints them tan).
3. The star-core body reads white-grey: warmer, more saturated pearl or a gold-led body.
4. The furrow's head ends in a 0.62 plank edge (reads as a ramp): taper it with a wedge into the snow.
5. Phone views deferred (phone pass).

### Rev 153 as built (SCAR-07, 2026-12-08)

Branch `feat/scar-crater-r2` (from 18b9430), `World.BUILD_VERSION` 27. Studio via rbxm patches into the Edit place
(Rojo serves Integration 9), restored afterwards, not saved. Owner input: `design/owner-input/2026-12-08-no-round-shapes.md`,
`2026-12-08-asset-joints.md`.

**What changed.**
- **Pit.** `Landmarks.groundCut` measures the crater's surface under the snow on a 1-stud grid, merges it into
  rectangles and Biome cuts the zone's base there down to −4.6 (an opening that would show the base's cut side is a
  build error; patches over the cut are dropped). The berm's inner slopes are all brown earth (`WALL_EARTH`,
  `BAKED_EARTH`); a scorched dark bank (#5C3A22) at −2.2; a low lip closes the furrow's mouth. Discs and the gold
  furrow strip are gone.
- **Pool.** Five stepped rows (about 29 × 24) filled by one Neon melt (#FF7A10) and one glossy skin (#FFA42A,
  transparency 0.78, reflectance 0.3) at −2.5; eight hot square glints (#FFE15A) and five crust flakes ride on it
  and drift (`HallowFloat`); heat motes. The bank pieces cover everything outside the rows, so the outline is the
  rows' steps with no stacked parts.
- **Hazard.** One invisible `HazardPool` box over the same extent, from under the bed to 0.1 over the skin (the bank
  is 0.3 higher). `Systems/Hazards` (server, no remote), `Logic/HazardLogic` (0.5 s grace, 15/s, 0.25 s tick,
  1 s reset, 1 s max step), `HazardController` (sizzle loop and sparks only). Pets, runners and ice are never
  damaged; `hazard(uid, "immune")` in Studio only. Analytics `HazardDeath` (seconds in the pool; kind, zone).
- **Core and column.** `Hallow.CRATER.CORE` 5 (past the pool's middle, open melt before it), sunk 0.3, warm gold-led
  pearl (#FFD27A, #FFEDC2, gold #FFA526, sheen 0.15); two crack plates carry `LogicOk` (only their glowing rims
  show). Square light column 900 tall, foot at 1.7, inside the body.
- **Debris.** 4 more earth chunks and 4 more star shards, 99–215 studs up in uneven clumps; client bob 0.6–1.4 studs
  over 4–8 s (`HallowFloatController`), still under Low effects or Reduced Motion.
- **Square zone.** `Kit.square` makes every Cylinder or Ball in `Biome.SQUARE` zones (the Scar) a Block; stepped
  ground patches; mitred path bends (straights trimmed by (w/2)·tan(turn/2), two flat wedges in the outer corner).
- **Wall creep.** Up to 64 patches over the whole Polar face to its top, densest at the gate; #FFD447 and #FFEAA8
  (the Scar's #F4C64E and #EBD9A2 read khaki and grey under the Polar grade); a raised slab in the other tone in one
  corner of big patches; short chunky gold prisms (#FFBE2E) with a tip. `MAX_PARTS` 104.
- **Tools.** LogicLint leaves a part waived for `material` out of its object's glow sum (LogicLint.spec case).

**Budget, Studio Edit build (patch 5).**

| | Rev 147 (v26) | Rev 153 (v27) | Cap |
|---|---|---|---|
| Sanctum landmark parts | 257 | 302 | ≤ 313 |
| Sanctum zone parts | 4,675 | 4,802 | — |
| Sanctum lights / emitters / Neon | 1 / 7 / 50 | 2 / 8 / 51 | ≤ 6 / ≤ 10 / ≤ 110 |
| Sanctum materials | 8 | 8 | ≤ 8 |
| Wall creep patches / parts | 48 / 61 | 58 / 90 | — / ≤ 104 |

**Checks (Studio, patch 5).** Strict PlacementLint 0; ConnectLint and CoplanarLint 0 (patch 4, same geometry);
SpatialAudit on the landmark: floating 0, sunk 0, clipping 1 (Crater ↔ LightColumn 7.3, intended), rows 0,
mirrored 0; LogicLint sanctum 4 advisory (the shrine 83 % in view; Glacier icicles on the three wall runs, 40/38/21
parts: the Bounds walls, untouched). Full Studio test run 1,104 passed, 3 failed, 156 skipped: Arc01 ARC-01-AC1 and
Seams rev 115 fail the same way on Integration 9's tests in this place; Beam rev 149 is a Color3 compare of equal
values (from main). Play: 15 hp/s after 0.5 s (100 → 96 at 0.78 s, 56.8 at 3.6 s, R15 hip 2), death logged
`HazardDeath 7.7`, the immune flag held 100 hp for 2.5 s in the pool, sizzle and sparks on the client, 38 of 40
floats moving, 0 under Low effects, no runtime errors.

**Visual review.** Fixed cameras `C:/Noctivane/Sandbox/thaw-a-pet/scar-crater-r2/cams_r2.json` and `cams_r3.json`;
images `before_*`, `after1_*`, `after2_*`, `after3_*` in the same folder; rounds 2 and 3 judged by an opus
visual-review subagent.
- Round 2 FAIL: pool a flat yellow floor with white dashes; core as khaki crates; beam entry not visible; gold
  berm slopes and a gold V at the mouth; creep framed stickers in khaki and grey, pencil crystals; shrine on flat snow.
- Round 3 FAIL, kept as the best of three (the loop's bound): fixed the berm colour, the V, the beam entry
  (`after3_beam_entry` PASS) and the crystals; creep improved; joint_path PASS. Still failing: the pool reads as a
  mustard floor with pale markings, the core as resting on the pool and pale lemon, the creep as rectangular plaques
  in a mid-wall band (measured: highest patch top 26.8, 10 of 58 patches in the top quarter of 2–28).

**Open debt (ranked).**
1. The pool does not read as liquid. Colour tweaks did not help in three rounds: the Neon melt renders mustard under
   the zone's grade and the 0.78 skin shows no gloss in daylight. Needs a technique trial in a test scene first
   (scrolling Texture on the skin, a darker rim gradient, emitted light onto the bank and core).
2. The core reads as resting on the pool: sink it to the spec's half with an `AuditIgnore` waiver instead of
   raising it (round 3 raised it to clear SpatialAudit's sunk check).
3. Wall creep reads as rectangular plaques in a band: irregular stepped outlines, more patches high on the face,
   fewer near-mirrored sides.
4. Top view: the berm reads as a square with evenly spaced rim slabs (a PlacementLint pass, but a row by eye).
5. Furrow head reads as a raised plank; glassy snow wedges beside it and on the berm (texture seam).
6. Hidden Shrine reads as a box (LogicLint: 83 % in view); it sits 48 studs from the core on the far rim, not in
   the notch (Secrets' AABB search finds no room there).
7. Column a hairline from far; high debris thin from the pillar view.

## Scar ground polish (2026-12-09, branch `fix/scar-ground-polish`)

Owner screenshots `C:/Noctivane/Sandbox/thaw-a-pet/coord/owner-scar-13..17.png`, `owner-wall-scar-gate.png`,
`owner-wall-flat.png`. `World.BUILD_VERSION` 28. Closes debts 3 and 5 of the rev 153 list above.

1. **Thin ground strips removed.** The "veins" (`Hallow` step 4: 77 thin flat gold and cream strips, 0.06 proud
   of the snow, running from the crater over the zone) are gone; no zone has a `Ground/Veins` folder.
2. **Crater tail (furrow).** The thin tilted lip wedges, the mouth's earth wedge, the plank at the head and the
   pale rim masses beside it are replaced by a stepped landform: one torn-earth floor strip (`Floor`), on each
   side four inner earth blocks (`BankP1-4`, `BankH1-4`, 0.8 to 2.8 high, rising towards the bowl, uneven lengths
   and widths, the two sides differ) and four lower outer snow blocks (`Heave*`, joints staggered 0.35 from the
   earth's so no end faces meet in one plane), a low earth heap and its snow across the head, three clods (one
   gold-turned) on the floor. Everything a level block standing on the ground or the floor. The two rim slabs
   next to the mouth (phi 152 and -147) turn from pale rock to earth. `ridge()` (the long pale bar) is removed.
3. **Ground colour patches** (`Biome.patchCells`, `Biome.blob` square branch, `Hallow` step 3). A square zone's
   patches are clumps of 2 to 3 stud cells grown from a seed, holes filled, merged into as few rectangles as the
   outline allows, with 1 to 3 tone sub-clumps (lighter and darker than the patch). Tops are 0.03 over the snow
   (0.03 more per overlapping patch, `PATCH_TOP`, `PATCH_STEP`), 0.2 thick, no shadow, so there is no visible
   edge. Bloom patches are Snow with the `TP_Snow` variant in three golds (`Hallow.GROUND_TONES.hallowed`
   `#FFE6A2 #FFD36C #F2B64A`), the turning front three creams, moss three greens. Other zones keep round blobs.
4. **Frozen ponds** (Scenery `squarePond`, used by `frozenPond` in a square zone). Replaced, not removed: the
   stacked teal discs on two posts are now a pond set into the ground: a stepped blocky outline of ice rows 0.08
   over the snow (`#DDEEF3`, under them a darker deep layer), a broken rim of stones and snow blocks straddling
   the edge, two reed clumps of thin blades with one cattail head each. Same draws as the round pond, so the
   zone's later layout does not move.
5. **Polar face of the Polar-Scar wall** (`world/WallCreep`, rewritten). The 58 beige sticker patches are gone.
   The two wall runs either side of the gate become a core set back 2.5 studs plus a face layer of blocks 2.5
   deep, flush on the face plane, tiling the face from the foot to the wall's top on a 3 x 2.4 grid. Infected
   clumps (stepped cell clusters grown from seeds, uneven sizes) take the Scar wall's sandstone (`TP_Sandstone`,
   `#D9D2C0 #E3D9C1 #CDC2A7`) and now and then its gold (`#E6B24A`, at most 3 clumps a side); the rest of the
   face is the wall's own ice. Dense at the gate and thinning out: reach 82 studs on one side, 52 on the other
   (seeded); crest blocks and foot ledges within 0.8 of the reach turn sandstone with a chance falling from 0.75
   at the gate. 81 face parts (cap 260). The Scar's own walls are unchanged except their icicles (below).
   Swappable: `WallCreep.build` is one call in `World`; removing it leaves the plain wall.
6. **Scar wall icicles** (`Biome.WARM_ICICLES`, `Biome.icicleLook`). The gold icicles were Glacier on
   `#ECC261`, which renders green (LogicLint material rule). They are now gold-tinted ice: SmoothPlastic
   `#FFD978`, transparency 0.18, reflectance 0.25. Other zones keep Glacier icicles in their ice accent.

## SCAR-05 as built (2026-12-09, branch `feat/scar-05-heartwood`, offline; Studio checks pending)

**Built** (`world/Heartwood.luau`, called by `World` after `Bounds.buildHeartwood`; every coordinate comes from
`Shared/HeartwoodLayout`):

- **Ground.** A bloom snow floor with toned flush patches: moss in the pockets, gold near the tree, pearl farther
  out.
- **Walls.** Walls on the three closed sides, the same height as the Scar's (bodies, snow lips, crests, low ledges,
  warm icicles), and two stubs that close the border strip out to the Scar's side walls.
- **Backdrop.** A closed ridge straight behind the far wall, so nothing reads as a way onward, and crags beyond the
  side walls. The Scar no longer builds its own far-side backdrop (`Biome`: `nextZone == nil` and not the Scar).
- **Gate.** The Scar's far wall is cut at x = 0 (`NW` and `NE` runs; `Biome` opens it as for a next zone).
  - The passage floor and a bridge over the passage.
  - A root arch on the Scar's face with the `Sign` plaque that `ZonesController` writes on.
  - Root buttresses on the Heartwood's face.
  - Radiant ice in the passage (`Gate/Ice`, non-colliding). The SCAR-04 seal and boundary are unchanged.
- **Path and court.** A winding stepped path runs from the gate to the court. The court is a level square plaza
  (54 studs, top 0.52) with a gold inlay where the Great Ice stands. It is clear of every part from ankle to head
  height across radius 34.
- **The tree** (`GreatTree`, Persistent, 182 parts). A twisting trunk of 8 faceted box segments with glowing seams.
  - The crown: 7 limbs (beam chains whose ends overlap at the elbows, with no joint blocks) and flat leaf pads in
    gold and pearl in uneven tiers, with hanging crystal clusters.
  - Size: 213 studs tall, crown 172 × 144 (four tiers of pads on the leader, 150–200 up, for a dense far
    silhouette).
  - Nothing above the lower trunk collides, so the crown cannot be stood on.
  - Foot at `HeartwoodLayout.TREE`, which the court and path wrap round.
- **Roots** (`GreatRoots`, 72 parts). 7 roots on fixed, uneven bearings. Each root is a chain of sloped segments
  with a wider, lower flare block along it, giving a stepped cross-section instead of a bare ramp.
  - Three are climbable (attribute `Climbable`):
    - tops 20, 21 and 19;
    - narrowest 7.0–7.7 studs;
    - steepest 31–33°;
    - steps under 1 stud from the tip to the top.
  - The other four are lower (tops 10–15).
- **Great Ice contract.**
  - `GreatTreeGlow` stage 1: the root veins.
  - Stage 2: the crown buds.
  - Stage 3: the crown blaze plates; the petal emitter is under one of them.
  - `GreatIce.courtFloor`'s ray finds the plaza at the court's centre.
- **Decor.** Two surviving pockets of old frozen woodland (Hallow kit, `Field.reach` for a longer bloom falloff)
  and five bloom clumps near the walls. No decor lies within 24 studs of the gate-to-trunk line. PlacementLint,
  ConnectLint and CoplanarLint all report 0.
- **Field.** The `Field` folder, tagged `HeartwoodLayout.FIELD_TAG = "HeartwoodField"`, not `IceField`, so no
  zone-keyed system mistakes it for the Scar's field. It carries the IceField attributes (biome `sanctum`), plus
  `Part = "inner"` and `Blocks = 16`.
  - `Systems/Ice` adds it as a field keyed `inner`:
    - 16 slots `inner#1..16`;
    - class caps counted per field;
    - refills keyed by field;
    - rolls through `RareRest.roll(..., area = "inner")`, which puts `area` into the species-condition context
      and shares the Scar's rest clocks.
  - `IceSpawnLogic.reject` returns `"keepout"` when `field.keepOut` reports a spot. The Heartwood's keep-out is
    `not HeartwoodLayout.fieldSpot(p, radius)`: FIELD_RECT and the court and root-reach circles, each grown by
    the block's footprint.
  - The overlap query ignores the Heartwood's Ground and Path, as a zone's does.
- **Runners.** `Systems/Catch` adds the Heartwood's Ground and Path to the walkable floors. A runner released in
  the Heartwood is bounded by `ZoneLogic.partBounds("inner")` instead of the Scar's rect. The wide re-freeze
  search (`Catch.zoneSpot`, optional `part`) uses the Heartwood's field, with its keep-out, for a pet that got
  away there.

**Budget** (`Heartwood.budget`, without ice):

| Item | Built | Cap |
|---|---|---|
| Parts | 1,479 | 1,600 |
| Tree parts | 182 | 450 |
| Lights | 4 (2 crown, gate, court) | 5 |
| Emitters | 4 (petals, 2 crown motes, gate motes) | 6 |
| Neon parts | 13 | 60 |
| Materials | 7 (Cobblestone, Glacier, Grass, Neon, Sandstone, SmoothPlastic, Snow) | 8 |

**Cameras (AC6).** `Heartwood.cameras()` returns the six fixed views:

- Scar entry;
- crater rim;
- inside the Heartwood's gate;
- the court;
- the top of the first climbable root;
- the far (entry) end of Polar.

The Polar camera stands a third of the way across Polar's far end. On Polar's centre line, Polar's
landmark hides the lower third of the crown (an offline ray test found 76 of 204 crown samples blocked at x = 0).

`tools/sim/heartwood_probe.luau` prints them. `tools/sim/heartwood_render.py` (Blender, flat colours, no Roblox
lighting) renders them offline from the probe's `--dump`.

**Visual review** (one opus review of the six offline renders, `C:/Noctivane/Sandbox/heartwood-scar05/`):

- Close views: MINOR.
- Scar entry and Polar's far end: FAIL, for one main reason. The SCAR-02 crater's star beam (a 900-stud Neon
  column at x 31, z −3687) and its column of floating debris stand on the line from the south to the tree
  (x 40). From the Scar's entry and from Polar the beam crosses the crown, and the debris clutters it.
- Fixed after the review:
  - the crown is fuller and higher (four leader tiers, pads about 25 % bigger and thicker);
  - the crystal clusters are bigger;
  - the Polar camera moved off the landmark's axis.
- Not changed: the crater (SCAR-02, out of scope) and the tree's place (`HeartwoodLayout.TREE`, SCAR-04).
- Owner or coordinator decision: accept the beam in front of the crown (the star's radiance rising to the tree),
  mirror the tree and court to x −40 / −26 in `HeartwoodLayout`, or move the beam. Mirroring clears the beam from
  the entry by about 11°; the world builder follows the layout. **Resolved 2026-12-09:** the owner chose option 2,
  the tree and court on the west side (see "Heartwood west move" below).
- Left as is:
  - the open clearings, which hold the 16 field blocks at run time (the renders have no ice);
  - the gate's radiant ice panel (the SCAR-04 seal);
  - small gaps between the root wedges.

**Dependency gaps and debt.**

- Players standing in the Heartwood count toward the Scar's crowd slots (`slotsIn` counts by zone).
- The Ember block's entry-band spawn for inner-only species (rev 148) is not part of this task.

**Studio checks pending** (Studio was busy during the build):

- A live build with World.spec, Materials.spec and HeartwoodWorld.spec in the engine, with ConnectLint on the
  installed world.
- A Play run with a Scar-open player:
  - 16 `inner#n` blocks in the clearings;
  - refills;
  - an inner-only species rolling there;
  - a runner kept inside the Heartwood;
  - the root climbs at player pace;
  - the Great Ice in the court with the tree stages.
- The six camera screenshots with Roblox lighting and haze, including the silhouette from Polar's far end.
- The phone frame rate with the Persistent tree (deferred with the other phone checks).


## Heartwood west move (2026-12-09, branch `feat/heartwood-west`, offline; owner decision, option 2)

The owner chose option 2 of the SCAR-05 review: the giant tree and its court move to the west side, so the
SCAR-02 star beam (x 31, z −3687) and its floating debris no longer cross the crown from the Scar's entry or
from Polar's far end. The crater and its beam are unchanged.

**Layout** (`Shared/HeartwoodLayout`, the only source):

- `TREE` (−66, −4110), was (40, −4110). The depth (60 % in) is unchanged.
- `COURT` centre (−47, −4057), radius 34, was (26, −4058). It stays on the gate side of the tree, on the
  centre-line side, 54 studs from the trunk. The walk from the gate is about 158 studs.
- Everything derived follows: the field keep-outs (`FIELD_KEEP_OUT`), the root fan (`Heartwood.rootBearings`
  is measured from the court's direction, so the climbable roots still flank the court and one runs out
  behind the tree), the court's frame and the Great Ice's court (`GreatIce`, `GreatIceLogic.inCourt`).

**World** (`world/Heartwood`, `World.BUILD_VERSION` 35):

- The path runs from the gate first east to (12, −3945), then back west through (−9, −3994) to the court
  (its end under the plaza).
- Re-placed, not mirrored:
  - two woodland pockets: a big one in the open east half, (96, −4034) r 26; a small one in the far west
    corner behind the tree, (−106, −4210) r 19;
  - five bloom clumps at uneven spacing near the walls: (−86, −3938), (74, −3946), (−127, −4038),
    (124, −4172), (44, −4216).
- The court camera stands in the court's frame (behind the court, a little to its right), so it works on
  either side.

**Ray test** (`tools/sim/heartwood_sight.luau`). It casts one ray per pixel (1280 × 720, 70° vertical field of
view) over the crown's screen box from the two cameras of `Heartwood.cameras()`. A crown ray is blocked when
it meets one of these in front of the crown:
- the column's camera-facing glow (12–20 studs wide);
- its Neon core;
- a part of the `Floating` debris (101 parts).

"Interior" counts the blocked rays more than 3 px inside the silhouette. The gap is the narrowest same-row
distance between the crown and the glow or the debris.

| Camera | Tree x | Crown rays | Blocked by beam or debris (glow / core / debris) | Interior | Gap to the glow | Gap to the debris |
|---|---|---|---|---|---|---|
| Scar entry | 40 (before) | 5,019 | 1,705 (34.0 %): 1,251 / 336 / 1,064 | 1,000 | 0 | 0 |
| Scar entry | **−66** | 5,004 | **0** | 0 | 24 px (2.7°) | 16 px (1.8°) |
| Polar far end | 40 (before) | 1,674 | 190 (11.4 %): 104 / 33 / 106 | 46 | 0 | 0 |
| Polar far end | **−66** | 1,695 | **0** | 0 | 27 px (3.0°) | 10 px (1.1°) |

- Other parts in front of the crown: none from the Scar entry. From Polar's far end, 44 rays (2.6 %; 20 before)
  hit the crest of Polar's own far wall (`NWCrest4`) under the crown's lowest pads.
- Why −66 and not −40. A scan (`--scan`, 2 px rays) clears both views from x −50 west. At −50 only 8 px stay
  between the crown and the debris from the Scar entry. Studio's `Random` is not the offline stream, so the
  limbs' ±8° jitter and the pads' turns differ there and can move the crown's east edge by a few pixels;
  −66 keeps 16 px.
- The crown's west edge stays inside the west wall line (x −150). Nothing in the crown collides.

**Checks** (offline, the probe):
- Budget: 1,390 of 1,600 parts (the pockets hold 28 and 25 props), tree 182 of 450, 4 lights, 4 emitters, 14 Neon
  parts, 7 materials.
- Roots: the climbable ones have tops 20, 21 and 19, are 7.4, 7.7 and 7.0 at their narrowest, and are at most
  32.0°, 32.6° and 31.3° steep.
- Placement, connect and coplanar lints: 0.

**Renders** (`tools/sim/heartwood_render.py`, flat colours, no Roblox lighting):
`C:/Noctivane/Sandbox/heartwood-west/` holds:
- the six camera PNGs and `hw.json`;
- `sight_before.txt`, `sight_after.txt`, `scan_before.txt`.

One look (this agent) at the two problem views:
- Scar entry: the beam and the debris column stand clear to the right of the crown, which sits over the gate
  arch.
- Polar's far end: the crown stands to the left of the beam. The nearest debris is about 1° to its right, so they
  read as neighbours. The crown is small at about 1,120 studs, as before.

The other four views were not reviewed.

**Studio checks pending:** the six camera screenshots with Roblox lighting and haze (the glow is a Beam, modelled
offline as a ribbon), and the rest of "SCAR-05 as built", Studio checks pending.

## Crater side, ×3 tree at the centre, grove (2026-12-09, branch `feat/heartwood-side`, offline; owner orders)

Studio QA 2026-12-09 (`docs/qa/STUDIO-VISUAL-WORLD-2026-12-09.md`) found the crater and its star beam at
x ≈ −31 in Studio and +31 offline (V38), and the Polar far-end camera inside an ice block (V41). The owner then
ordered: the crater stays where the live game builds it (left, x −31) and is made deterministic, the beam is not
moved or shortened; the tree three times bigger at the Heartwood's centre; decorations round it so the zone does
not feel empty.

**Root cause (V38).** `world/Biome` rolled every zone's landmark side `sx` from the zone's seeded `Random`
(`rngs.ground`). Roblox's `Random` is not the offline Lune stream (`tools/sim/lune_env.luau`, xorshift), so the
same seed gave −1 in Studio and +1 offline for the Scar. Everything derived from `sx` flipped with it: the crater,
the beam, the debris, the Core clearing side and the secrets.

**Fix.** `HeartwoodLayout.CRATER_SIDE = -1` (the live side). `Biome.LANDMARK_SIDE[sanctum]` pins `sx` to it; the
roll is still drawn, so the stream that follows is unchanged. The root carries `LandmarkSide`. Offline the column
now stands at x −31.0, as in Studio. `tests/World.spec` and `tests/HeartwoodWorld.spec` check the attribute and
the column's side.

**Offline/Studio divergence that remains** (each from the engine's `Random`; layouts are checked by the lints in
both engines, nothing here is pinned):
- Every other zone's landmark side (offline: amber −1, birch −1, coral −1, forge +1, grotto +1, pine +1, polar
  +1). Polar's side moves its landmark, slabs and slick sheets: that is why V41's fixed camera stood in ice.
- Scar: path waypoint jitter, thaw patches, encasement slabs; debris turns, shapes and float periods (their
  positions are fixed tables); ejecta turns; crater props' yaw; the Hallow bloom decor.
- Heartwood tree: trunk yaw and twist, limb jitter (±8°), reach, rise and bend, pad turns and thickness,
  crystals and buds. At ×3 the same jitter moves the crown's outline three times as far.
- Heartwood: root rolls (veins, fungus shelves), wall and gate detail, ground, pockets, clump jitter, and the
  grove (its spots are shuffled; every spot passes the same geometric checks).
- Runtime field spawns use the engine's `Random` (consistent within one engine).

**The tree, before → after** (`Heartwood.TREE_SCALE = 3`, the built parts scaled about the foot; same 182 parts):

| | before (west build) | after |
|---|---|---|
| foot | (−66, −4110) | (0, −4076), the zone's centre |
| height | about 213 | 638.9 |
| crown | about 172 × 144 | 515.7 × 432.9 |
| roots | reach up to 48 | 7 roots, reach 76–112 |
| climbable roots: tops / narrowest / steepest | 20, 21, 19 / 7.4, 7.7, 7.0 / 31.3–32.6° | 24, 26, 23 / 17.6, 18.3, 16.9 / 20.9–21.4° |
| court centre | (−47, −4057) | (−12, −3978), 98.7 from the trunk, 73 from the gate |

Only parts below 60 studs collide (R13: the highest standable top + 3 + 7.5 stays under the 200 wall top). The
crown overhangs the Heartwood's walls (the zone is 300 wide) but stays inside the world box.

**Streaming and LOD** (Creator Docs, `ModelStreamingMode` and `ModelLevelOfDetail`, fetched 2026-12-09). The tree
stays `Persistent`: "sent as a complete atomic unit soon after the player joins and before
`Workspace.PersistentLoaded` fires … never streamed out". Scaling keeps 182 parts, so the join payload does not
grow. `LevelOfDetail` (StreamingMesh, SLIM) only draws a stand-in for models outside the streaming radius, so it
does not apply to a model that is never streamed out. It stays unset.

**Shadows and performance.** The crown is 157 large boxes (12 triangles each); triangle and draw-call cost is
unchanged by scale. Its shadow now covers most of the Heartwood at most sun angles, so the court, the field and
the Great Ice stand in shade: needs a Studio look. The petal emitter rose with the crown (about three times
higher), so petals take longer to reach the court.

**Haze (V41b).** Lighting is unchanged (Atmosphere Density 0.46, Offset 0.1, Haze 2.4). The docs say density
obscures in-game objects with distance. The Polar view is about 1,080 studs from the trunk. The 213-stud tree was
lost in the haze there; the 640-stud tree is three times the angular size at the same distance, so it should read
as a silhouette. Not measurable offline: Studio check.

**Sight test** (`tools/sim/heartwood_sight.luau`, per pixel, 1280 × 720, FOV 70; crater at x −31):
- Scar entry (6, 7, −3448): 3,695 of 50,199 crown rays blocked (7.4 %): glow 3,266, core 778, debris 429.
- Polar far end (100, 7, −2996): 460 of 16,792 (2.7 %), all the beam's glow (101 of them also the core); debris
  stays 17 px (1.9°) clear.
- Trunk scan (2-px rays, Scar entry / Polar): x 0: 921 of 12,549 / 115 of 4,202; x 60: 960 / 115; x 120: 384 /
  36; x 150: 111 / 0. z ±30 is about the same.
- **The beam still crosses the crown.** The ×3 crown is 516 wide, wider than the Heartwood (300). From the Scar
  entry it spans about ±22°, and the 900-tall beam at x −31 (about −8°) falls inside that span for every trunk
  position in the zone. A centred tree does not clear it. The old west build (×1, tree −66, crater +31 offline)
  was 0 % in both views. Beam options were dropped by the owner; this is reported, not gated.

**V41: Polar's far camera.** `Heartwood.polarCamera(viewContext(world))` picks the eye from the built geometry. It
searches a grid at eye height 7 near Polar's far end for an eye with 2 studs of clear air
(`EYE_CLEAR`), the fewest beam crossings and the fewest hidden crown samples. Offline it picks (100, 7, −2996):
eye gap 6.6, 12 of 157 crown samples hidden, 10 beam-box crossings. The old fixed spot (−80, 7, −2986) had 30
hidden and 43 crossings. In Studio, call `Heartwood.cameras(workspace.World)`: Studio's Polar differs, so the
offline coordinates do not carry over.

**The grove** (`buildGrove`, `buildWalkLamps`, fungus shelves in `buildRoots`):
- Eight clumps (`Heartwood.GROVE`) in the six wedges between the roots (court wedge excluded). Each clump has a
  hero in an inner band (64–86 studs) or outer band (90–108), and its companions 2.5–11 studs off.
  - Heroes: radiant saplings (Hallow willow 2.6, rowan 2.7, fir 3.2), mossy boulders (2.4–3.2), crystal blooms,
    and fallen crown pads.
  - Companions: crystal blooms, snowdrops, light lilies, juniper.
  - `FallenPad` (new): two crossing gold plates, a smaller plate, a pearl cap, the twig's stub.
- A clump that finds no ground in its wedge tries the wedges either side, so Studio's different stream still
  places all of them. Offline 19 props + the shrine; all eight clumps placed.
- `KeeperShrine` (new, 10 parts) in the court's wedge, 104 studs from the trunk, facing the court: stepped plinth,
  two square posts (one broken, its top lying beside), the lintel fallen in front, a lantern (Neon core).
- Two lanterns beside the walk (`Walkways.lamp`, Dressing.Furniture, Architectural "path lamps"), one on each
  side and on different legs, 20 studs apart (offline (9.2, −3940.7) and (−5.0, −3913.0)). The walk is short now
  (legs of about 23 and 32 studs), so they keep only off the gate's passage, the arrival spot and the court. The
  tree's and roots' boxes are left out of their touch check because the crown's box spans the whole zone.
- Fungus shelves: on three-quarters of the lower flares of the non-climbable roots (8 offline). Each shelf is
  1–3 stepped brackets on the face away from the vein, with a glowing gold rim under each (`LogicOk`). The shelves
  collide.
- Keep-outs: trunk 62 + r, every root line (half width + r + 2), court r + 10, the path, the gate's view of the
  trunk, the walls. Every part stays inside the field's keep-out round the tree (`GROVE_OUTER` = 120): the 16
  inner blocks keep every clearing they had.
- Props larger than usual sink at most 0.9 into the ground.
- Bug fixed on the way: `Hallow` set shards on top of a squared cylinder by the part's Y size, but squared
  cylinders keep their axis on X. Scar `Cluster34.stump2` floated 2.58 studs; shards now use the part's vertical
  axis.

**Field capacity** (`tools/sim/heartwood_field_capacity.luau`, the AC4 placement over 40 seeds). The ×3 tree
keeps a 120-stud disc clear (`FIELD_KEEP_OUT`, root reach 112 + 8), so the 16 inner blocks share the bands at
the near and far ends and the corners. With one try per slot, 4 of 40 seeds came up short (14 of 16 at worst).
With two tries (Systems/Ice tries a slot again the next second, `IceSpawnLogic.TRIES`), all 40 seeds filled.
The grove has no effect on this: it stays inside the disc. AC4 now models the second try.

**Budget** (`Heartwood.BUDGET.parts` 1,600 → 1,800, GAME_SPEC §13 updated; reason: the grove, shrine, lanterns and
shelves add about 300; a plain zone has about 2,400): 1,645 parts (tree 182 of 450; decor 967 of 1,000), 4 of 5
lights, 4 of 6 emitters, 40 of 60 Neon parts, 7 of 8 materials. The largest part in the Heartwood is 1,640 studs
(`Outer`, a boundary part), under the 2,048 cap. `tests/HeartwoodWorld.spec` checks the tree's parts against
that cap. Placement, connect and coplanar lints: 0.

**Decor cameras** (`Heartwood.decorCameras(world)`, from the built grove; every eye is 1.5 studs off every part,
and a blocked eye turns round its subject). Offline:
- `grove_eye_willowhallowed` (−104.2, 7, −4178.3), `grove_eye_rowanhallowed` (74.3, 7, −4176.5),
  `grove_eye_firhallowed` (136.1, 7, −4032.2): eye level, each sapling with the trunk behind it.
- `shrine_close` (33.6, 6, −3983.1), `pad_close` (−130.9, 9, −4080.5), `shelf_close` (−50.6, 11.7, −4080.2).

In Studio, call `Heartwood.decorCameras(workspace.World)`: the grove lands elsewhere there.

**Studio checks pending:**
- V38: the beam at x −31 and `LandmarkSide` −1.
- The six cameras and the six decor cameras.
- The crown in the haze from Polar.
- The crown's shade over the court.
- Joints and close-ups of the shelves, the shrine and the pads.

## Crater butterfly ejecta (2026-12-09, branch `feat/crater-butterfly`, offline; Studio checks pending)

Owner 2026-12-09: the crater itself stays ("I like it"); asteroids have no tail; an impact at a very sharp
angle makes an elongated crater with butterfly-wing ejecta; near the crater the ground turns the zone's
yellow, "the start of the infection"; rays are broad, never thin worms; the Hidden Shrine by the crater is
removed. `World.BUILD_VERSION` 45. Decision record: `design/DECISIONS.md` (same date and title).

1. **Bowl.** `Hallow.CRATER.HALF` 38 × 33; `Landmarks.SANCTUM_BOWL` rows reach 6 studs further downrange;
   the low uprange lip, berm crest, bank, pool, star-core and beam unchanged. The furrow is gone;
   `Hallow.CRATER.UPRANGE` (70) is where its head was: Lantern 4 stands there, in the forbidden zone.
2. **Ejecta** (`world/Ejecta.luau`; `Biome.build` calls it for `Ejecta.ZONES`). Crater frame u (downrange,
   `Travel`) and v (`Across`); a 3-stud grid. Layout (`Ejecta.layout`, pure): blanket from the rim to 0.8 of
   the lobe reach, ragged to 1.12; lobes `{ phi 97, sigma 29, reach 46 }`, `{ -86, 32, 41 }`, `{ -7, 14, 19 }`,
   4 studs of collar elsewhere, nothing in |phi| > 162 (fading from 148); 13 rays (`RAYS`), 4 secondary
   craters (`CRATERS`), tones 1-5 (deep amber at the rim to cream) and 6 (scorched). `Ejecta.open` keeps only
   cells in a full 2 × 2 square; `Ejecta.merge` makes rectangles. Build (`Ejecta.build`): clip by walls, path,
   gates, pockets, cuts and flat decor; take the zone patches it covers; thrown blocks
   (`Landmark/Crater/Thrown`, `THROWN` spots nudged clear of every part). Folder attributes `Centre`,
   `Travel`, `Across`, `Cell`, `Cells`, `Thrown`; zone attributes `EjectaCells`, `EjectaParts`,
   `EjectaThrown`, `EjectaPatchesTaken`.
3. **Berm and cracks.** Outer slopes in tones 1-2 (Snow + TP_Snow) but those facing uprange; 3 glowing
   cracks (`Pit/Glow{c}_{k}`, Neon, non-colliding) on the bank by the pool.
4. **Secrets.** The crater-side shrine (`Landmarks.SANCTUM.SHRINE`, its `put`) is removed;
   `sec.shrineBell` stays in the catalogue and is listed in `Secrets.UNHOSTED` (moves to the Heartwood's
   keeper shrine, `feat/heartwood-look-2`).
5. **Offline numbers** (`lune run tools/sim/crater_probe.luau`): landmark 289 parts (cap 313: Rim 26, Berm
   56, Pit 24, Pool 17, StarCore 9, Thrown 8); ejecta 785 cells, 323 parts (cap 360), tones 61/105/85/45/23/4;
   cell area 7,065 studs²: wings 74 % (+v 2,727, -v 2,502), downrange 11 %, forbidden 0 %; reach +v 83,
   -v 80 (wings), 82 downrange (one ray); 6 thrown blocks (8 parts); 24 zone patches taken; nearest cell 14.1
   studs off the path's edge; nearest part 137 studs from the Heartwood gate; lights 4, emitters 8, Neon 59;
   placement, connect, logic and round lints 0, no coplanar finding on crater or ejecta parts.
6. **Cameras.** `Ejecta.views(world)` / `Ejecta.cameras(world)` from the built crater: `crater_top` (high
   over the centre, a little uprange, the wings across the screen), `entry_eye` (eye height on the zone path
   70-140 studs out with the clearest sight line), `wing_low` (12 studs up, uprange of the longer wing,
   looking over it at the crater). Offline: crater_top (-3.7, 134.9, -3650.4), entry_eye (76.0, 6.0,
   -3632.5), wing_low (52.0, 12.0, -3686.1). Studio: `tools/studio/crater-views.luau` (ClearEye).
   Offline renders: `C:/Noctivane/Sandbox/thaw-a-pet/crater-butterfly/r3/`.
7. **Studio checks pending.** The three views; the gold reads as the zone's yellow (not orange) under the
   Scar's grade; nothing flickers between cells and patches; Lantern 4 reachable; runners and ice spawns
   on the cells; the cell cap holds with Studio's decor (the clip can split rectangles).

## Crater ejecta round 2 (2026-12-09, branch `feat/crater-polish`, offline; Studio checks pending)

Input: Studio check of build 48 (`docs/qa/STUDIO-CRATER-LAVA-PONDS-2026-12-09.md`, all four crater views
MINOR) and the owner's intent (the area by the crater yellow like the zone, the crater itself kept, no tail,
butterfly-wing ejecta of an oblique impact as in reference 21, no thin worm-like streaks, flush toned
patches, no sheet-metal stickers). `World.BUILD_VERSION` 50. Decision record: `design/DECISIONS.md` (same
date, "crater ejecta round 2").

| Studio defect (build 48) | Fix (`world/Ejecta.luau`) |
|---|---|
| High 3/4 view: the ejecta wraps the near and far sides, a square apron | `WINGS`: two fans, +v phi 48-123 (reach 56), -v -51 to -125 (reach 51); the reach peaks at 0.76 / 0.8 across the fan (swept back: the tips lean uprange) and falls to 0.46 / 0.4 at the downrange edge and 0.8 / 0.76 at the uprange edge; edges wobble ±3.5° in long waves. Bare snow between: the V uprange (`FORBID` 118-128, nothing past 128), a notch each side of one narrow tongue downrange (`TONGUE` phi -12 to 7, reach 14, one ray on along it). No collar round the rest of the rim: the berm's gold outer slopes are the only rim band there. Zone patches in the bare sectors within 50 studs of the rim are removed. |
| 64 darker cells read as brown dirt | `TONES`: 1 `#F2AD2B` (deep saturated gold, about as light as the zone's dark gold), 2-4 the zone's hallowed golds `#F2B64A` / `#FFD36C` / `#FFE6A2`, 5 `#FFF0C8`. The scorched tone is gone; secondary craters have a deep gold centre. Every cell: hue 39-44°, HSV value ≥ 0.95. |
| Up close a dull five-tone checker | Tone bands by distance from the rim moved by a long-wave noise (17 studs), then `Ejecta.clump` (each cell takes its 3 × 3 majority, twice); the rays are brighter streaks (+2 tones) inside the wings, clear of the rim's deep band; long-wave edges on the blanket and the rays. Parts merge by tone and level. |
| At eye level only a thin yellow band | `Ejecta.relief`: the wings' inner blanket rises in 0.2-stud steps to 0.6 (`STEP`, `LEVELS` 3) by the rim, highest in each fan's middle; step lines moved by noise; step rule: two neighbouring cells at most one level apart, a cell beside bare snow at most one level up (beside the berm it may be higher). A cell stays flush where decor stands on it and outside the ice field's clear ring round the landmark (`fieldClear`, landmark radius + `LANDMARK_CLEAR`), so no block or prop sinks into a step. Thrown blocks: 15 spots in uneven clumps in the wings (s 1.4-4.0, the largest by the rim), each on the cell under it; a wider nudge search (up to 12 studs, same wing) and turned footprints (the long berm slopes' world boxes covered the inner wings). |

**Offline numbers** (`lune run tools/sim/crater_probe.luau`): ejecta 780 cells in 225 parts (was 785 in 323;
cap 360 unchanged, a trim of the smallest outer fragments now holds it if Studio's clip splits more);
tones (parts) 28/31/40/83/43; levels (parts) 0:148, 1:41, 2:31, 3:5; 208 raised cells; cell area 7,020
studs²: wing +v 3,249, wing -v 3,330 (94 %), tongue 441, downrange notches 0, uprange V 0; reach +v 86,
-v 95, downrange 77; lone-tone cells 1; neighbour steps over one level 0; thrown 15 blocks (24 parts, was
6 / 8); landmark 305 parts (cap 313; `MAX_THROWN_PARTS` 32 = 313 − 281); zone patches taken 28; nothing
standing sunk in a step; nearest cell 11.6 studs off the path's edge; nearest part 129 studs from the
Heartwood gate; lights 4, emitters 8, Neon 59; placement, connect, logic and round lints 0; coplanar 0 on
the crater, the ejecta and the zone's patches (the zone's 78 are pre-existing decor findings).

**Cameras** (`Ejecta.views`, 5): `crater_top`, `crater_34` (new: the Studio check's high three-quarter angle
from uprange, centre − travel × 62 + 62 up), `entry_eye`, `path_wing` (new: eye height on the path beside the
wing on the path's side, looking over its steps), `wing_low`. Offline renders
`C:/Noctivane/Sandbox/thaw-a-pet/crater-polish/final/` (plus `plan.png`: straight down, the beam and the
floating rocks left out). Against reference 21 (uprange at its top, at the plan's bottom): two wings across
the travel swept towards uprange, a bare V uprange, one narrow tongue between bare notches downrange. Still
unlike it: the wings are about one crater length across, not three (the zone's wall on the -v side and the
path on the +v side bound them), and their outer edges are blocky rather than feathered.

**Studio checks pending.** The five views; the deep gold not brown under the Scar's grade; the clumps read as
patches, not a checker; the steps visible from `path_wing` and walkable (runners, players); thrown blocks
seated on the steps; no flicker between cells, patches and the berm; the cell parts under the cap with
Studio's decor (attribute `Trimmed` on `Ground/Ejecta`).
## Infection spread, round 3 (2026-12-09, branch `feat/crater-polish`, offline; Studio checks pending)

Owner on the round-2 build from high over the zone (`C:/Noctivane/Sandbox/thaw-a-pet/coord/owner-crater/
27-scar-yellow.png`): "Good, but more yellow in this zone — like a cluster that stretches toward the centre,
into the crater." Decision record: `design/DECISIONS.md` (same date, "infection spread, round 3").

| Ask | Built |
|---|---|
| Yellow densest and most saturated at the crater | One field for ground and decor (`Hallow.rawLevel`; the Scar's `reach` 280, `wobble` 0.3, `rays` 0.15). The ejecta's blanket keeps tones 1-3, the spread runs on 2-5 by level, so the deepest golds lie at the rim. Gold cover of the zone's ground (spread + ejecta) by distance from the crater centre: 30-60 studs 37 % (the pit and the bare V take the rest), 60-90 71 %, 90-120 39 %, 120-150 27 %, 150-180 13 %, 180-210 2 %, past 210 0. |
| Continuous gold from the wings and the rim | The spread fills round the ejecta's cells; the V and the downrange notches stay bare only 14 studs past the rim and fill in over 18 more (round 2: bare to the wings' tips). |
| Large connected patches and islands thinning out to the edges and the Polar wall, not a ring | Whole at level 0.85+, blocks kept by a 15-stud noise ever fewer down to 0.4, fingers from `rays`, less within 50 studs of a wall; islands under 4 blocks (16 cells) dropped. Cover within 60 studs of the Polar wall 0 %, of the Heartwood wall 3 %. |
| The zone's patches join it | Every zone patch but the pockets' moss goes (93 parts with the ejecta's); 33 moss parts are left in the three pockets. |
| Decor tinted by the gradient | Stages from the same field, `turnAt` 0.43 / `hallowAt` 0.66 for the Scar. Props by 60-stud band from the crater (0-60 / 60-120 / 120-180 / 180-240 / 240+): transformed 8/61/30/8/0, turning 0/7/25/24/2, frosted 0/2/70/19/2 (the 70 are the pockets' woods). Round 2: transformed 10/59/39/14/0. |
| Path readable | Warm stone tiles `#B4A283` (were pale cream `#E8D9B0`), a 4-stud snow margin each side (nearest spread corner 4.2 studs off the path's edge). |
| Flush, no thin lines, no flicker, lints 0 | Spread parts flush (top 0.03, 0.2 thick, no steps), nothing under 3 studs wide (every cell in a 2 × 2), no shadow; placement, connect, logic and round lints 0; coplanar 0 in the zone after `World.build`'s decor pass (the probe now runs it: the lint pairs faces a fraction of a degree apart whose offsets match at the world origin). |
| Stop at the Heartwood gate | Nearest spread part 54 studs from the gate (gate zone clipped); the Heartwood's field and files untouched. |
| Owner's camera | `zone_polar`: high over the zone from the Polar side (90 % of the way to the path's entry, 120 up) looking down at the crater. |

**Offline numbers** (`lune run tools/sim/crater_probe.luau`): spread 2,326 cells in 217 parts (budget
`Ejecta.SPREAD.MAX_PARTS` 600; tones (parts) 2:48, 3:111, 4:52, 5:6; trimmed 0); ejecta 794 cells in 227
parts (cap 360; tones 31/42/63/58/33; levels 148/41/33/5; wings 94 %, V 0, notches 0; lone tones 1; steep
steps 0); thrown 15 blocks (24 parts); landmark 305 / 313; zone 4,587 parts (round 2: 4,485); lights 4,
emitters 8, Neon 59.

**Renders** (`C:/Noctivane/Sandbox/thaw-a-pet/crater-polish/round3/`): `zone_polar.png` (the owner's view: the
gold runs from the foreground into the crater and breaks into islands towards the Polar side; the pockets'
woods frosted), `zone_plan.png` (straight down over the zone box, the Polar wall on the left), the five crater
views. Against reference 21: the butterfly still reads at the crater (`crater_34`: wings either side, a short
bare V in front), now inside a larger gold field.

**Studio checks pending.** `zone_polar` against the owner's screenshot; the cluster reads as one, thinning;
the stone path readable at eye level; no flicker between the spread, the ejecta and the moss; the spread under
its budget with Studio's decor (`Ground/Spread` attribute `Trimmed`); props transformed by the crater and
frosted at the walls.

## Heartwood look pass (2026-12-09, branch `feat/heartwood-look-2`, offline; Studio QA and owner orders)

Inputs: Studio QA `docs/qa/STUDIO-VISUAL-WORLD-2-2026-12-09.md` (H02/H06b FAIL: the tree reads as a blue-grey
ghost; D07/D08 FAIL: the zone feels empty; MINOR H03, D01, D05, D06b/c; cameras inside geometry) and the owner's
orders of 2026-12-09: a golden aura round the tree, a golden fog over the whole Sanctum, more visible asymmetric
golden veins, asymmetric roots through the whole zone and over its walls (a little into the Scar), passages kept,
the fallen pad as an unmistakable leaf, the Hidden Shrine's secret moved into the keeper's shrine, no small pond.

**Golden air (per area, `LightingData.AREA_AIR` / `AREA_LOOK`, look area `sanctum` = the Scar + the Heartwood).**
Atmosphere docs (Creator Docs, fetched 2026-12-09): Density obscures objects with distance; a low Offset causes
"ghosting" (the sky through far objects), a higher one silhouettes them; Haze is tinted by Color and shows in the
distance and over the horizon; Decay shows only with Haze and Glare above 0.

| | global (unchanged) | sanctum |
|---|---|---|
| Density | 0.46 | 0.30 (×0.65) |
| Offset | 0.10 | 0.60 |
| Haze | 2.4 | 1.6 (×0.67) |
| Glare | 0 | 0.35 |
| Atmosphere Color | cold blend | #F7D27C |
| Decay | cold blend | #E9A443 |
| ColorCorrection TintColor | cold blend | #FFECC6 |

- Cause of the ghost: Offset 0.1 ghosting plus Density 0.46 on a crown 450–640 studs up, which took the sky's blue.
- `ZONE_COLD_BLEND = 0.7` pulls every zone's tint and fog towards the frosty global look. Applied to gold it gave
  a grey-gold, so `LightingData.look` returns `AREA_LOOK[area]` before the blend for `sanctum` only. Every other
  area is unchanged (`tests/Lighting.spec`, `tests/AreaAir.spec`).
- Transition: `LightingData.blendTime` gives 4 s (`AREA_BLEND.sanctum`) entering or leaving the Scar, instead of
  the 2.5 s default. `ZoneLookController` tweens tint, colour, decay, offset and glare; `WeatherController` scales
  the weather's density and haze by `airScale`, so a blizzard still thickens the gold.
- Expected visibility (an estimate; the docs give no formula): with the density at 0.65×, the same obscuring
  is reached about 1.5× farther. The crown from the Scar's entry (about 770 studs) should read gold, not
  grey-blue. From Polar (global air) the tree still relies on its size, Neon and silhouette. Studio check.

**Golden aura (owner: "golden effects and a golden aura around the tree").** All emitters fill invisible boxes
(no round parts), `sparkles_main.dds`, LightEmission 1 (leaves 0.6), tagged `HeartwoodLayout.AURA_TAG` with
`BaseRate` / `LowRate`. `Controllers/TreeAuraController` polls once a second (as `HallowFloatController`): Low
effects (`SettingsController.shown("lowFx")`) or `GuiService.ReducedMotionEnabled` → LowRate.

| emitter | box | rate (low) | lifetime | size | particles alive (low) |
|---|---|---|---|---|---|
| Glints | 0.85 × 0.7 × 0.85 of the crown | 7 (2) | 6–10 s | up to 6 | ≈ 56 (16) |
| FootMotes | 170 × 50 × 170 at the trunk's foot | 10 (3) | 5–8 s | up to 1.5 | ≈ 65 (20) |
| GoldLeaves | under the crown, 0.6 of its span | 3 (1) | 14–17 s | 2.6, squashed, turning | ≈ 47 (16) |

With the crown's two Hallow mote emitters and the Great Ice petals the tree runs about 200 particles at once
(about 60 under Low effects). Four light shafts: camera-facing `Beam`s (no texture) slanting down from under four
low pads, gold, transparency 0.8 → 1, width 26–34 → 48–60. `FootLight` (warm, range 60, on the trunk's far side;
the court side has `TrunkLight`) makes lights 6 of 6.

**Golden veins (owner: "more visible golden veins in the trunk and the crown, asymmetric").** The two seams per
segment are replaced by a network: five vein paths spiral up the trunk's faces (on the box or facet face they
cross), each turning 12–48° per segment unevenly, width 0.55–1.15 (×3 when scaled) and narrowing upwards; the
dense side faces the court and the gate (±15°). Forks: 55 % per segment on the two dense-side paths, 25 % on the
others. They run on along the limbs within 75° of the dense side (and the last limb) and up the leader into the
crown, on each beam's upper face. All Neon, non-colliding. Neon cap 60 → 110 (reason recorded in
`Heartwood.BUDGET`); the build uses 96 (veins, the crown's lantern leaves, the shelf fungi's rims, candle flames).

**Asymmetric roots through the zone (owner: "all three big roots are the same size"; "roots throughout the whole
zone, even on the walls, slightly crossing into the 1st Sanctum zone"; "but still passages").**
- Seven big roots of uneven reach 54–106, top 12–42, width 9–32 and curl (`bend` −0.16 … 0.22): a few huge, several
  medium, some small. The three climbable ones stay within the climb rules (AC3: tops 27/17/12, 8.4+ wide,
  ≤ 23.8°).
- Eight surface runners forking off them at 40–58°, two with a segment that arches out of the ground and dives back
  in, two with a smaller branch of their own; then seven long roots winding across the field to the walls (top at
  most 1.0 stud: a hump stepped over; knots kept under their top).
- Eight wall roots of uneven length (16–28 along the wall foot): a run at the foot, a climb gripping the face, a
  piece over the top, and on the gate wall two of them come down on the Scar's side to its floor with a short tip
  (6–9 studs) — the only parts on the Scar's side. Climb, over and down pieces do not collide (Bounds.REACH_UP:
  nothing collidable within reach of a wall top).
- Two root bows over the walk (tops 21) and the existing path keep the gate walk clear.
- **Walkability proof** (`Heartwood.walkability`, a 2-stud grid, a capsule 1.25 round from 1.0 to 5.5 studs over
  the floor; a collidable part crossing it closes the cell; flood fill from the gate): 19,569 open cells, 19,548
  reached; the court reached; field cells (where blocks can stand) 8,582 of 8,599 reached (99.8 %; the rest are
  corners between roots and walls where no block fits). `tests/HeartwoodWorld.spec` checks the court, ≥ 99 % of the
  field and that each of the 16 AC4 blocks has a reached cell beside its footprint.

**Grove fill (D07/D08).** Eighteen clumps placed by priority: the radiant trees (40–84 tall) first, then the
willow, fir and rowan saplings and the fallen giant leaves (each may take any gap round the ring), then crystal
outcrops and boulder fields; companions and the shrine's thicket fill round them. Offline build: 42 grove props
(8 radiant trees, 3 saplings, 3 outcrops, 1 leaf, 1 boulder field, the shrine and its thicket); a leaf and a
boulder field found no room. Crowns 24+ studs up may reach 18 studs past the field's keep-out (`CROWN_CLEAR`,
`CROWN_OVER`): the blocks (under 20 tall) keep their clearings. Decor keeps off every root line (`offRoots`). The
first walk lantern moved to 12 studs along the walk's second leg (at 6 the root bow over the walk leaned into it).

**Numbers (offline build, `tools/sim/heartwood_probe.luau`).** Parts 2,333 of 2,600; tree 312 of 450 (639 tall,
crown 500 × 446); lights 6 of 6; emitters 7 of 8; Neon 96 of 110; materials 7 of 8 (Cobblestone, Glacier, Grass,
Neon, Sandstone, SmoothPlastic, Snow). Placement, connect and coplanar lints 0; LogicLint 0 in the Scar and the
Heartwood. Field capacity (`heartwood_field_capacity.luau`, 40 seeds): one try 6 short (worst 15), two tries all
16 on every seed. Cameras: the six fixed views settled clear; decor views `shrine_close` (74.4, 7, −3986.3),
`leaf_close` (−101.0, 9, −4157.8), `outcrop_close`, `grove_eye_*` (willow, fir, rowan), `radiant_tree_eye`,
`runner_eye`, `shelf_close`, `wallroot_eye`, `bow_walk`, `grove_high_east/west/far`. In Studio the grove lands
elsewhere (the engine's Random): call `Heartwood.decorCameras(workspace.World)`.

**Tree materials (H02/H03), shelves (D06b/c), shrine (D05).** Bark #E6B567 / #CC9147 / #F2CD86 (lighter and
warmer), seams #FFC93F; bark plates and ridges at the trunk's joints; the crown's undersides amber (#EE951E,
#F4A83C) with glowing lantern leaves under the larger pads and warm lights under the crown. Shelf fungus: 2–3 level
tiers per shelf, each a cap, gold gills (#F2AE2E) under it and a glowing Neon rim, on both sides of the roots'
middle segments (6 shelves). The keeper's shrine: a carved two-tier plinth, standing back posts with bases and
capitals, a lintel with a gold plaque, a broken gabled roof with a gilded ridge and snow, broken front posts and a
fallen roof piece, moss, offerings, candles, the keeper's lantern, and now the bell.

**Fallen leaf (D01; owner: "what is this?").** Four blade plates stepping up to a curled edge, tip, midrib, six
veins and a stem, gold at the stem to amber at the tip (`LEAF[3]` → `LEAF[1]` → `LEAF[2]` → `LEAF_UNDER[2]`), and
two thin uneven drifts of snow against the midrib instead of the white square.

**Hidden Shrine (owner 2026-12-09: `sec.shrineBell` moves from the crater's rim to the keeper's shrine).** A
squared bronze bell (crown, shoulder, waist, lip, clapper) hangs on a rope from a wooden yoke between the shrine's
back posts, over the back of the slab: its centre 2.2 studs over the slab (LogicLint "hidden": a floor within 3
under the spot). The bell has the ProximityPrompt (Ring, no object text, hold 0, 8 studs, line of sight; as
`world/Secrets` puts them) and does not collide. `Heartwood.build` writes the anchor `sec.shrineBell` into the
world root's `SecretAnchors` (At = the bell, Area `sanctum`, Part `inner`, Kind `KeeperShrine`, Prompt), which
`World.install` moves to ServerStorage. `world/LogicLint` checks an anchor with a `Part` in the area root of that
part (the Heartwood). Until the crater branch (`Secrets.UNHOSTED`) lands, an anchor of that name already there
(the crater's) gives way and the crater shrine's prompt is removed with it, so one "Ring" prompt and 19 anchors /
8 prompts hold; after the merge `sec.shrineBell` leaves `Secrets.UNHOSTED`. `tests/World.spec` finds the
anchor's prop in the Heartwood and allows the shrine `Heartwood.SHRINE_PARTS` (48: a finished ruin hosting the
bell; the bell, yoke and rope are 7 of its 43). Catalogue id, trigger and reward are unchanged. A little hidden: the shrine's front turns along the
ring away from the court, a thicket stands between it and the court, the roots wind round its spot
(`SHRINE_KEEP` 14); no marker.

**No pond (owner 2026-12-09: no small decor ponds outside the hub).** The pocket woodland's pond spot takes a
mossy boulder in its place in the order (`world/Hallow` is not changed here; the no-small-ponds branch adds a
`noPonds` option).

**Cameras inside geometry.** Fixed cameras settle through offsets until the eye is clear (`EYE_CLEAR`) and at most
`NEAR_SHARE` (10 %) of the frame is blocked within `NEAR_CLEAR` (24 studs); decor cameras turn round their subject
until the eye, the line to the subject and the frame are clear, else they are left out. `tests/HeartwoodWorld.spec`
checks every camera's eye gap and the fixed views' frames.

## Heartwood look pass 3 (Studio QA R2 and owner feedback, 2026-12-09, build 52)

**Polar visibility (R2 P01/E06 FAIL: a faint blue ghost from about 1,080 studs).** The global air stays cold
(`LightingData.AIR`, density 0.46, offset 0.1, haze 2.4). Sources:

- Atmosphere (https://create.roblox.com/docs/reference/engine/classes/Atmosphere and
  https://create.roblox.com/docs/environment/atmosphere): Density obscures in-game objects with distance; a low
  Offset lets the sky show through distant objects ("ghosting"); Haze and Color tint what remains. Neon and Beams
  get no documented exemption. The P01 render shows the same: the Neon core column survives as a thin bright line
  with its hue washed out, and the column's Beam glow (LightEmission 1) is gone by about 700 studs.
- Highlight (https://create.roblox.com/docs/reference/engine/classes/Highlight and
  https://create.roblox.com/docs/effects/highlighting): at most 255 per client; on mobile the first costs up to
  about 1 ms of GPU, scaling with screen coverage; a disabled or fully transparent one costs nothing and toggling
  Enabled is cheap; DepthMode is Occluded or AlwaysOnTop.
- Sky and BillboardGui: a Sky has no world-anchored image, and a billboard needs an uploaded image whose fog
  behaviour is undocumented. Both were rejected.

The approach is a client-side gold Highlight on the tree (`HeartwoodLayout.TREE_TAG`, adorned by
`Controllers/TreeAuraController`, DepthMode Occluded). Its fill is #FFC23A and its outline #FFE7A0. The strength
is `LightingData.farGlow(air, dist)`:

- the coldness of the air the camera breathes: 1 in the global air, 0 in the sanctum's gold air, which blends
  over 4 s;
- multiplied by a distance ramp that rises from 450 to 650 studs and falls from 1,250 to 1,750 studs.

At the Polar far end (about 1,085 studs, global air) it is 1, so FillTransparency is 0.35 and OutlineTransparency
is 0.1. Inside the Heartwood it is 0.

Costs: no parts, no Neon, no server work, and at most one Highlight that is visible only while the camera is far
and in cold air. The fill is flat, and it may tint the column where the column crosses the crown.

Unverified assumption: the Highlight's fill and outline are drawn over the fog rather than fogged (the docs do
not say). The coordinator checks this in Studio. If it is fogged, the fallback is larger, deeper-amber Neon
lantern leaves and a rim on the crown's underside.

`tests/AreaAir.spec` checks the curve offline. Rejected: Beam glow planes (P01 shows they are lost) and a near 3D
impostor (it sorts wrongly against the column and the walls).

**Massive surface roots (owner: "these aren't roots, they're little sticks").** The thin runners and long roots
are gone.

- `SURFACE_ROOTS`:
  - 7 roots leave their big roots (none from root 2, two from root 1) and wind to the walls.
  - They are 18 to 9 studs wide and 9 to 5 tall where they leave, tapering to 5 wide and 3 tall at the wall.
  - Each is a chain of half-buried humps: a flare at 0.5 of the top and 1.3 of the width, the body at 0.82 of the
    top, and a crown ridge off-centre. The humps step down where they rise out of the snow.
  - Knuckles sit at the bends and gold veins run on the wide humps (Great Ice stage 1).
  - Saddles (top 0.85, under the walk step) never come more than two humps apart. They are the crossings.
  - Three roots fork; each fork dives into the snow.
- Wall roots:
  - a thick run along the wall's foot (flare and body);
  - three tapered segments (6.4, 5.1 and 3.9 wide) winding up the face, sunk 35 % into it and twisted 4 to 9
    degrees;
  - knuckles at the bends, a fork thinning to a tip, and a knot at the run.
  - Four drape walls (west 1, far 4, both gate roots) cross the crest in two bent pieces and come down the far
    face in two tapering segments. On the gate wall they reach the Scar's floor and end in a two-piece tip.
- Two roots keep at least 6 studs between them across the field.
- Probe: GreatRoots 398 parts (was 285).
- Walk check: 17,817 of 17,905 open cells are reached; 7,847 of 7,864 field cells; the court is reached.

**Shrine.**
- It is turned 180 degrees: its front faces along the ring towards the court's side. Its back is against surface
  root 7, which keeps `SHRINE_KEEP` + 1.5 studs off it.
- A thicket stands either side of a clear way up to it (38 to 78 degrees off its front).
- No grove piece's foot comes within `SHRINE_CLEAR` (13.6 studs, 4 clear of the plinth's corners). A radiant
  tree's foot had clipped the plinth.
- Mounds keep off it.
- The fallen roof piece and the broken post top are gone; three worn stones are set flush in front of the kerb.
- The bell anchor and `shrine_close` follow the front.

**Crown.**
- Pads are domed clusters (`PAD_DEPTH` 0.2 of the pad's size, was about 0.16):
  - two thick crossing masses;
  - drooping masses at the outer rim and one flank;
  - a dome and a pearl cap;
  - the amber underside mass.
- Tree parts: 350 of 450.
- Cover of the zone from above (`Heartwood.crownCover`, 4-stud grid over `HL.RECT`): 93.6 %. That is already in the
  owner's 85 to 95 % band, so the limbs keep their reach.

**Infection (owner: "everything yellow").**
- The ground is gold (#F4C766). 26 patches: golds near the tree, amber clumps farther out, and the pockets amber.
- The walk is worn amber stone (#C99A5A).
- The walls are gold-stained (#D2AC62). The land beyond them (#C49C58) and the gate's Heartwood side are tinted.
- The grove's props are tinted towards #F2B94A, cold and pale colours most (`INFECT`).
- 5 walls carry crooked glowing seams (2 Neon strips each).
- The court and the ice blocks keep their colours.

**Others.**
- Bracket fungus: 2 to 4 stepped fans per shelf, largest lowest, with backs sunk 1.2 into the flare. Each fan has
  an ochre-dark base, an ochre cap and a cream lip, with glowing gold gills inset under the cap.
- Fallen leaf:
  - a core plate with a back lobe, shoulder and fore plate per side, tilted up so the blade cups;
  - two curled rims, a lifted tip and point, and a thin midrib;
  - veins as flat tone bands, and a two-piece stem bent up.
- Aura:
  - glints in the crown's lower half, rate 12 (Low 3);
  - foot motes in a band round the trunk, 20 (Low 5);
  - the glow pool's haze emitter, 2.5 (Low 1);
  - shafts at 0.62 transparency with LightEmission 1;
  - a warm pool light at the trunk's foot;
  - 7 flush Neon cells in uneven clumps.
- Cameras: the trunk joins the clearance lists. `root_top` tries spots out along the root until the ground under
  the eye fills at most `GROUND_SHARE` (25 %) of the frame within 24 studs.

**Budgets** (caps raised with reasons in `world/Heartwood` BUDGET):

| Item | Used | Cap |
|---|---|---|
| Parts | 2,396 | 2,800 |
| Tree parts | 350 | 450 |
| Lights | 7 | 7 |
| Emitters | 8 | 8 |
| Neon | 110 | 125 |
| Materials | 7 | 8 |

Placement, connect and coplanar lints are at 0.

**Shade under a near-total canopy.** The pads' undersides are 230 to 320 studs up, so the sun's shadow covers most
of the floor. It is countered by the gold ground (its value stays high in shade), the area's warm tint (#FFECC6),
the glow pool and pool light, and the aura motes. The coordinator checks the shade in Studio.

## Heartwood buttress roots (2026-12-09, branch `feat/heartwood-buttress`, build 56, offline; Studio checks pending)

Owner on build 54: "the roots are cringe … this is not serious" (Studio check A5, A14, A15: flat brown plank
strips with pale slabs stacked on them, zig-zag plank posts on the walls, fungus like stacked trays). Correction
the same day: keep the coverage (roots across the whole zone to the walls, up and over them, a few tips into the
Scar, passages kept); change only how they look. Then the owner rule "if you make secrets, hide them properly"
for the keeper's shrine.

**Buttresses** (`Heartwood.BUTTRESSES`, `buttressProfile`, `forkProfile`; kapok / Moreton Bay fig as the model).
Each fin runs from inside the trunk (hidden) to its foot. Per segment: an upright bark body and a wedge on it
whose sloped face is the top edge. The joints are vertical, the profile is concave (height `top * (1 - u)^1.6`),
and each segment reaches back under the steeper one before it, so the edge is one slope with no stair-steps and
nothing lies on top. Darker flared feet (wedges) run along both flanks. Gold veins wander 2-4.5 studs under the
edge on the court-facing flank (both flanks on fins 50+ high); the first is Neon and goes on from the trunk's
seams (Great Ice stage 1). Plan curve: `bend` plus a `wave`.

| Fin | Bearing (deg from the court) | Top at the trunk | Foot out from the face | Thick | Fork | Shelves |
|---|---|---|---|---|---|---|
| 1 | -30 | 36 | 58 | 5.5 | | 2 |
| 2 | 50 | 50 | 75 | 7 | | 2 |
| 3 | 104 | 64 | 77 | 8 | yes | 2 |
| 4 | 158 | 28 | 60 | 4.5 | | 1 |
| 5 | 206 | 58 | 78 | 7.5 | yes | 0 |
| 6 | 255 | 44 | 77 | 6 | | 0 |
| 7 | 290 | 25 | 39 | 4.1 | | 0 |

The court and the walk lie in the bay between fins 1 and 2. Bracket fungus: 7 shelves on the fins' flanks, each
fan a wide back and a narrower front under two caps (a blocky half-round), the largest with a lip and glowing
gills, a flesh pad on the bark; nothing hovers.

**Field roots** (`SURFACE_ROOTS`, `buildRunners`). One per fin, from under its foot to the nearest wall root.
Each is a chain of half-buried logs (`rootLog`): a core 0.44 of the width, a bevel wedge on each top edge falling
0.66-0.72 of the height (a ridge, not a plank) and a darker shoulder. Widths run 16-10 tapering to 6; tops run
5-9 (raised 3-10 by the knuckles and the fins' feet) tapering to 3. Every root dives under the snow (top -1.2) one
step past its fin's foot, then again every two or three logs, never in its last two: those are the crossings.
Knuckles swell at bends over 16 degrees and veins lie in the bevels. The roots of fins 5 and 6 fork; a fork
winds about 27 studs and dives in the open. Roots keep 4 studs plus their half width off the walls except in
their last 26 studs, and forks keep 16 off, so no pocket closes against a wall. Wall root 5 (the gate wall, west)
has no field root. The diagonal that fed it crossed a third of the NW field and cost the field's capacity.

**Wall roots.** The run is a log 9.5-11 wide hugging the wall's foot (sunk 1.4 into it, collidable). The climb is
three logs (10.5, 8, 5.8 wide) in one smooth lean of 10-16 studs across, sunk 0.35 of their thickness into the
face, with a two-log branch. Four drape over the crest (a 7-wide log over the top, two logs down the far face);
the gate pair comes down on the Scar's floor and ends in two tips diving into its snow. Above the run nothing
collides.

**Passages and the field.** Walk check (capsule 1.25 / step 1 / height 5.5, from the gate): court reached; field
cells 7,725 of 7,735 reached (99.9 %; build 54: 7,847 / 7,864). Field capacity
(`tools/sim/heartwood_field_capacity.luau`, 40 seeds), seeds short of 16 blocks:

| Tries per slot | Build 54 | Build 56 |
|---|---|---|
| 1 | 4 (worst 14) | 16 (worst 13) |
| 2 | 0 | 2 (worst 15) |
| 3 | 0 | 0 |

`Systems/Ice` retries a slot every second, so a slot fills within 2 s. The AC4 spec models three tries. Fins 3 and
5 were shortened (reach 132 -> 126 and 142 -> 132) to give part of the field back.

**Keeper's shrine (sec.shrineBell).** The secrets audit of build 54 found it exposed: seen from 90 % of the walk
eyes, nearest 40; its 3-stud thicket hid nothing. It now stands deep in the bay between fins 5 and 6 on the far
side of the tree, 64 studs from the trunk's centre with its back to the trunk. Its front is reached from the
gate (walk check, every 2 studs out to 26 in front of it).
- Its front is turned 36 degrees towards the way in.
- A carved stone screen stands between its back posts, so the bell shows only from the front.
- A curtain crosses the bay 17 studs in front, packed from fin to fin: a crystal outcrop (top 23), a hallowed fir
  (top 22) and a crystal bloom sized to the last gap (top 11, at least 8.5 over the bay floor). Nothing an avatar
  can pass is left at the far fin.
- The way in is 5 studs wide, beside fin 5.
- A thicket (crystal bloom, boulder, sprout) stands on the other side inside the bay.

Measured with a measuring copy of LogicLint (walk eyes as the lint defines them, rays to the bell spot +1.5 and
+3.5):

| Measure | Build 54 | Build 56 | Target |
|---|---|---|---|
| Walk eyes within 60 that see it | 43 of 48 within 90 (90 %), nearest 40 | 0 of 0 (nearest walk eye 115 studs away) | ≤ 10 % |
| Roam: ground points on rings 8/16/24 that see it | 79 % (r10/r20) | 10 of 35 (29 %): r8 0/4, r16 4/19, r24 6/12 | ≤ 55 % |

**Cameras.**
- `root_top` is replaced by `buttress_side`: from the clear middle of a bay beside the tallest fin (not the
  shrine's), looking across at its flank.
- New decor views: `buttress_eye` (eye level along the tallest fin's flank from past its foot) and `bay_view`
  (from the mouth of the tallest bay, not the shrine's, deep into it).
- `shrine_close` stands inside the curtain.
- `bay_view` is only taken from the bay's own mouth (no turned fallbacks that end on a fin's flank).
- `Heartwood.bayPoint` and `Heartwood.shrineBay` pick the clear points.

**Budgets.**

| Item | Used | Cap |
|---|---|---|
| Parts | 2,666 | 3,000 (was 2,800) |
| Tree parts | 350 | 450 |
| Lights | 7 | 7 |
| Emitters | 8 | 8 |
| Neon | 118 | 125 |
| Materials | 7 | 8 |

The cap was raised by the coordinator for this round: a log is a core, two bevels and a shoulder where a plank
was one or two parts, and a fin segment is a body, a slope and two feet. Placement, connect and coplanar lints
are at 0, and nothing is round.

**Offline renders** (Blender, `tools/sim/heartwood_render.py`; boxes, not Roblox's renderer):
`C:/Noctivane/Sandbox/thaw-a-pet/heartwood-buttress/render/`. `buttress_eye.png` is the eye-level view along a
fin; `sheet6.png` (shrine close-up, grove from above, buttress side, old bay view) and `sheet7.png` (bay view,
buttress eye, buttress side, shrine close-up) tile the final views.

**Also fixed.** A radiant tree's top pad (`Pad{k}C`) could be lifted off its plate by `upright`'s coplanar
step (connect lint: Grove12 Pad3C after the grove's random stream moved). It now reaches up to 1.5 down into the
plate, so it stays on it after the largest lift (1.4).

**Open.** Studio checks:
- The fins' look and the veins.
- Whether a player can walk up a fin's top edge (Roblox's slope limit decides it; the edge meets the trunk
  64 studs up at most, inside R13).
- The wall roots against the walls' ledges.
- The curtain's look.
- The shrine's bay at player pace.

## Heartwood flare (2026-12-10, branch `feat/heartwood-flare`, build 63, offline; Studio checks pending)

Owner on build 60: "Better, but where is the thickening of the roots near the trunk?" Studio QA of build 60
(`docs/qa/STUDIO-BUILD60-2026-12-10.md`): A5 FAIL (a player walks up Buttress3's top edge from the snow to 58
with no jump), B1 trunk foot near-white, B2 court a plain dark slab from above, A4 wall roots straight beams,
fin faces flat panels, fungus like trays, the fallen leaf like gold planks, a crate under a grove tree. And the
real LogicLint hidden rule of integration 10 saw the shrine bell from 28 of 30 roam points (waived until this
branch).

**Flare** (`Heartwood.FLARE`, `buttressProfile`). A fin is `w0 + (w1 - w0) * k` wide at the trunk (k: its top
between `top0` and `top1`), 14-26 studs, and narrows to its blade (outer thickness) over the inner `reach` half
of its run on a `(1 - u / reach)^pow` curve: no stair look, each joint bisected. Its cross-section near the
trunk is a broad blocky mass: per side a shoulder (an upright body and a sloped top), a pitched bevel and a
rolled crest block meeting the other side's along the ridge (the left half 0.12 lower: no shared top). Past
the flare the blade is the old body and slope. The trunk's face meets each fin through a sheer fillet in both
corners (`BAY_FLARE`: a triangle in plan, corner - 16 studs out along the flank - 12 studs round the trunk,
half the fin's height, at most 26, at least 10.5): the bays between the fins are concave, no seam. Bark relief
on the flanks (`barkRelief`: offset vertical ridges and plates in two tones, not collidable, over the joints);
no dark strip at the foot. A second, lower fillet step was dropped: its flat tops made a stair (the shrine's
roof, 12.9, to a fillet at 16.6, to one at 22, to the fin).

| Fin | Top at the trunk | Outer thickness | Flare at the trunk | Flare / thickness | Parts |
|---|---|---|---|---|---|
| 1 | 36 | 6 | 17.4 | 2.9 | 67 |
| 2 | 50 | 7.5 | 21.7 | 2.9 | 71 |
| 3 | 64 | 8.5 | 26.0 | 3.1 | 81 |
| 4 | 28 | 5 | 14.9 | 3.0 | 61 |
| 5 | 58 | 8 | 24.2 | 3.0 | 57 |
| 6 | 44 | 6.5 | 19.8 | 3.0 | 49 |
| 7 | 25 | 4.5 | 14.0 | 3.1 | 49 |

**Field roots** leave each fin's foot as a low toe (`FIELD_TOE`: 8 studs under the fin, 13 out, tops 1.3-1.7)
and thicken from there. Trade-off: the owner asked the field root to start where the flare is thick, but a root
log 8.4 high beside the fin's 10-high foot was a step onto every fin (climb check, first run); the climb fix
wins, so the root meets the fin as a toe, not at full height.

**Climb (A5).** `Humanoid.MaxSlopeAngle` is set nowhere in `src/` (the engine default, 89 degrees), so no slope
stops a player: the fins are unclimbable only where every way up from what a player can reach has a vertical
rise above a jump. The fin's foot is sheer and 10 high (`BUTTRESS_END`), more than the snow plus a jump
(1.6 + 7.5 = 9.1; `Bounds.REACH_UP`, JumpHeight 7.2). Method (`Heartwood.climb`, `tools/sim/heartwood_climb.luau`,
gated by `tests/HeartwoodWorld.spec`):
1. A 1-stud grid over the Heartwood's floor. In each cell, the exact vertical spans of every collidable block
   and wedge (a wedge's sloped face per its local plane) along the cell's centre line, merged.
2. A standing spot is the top of a span with `CLIMB.headroom` (4.5) clear above it; its group is the buttress
   it lies on (`Buttress<i>`, under GreatRoots only), else the Heartwood child it is in (Dressing, GreatTree ...).
3. Walk: from every spot on the snow (top up to 1.6), flood to the 8 neighbours where the rise is at most
   `CLIMB.step` (2.25) or the two spots are on the same part (a slope of any angle: MaxSlopeAngle 89).
4. Jumps: repeat until nothing new: each reached spot over the snow stamps its height on every cell within
   `hop` cells (a disc); a spot is reached when it is at most `CLIMB.jump` (7.5) over the highest stamp on its
   cell (or over the snow), then walked on. Generous: a jump gets its full rise and its full reach across at
   once. Each jump records the spot it is from, so the way up prints back down to the snow.
5. Verdict per buttress: spots reached, the highest, and its entry (the lowest reached spot whose way in comes
   from outside the fin, with where it came from).

Results (build 63, offline): walking, 0 spots reached on all 7 fins; base-speed jumps (hop 9, 16 studs/s x 0.54
s in the air), 0; hop 13 (Speed level 8, 24 studs/s), 0; hop 17 (level 15) and more, every fin, by a running
jump from a low crystal shard or tree near a fin's 10-high foot. Fixed on the way: the grove keeps every piece
whose top is within a jump of a fin's top (or of a fillet's) `CLIMB.hop + 1` studs off it (`offFins` in
`buildGrove`; `rootLines` now carry the fin's top at both ends), and a crystal sprout, a tree trunk and the
shrine's roof are no longer stepping stones. Open: with Boots above level 8 a player can leap onto a fin's foot
and walk up it; closing that needs taller feet (they would stop reading as roots meeting the snow) or a bare
ring round every fin. Studio check: try a running jump onto each fin's foot at Speed 0, 8 and 48.

**Shrine bay (the real hidden rule).** A root knee (`SHRINE_KNEE`, `ShrineKnee`, `PropKind` RootKnee) arches out
of the far fin's flank, along the plinth's side and before its corner, and dives into the snow short of the
steps: three bark blocks 6.8-7.4 high with a narrower cap, the last a wedge. The way in stays beside the near
fin. Offline: walk test 0 eyes within 60; roam 4 of 9 samples (44 %, under ROAM_MIN 12 samples: no verdict;
the walls of the bay, the fins and the fillets leave few ground points at the shrine's level). `LogicLint.SECRET_OK`
is empty (the shrine bell's waiver and its comments removed); the real lint: 0 hidden errors, 1 warning (the
Polar star stone, as before).

**Look fixes.** Trunk foot: PoolLight 0.9 (was 1.4) and FootLight 1.1 (was 1.6) in a deeper amber (`FOOT_GLOW`
#FFA24A), the glow cells darker (#E08A2C, #EE9A38, #D27A24). Court: flagstones in courses of uneven depth with
staggered joints in four sandstone tones, the cobble showing in 0.35 gaps, the middle 12-stud square left plain
(`COURT_FLAGS`; the cracks now stand on from the stones' tops). Wall roots: the climb snakes up the face (each
log 22-30, -6-0 and 18-26 degrees off the vertical: `CLIMB_LEAN`; turns under 40) with its branch, gripping
and draping on the drape walls as before. Fallen leaf: the blade cups more (18-25 degrees), the rims curl up
higher (56 and 42 degrees) and the midrib is a raised ridge (2.2 x the blade's thickness). Radiant trees: the
square foot block (the crate) is four root flares at uneven bearings and sizes. Neon: the veins on a tall
fin's second flank no longer glow (Neon budget).

Budgets (offline probe, build 63): Heartwood 2,946 / 3,000 parts (GreatRoots 844, Dressing 1,201, Court 76
with 60 flagstones), Neon 123 / 125, lights 7 / 7, emitters 8 / 8, materials 7 / 8; placement, connect and
coplanar lints 0. Offline renders (crown removed, sun over the camera's shoulder): `Sandbox/thaw-a-pet/heartwood-
flare/r6/` (`flare_court`, `flare_bay34`, `flare_bay56`, `flare_bay67`, `flare_side3`, `flare_above`, ...).
The offline Random is not Roblox's: grove pieces land elsewhere in Studio, so re-run `Heartwood.climb` and the
secrets sights there.

Checks (offline): `node tools/rbx-check.mjs` PASS; `lune run tools/sim/run_specs.luau --dom HeartwoodWorld.spec
Heartwood.spec World.spec PlacementLint.spec LogicLint.spec WorldLimits.spec RoundShapes.spec GreatIce.spec
Secrets.spec`: 167 passed, 0 failed, 3 skipped (need Play with a player). `tools/sim/secrets_probe.luau`: 0 hidden
errors, 1 warning (Polar star stone, unchanged).

Open (for the Studio batch): running jumps above Speed level 8 onto a fin's foot (see Climb); small undersides
showing at a few bends of the flare (16 crest or bevel faces with a sliver over the next segment's slope,
offline sampling); the fillets' flat tops seen from high up; the fungus fans and the knee checked only in the
wide offline renders, not up close.

## Heartwood beauty (2026-12-10, branch `feat/heartwood-beauty`, build 69, offline; Studio checks pending)

Owner on build 66 (image 43, a root from past its foot): "better than before but still not organic; it should
be wide at the trunk but isn't" (a square section, the same width all along, straight kinked segments, a
plinth under it); image 45 (up the trunk): "now it has some majesty" (the keeper: silhouette, warm foot
against the cool crown, overhanging crown); a third screenshot: every light shaft slanting one way from one
side of the crown. Order: "bark with tonal contrast, moss and rootlets, gold veins as continuous lines along
the roots: do it". Studio B66 A-1: at Boots level 8 (hop 13) a shard of the shrine's curtain led onto
Buttress6 and from there every fin; hop 12 reached Buttress4 from a grove shard.

**Taper** (`FLARE`, `buttressProfile`). A fin is `w0`-`w1` (18-30) studs across at the trunk by its height and
narrows all the way out: `width(u) = tip + (W0 - tip) * (lin * v + (1 - lin) * v^pow)` (v = 1 - u, lin 0.5,
pow 2.4, tip 0.45 x its blade), no constant-width blade. Every segment is faceted (shoulder, bevel, crest per
half); the bevel is 0.22 of the width (0.6-5.5), never deeper than leaves FLARE.sheer (10.4) of sheer shoulder
under it; a per-fin `skew` (+-0.3) makes the two bevels differ and the left crest drops 0.12-0.8 (`crestDrop`):
an irregular section. Segments 11 studs (was 16: image 43's kinks), joints spaced `(k/n)^1.12` (shorter near
the trunk). The foot is sheer, BUTTRESS_END 12 high, the last bevel and crest flush with it, and plunges into
the snow; the field root no longer leaves it as a toe (the plinth): it rises out of the snow FIELD_GAP 9
studs past the foot, its first dive at its third point (a crossing near the tree).

| Fin | Top at the trunk | Width at the trunk | At the foot | Skew | Parts |
|---|---|---|---|---|---|
| 1 | 36 | 21.4 | 2.7 | +0.15 | 74 |
| 2 | 50 | 25.7 | 3.4 | -0.30 | 89 |
| 3 | 64 | 30.0 | 3.8 | 0.00 | 104 |
| 4 | 28 | 18.9 | 2.2 | -0.19 | 65 |
| 5 | 58 | 28.2 | 3.6 | +0.08 | 80 |
| 6 | 44 | 23.8 | 2.9 | -0.06 | 73 |
| 7 | 25 | 18.0 | 2.0 | +0.24 | 45 |

**Material palette and roles** (all SmoothPlastic but the Neon seams; no new material, 7 / 8):

| Role | Colour | Where |
|---|---|---|
| Bark body | BARK #E6B567 | fin flanks (one tone along a fin: alternating tones per segment read as a plank fence in the renders), trunk segments with BARK_LIGHT |
| Light faces | BARK_LIGHT #F2CD86 | fin bevels, every other trunk segment, plates |
| Crest | BARK_CREST #F7D99C | fin crests, the palest trunk plates |
| Dark plates | BARK_PLATE #C98C45 | trunk plates, rootlets |
| Furrows | BARK_FURROW #A8733A | the trunk's 45-degree facets (was BARK_DARK #CC9147) |
| Moss | MOSS #A3AE45 / #B5B552 / #8FA03F | low mats on the shaded side |
| Gold vein | VEIN #F7BE2E (SmoothPlastic, Great Ice stage 1) | along the roots |
| Glow | SEAM #FFC93F Neon | the trunk's seams, the first piece of each fin's vein |

**Bark.** The 56 trunk plates cycle four tones (crest, light, body, dark) by corner + joint, so light and dark
bands spiral up the trunk; the facets are the deep furrow tone. The fins' bark relief (ridges and plates) is
gone (parts for the moss, rootlets and veins).

**Moss and rootlets.** Moss: a mat 2.5-4.5 high with two smaller steps over it (3 parts, not solid) low on the
shaded flank of up to two of each fin's first four segments, clear of the fungus shelves, and 3-4 wider mats on
the trunk's foot facing away from the sun between the fins (the hollows). Taller strips read as cactus in the
renders (iteration 2). Rootlets: two narrowing blocks off a big root's flank under its bevels, down to the
snow and on under it, turned a little at the bend (not solid): one off each fin's foot, one or two off each
field root's surfaced logs.

**Veins.** One unbroken line down each fin's bevel on the court's side from the trunk to the foot (`crestVein`:
a piece per segment, 0.3 past each joint, wandering 0.28-0.58 down the bevel, 0.55-1.3 wide; the first piece
Neon where the trunk's seams come down, the rest gold, Great Ice stage 1), and down each field root's bevel on
one side over every full log that shows (it dives with the root). Replaces the scattered flank slivers and the
every-other-log slivers. Neon 122 / 125.

**Crown.** Pads of 26+ studs carry two more leaf masses (`Pad<k>G` on the other flank, `Pad<k>H` in towards the
trunk, hanging lower); the hanging crystals are opaque (transparency 0.12 -> 0, reflectance 0.12 -> 0.04).
Crown cover from above 95.1 % (was 93.6 %). Tree 374 / 450 parts.

**Light shafts.** `Heartwood.sunDirection()`: `Lighting:GetSunDirection()` with the Lighting set to
LightingData's ClockTime 14.5 and latitude 35 for the call (then put back); offline the equinox sun, east +X and
south -Z: (-0.61, 0.65, -0.46). The shafts run parallel along the light (no flatter than 25 degrees), up to 420
studs (they fade out first), from under the pad over the court and the lowest pad of each sixth of the crown
round the trunk (its lower half) that has none: 4 offline, at bearings 11, 119, 176 and -139 degrees.

**Climb.** `CLIMB.fast` 13 (Boots level 8) and `CLIMB.keep` 14: grove pieces keep 14 studs (was hop + 1 = 10)
off any fin a jump could reach, counting only the parts a player could stand on (`offFins`: a part within two
jumps of the snow, or within a jump of such a part of the piece 13 studs across; a sapling's tall bare trunk is
no step). The shrine curtain's parts within a jump of a fin do not collide (`trimNearFins`; its lower pieces
still close the bay). `rootLines` now carry the lowest standing height on a fin (top less the crest drop and
the bevel). A pitched one-box shoulder (tried for parts) made walkable ramps on six fins: the shoulder is again
an upright body with a slope wedge. Results (offline, `Heartwood.climb`): walking 0 spots on all 7 fins,
base-speed jumps (hop 9) 0, hop 13 0; `tests/HeartwoodWorld.spec` now runs hop 13 too.

**Placement.** The shrine moved to `SHRINE_AT` az 231, r 68 (was 232, 64): the wider fins 5 and 6 left 8.7 studs
where the curtain needs 9.8. Field roots: a last step short of its wall root's run now ends there (no hairpin;
SurfaceRoot7 ran a 184-stud log over the east wall), and a log runs on at most 80 degrees' worth past a bend.
Grove order: the willow, the rowan and the fallen leaves first, then the radiant trees, then the fir (past the
wider fins the radiant crowns left no sapling room: 0 saplings): 33 props, 2 radiant trees unplaced.

Budgets (offline probe, build 69): Heartwood 2,896 / 3,000 parts (GreatRoots 862, GreatTree 374, Dressing 1,119),
Neon 122 / 125, lights 7 / 7, emitters 8 / 8, materials 7 / 8; placement, connect and coplanar lints 0.

Renders (Blender, `tools/sim/heartwood_render.py --sun dump`, the crown hidden in the root views):
`Sandbox/thaw-a-pet/heartwood-beauty/` `before/`, `it1/`, `it2/`, `after/`, `after_n/` (fin feet from 9 studs);
sheets `sheet_before_after_o43.png` (image 43's camera, fins 2, 3, 5), `sheet_before_after_45_court.png`
(image 45's camera, the court, the far crown), `sheet_after_near.png`. Three iterations.

Open (for the Studio batch): the offline Random is not Roblox's (grove, curtain and field roots land elsewhere):
re-run `Heartwood.climb` at hop 9 and 13 and the secrets sights there; the shrine is in sight from 9 studs past
Buttress5's foot at 11 high (offline render, before and after alike); the long shaded fin flanks still read as
panels from the side; the shafts' look (parallel, 4) and the moss at player eye; `GetSunDirection` in Studio may
differ from the offline sun (the shafts follow it).
