# Achievements, secrets and style (content list, spec revision 111)

Source of truth for the content of GAME_SPEC R28 (rev 111, owner 2026-12-05,
`design/owner-input/2026-12-05-achievements.md` and its Follow-up). Rules, hiding, data and UI are in
`design/GAME_SPEC.md` (R28, R23, §3 Achievements, secrets and style, §4 Achievements, §5, §8, §12, §13).
Every number here is a playtest value. Names and player text are original, kid-safe, plain ASCII (no
middle dot, no star glyph). Ids are saved in profiles: never rename or reuse one. The 36 Field Notes keep
their ids, rules and Coins (marked **FN**).

Totals: 61 zone achievements (Birch 6, Amber 7, Coral 7, Pine 7, Forge 8, Grotto 8, Polar 9, Radiant Scar 9),
26 active general achievements (55 tiers as of rev 175, including gen.fairy. Previously 25 with 54 tiers, spec rev 168 count: Week of Thaws removed with the daily reward, was 26 and 55; rev 155 26 and 55, was 53 tiers), 14 secrets (12 built: `sec.lavaFall` and `sec.hollowLog` are unhosted and unbuilt since the lava fall and the hollow log were removed, owner 2026-12-09). Rewards: Coins only on the 36 FN ids (the same rule
as today; amounts at the spec rev 122 prices); 16 beam looks (18 until owner 2026-12-09 removed Fern and Smoke Quartz with their secrets); 12 pen decor items; 53 titles (She was a fairy plus the 46 of rev 46, Starstruck (rev 110), Core Warden (rev 147) and 4 for secrets; rev 155 count, was 50);
11 Income Rush boosts (120 min in all; spec rev 168: Week of Thaws removed, was 12 and 135 min): the rev 111 two left (25 min) and, since spec rev 151 (owner 2026-12-08:
the Ember mechanic is removed), the 9 rows that gave an Ember: each zone's found12 row 10 min
(`Achievements.FOUND_RUSH`) and Deep Research 15 min (`Achievements.RESEARCH_RUSH`). No row gives an Ember. Spec rev 169 (owner 2026-12-10: earned items may not be traded): each Income Rush reward is an earned, account-bound item (Income Rush 10 min or 15 min) added to the Items inventory with the done mark and used when the player chooses; it is never traded, given or sold. Coins stay instant; beam looks, decor and titles stay in the Style wardrobe, bound.

Rule kinds (server events or saved counters; "in <zone>" = the block or the catch was in that zone; a
zone achievement counts only once its zone is unlocked, R28):
`catch`, `thaw` (class), `rarity` (tier or rarer), `spark` (grade or better), `variant`, `nightSpecies`,
`twist`, `archetype`, `evolve` (stars), `night`, `shell`, `warm`, `rite`, `slick`, `overdrive` (a crack whose
last layer burst in Overdrive, rev 106), `ray` (FN kinds, unchanged); new in rev 111: `show` (pets on show at
once, checked on every exhibit change), `found` (species of the zone discovered, Bestiary), `foundSet` (every
listed species discovered), `condSpecies` (a catch of a species with that R25 condition), `mode` (a crack
made in that power mode, R43: the mode at the crack), `calm` (a crack in zones 2-8 whose attempt's peak
overheat stayed under 50 %, R42), `stat` (a saved counter at least n), `title` (the tier is done exactly
when the profile owns that title; the title's rule in `Config/Titles` is the rule), `secrets` (secrets
found). Paid or bound prizes count for none (R15, as for titles and notes).

## Zone achievements (61)

Rows show in this order in the zone's list: the zone's Field Notes in their old order, then the new ones.
"Needs": the feature that makes a row live; until then the row is hidden (never shown as impossible).

### 1 Birch Backwater (6)

| # | Id | Name | How (player text) | Rule | Reward | Teaches |
|---|---|---|---|---|---|---|
| 1 | `birch.catch5` FN | Five Friends | Catch 5 pets in Birch | catch, n 5, in zone | 26 Coins | the catch |
| 2 | `birch.medium` FN | Bigger Block | Thaw a Medium block | thaw medium | 26 Coins | block classes |
| 3 | `birch.sparkB` FN | Bright Spark | Catch a pet with Spark B or better | spark >= 6 | 26 Coins | Spark |
| 4 | `birch.show4` | Open House | Show 4 pets at your pen | show >= 4 | Decor: Birch Stump Stool | the exhibit |
| 5 | `birch.night` | Moonlit Pond | Catch a pet at night in Birch | night, in zone | Beam: Birch Dawn | day and night |
| 6 | `birch.found12` | Birch Naturalist | Find 12 Birch species | found birch >= 12 | Income Rush 10 min (rev 151; was Ember) | the Bestiary |

### 2 Amber Quarry (7)

| # | Id | Name | How | Rule | Reward | Teaches / needs |
|---|---|---|---|---|---|---|
| 1 | `amber.dig` FN | Dig Deep | Catch a digging pet | twist dig | 540 Coins | Diggers |
| 2 | `amber.large` FN | Quarry Chunk | Thaw a Large block in Amber | thaw large, in zone | 540 Coins | |
| 3 | `amber.star2` FN | Two Stars | Evolve a pet to 2 stars | evolve >= 2 | 540 Coins | evolution |
| 4 | `amber.titan` | Titan Tamer | Thaw a Titan block in Amber | thaw titan, in zone | Decor: Amber Geode | first Titan blocks |
| 5 | `amber.calm` | Cool Head | Thaw 5 blocks in Amber, heat under half | calm, n 5, in zone | Beam: Honey Glow | overheat (needs OVH-01) |
| 6 | `amber.low` | Gentle Flame | Thaw a block in Low mode | mode low | Beam: Dust Devil | Low mode (needs OVH-02) |
| 7 | `amber.found12` | Quarry Naturalist | Find 12 Amber species | found amber >= 12 | Income Rush 10 min (rev 151; was Ember) | |

### 3 Coral Tide (7)

| # | Id | Name | How | Rule | Reward | Teaches |
|---|---|---|---|---|---|---|
| 1 | `coral.shell` FN | Shell Shock | Crack a shell block | shell | 13K Coins | shell blocks |
| 2 | `coral.vanish` FN | Now You See It | Catch a pet that vanishes | archetype phantom (Blinker) | 13K Coins | Blinkers |
| 3 | `coral.large` FN | Reef Slab | Thaw a Large block in Coral | thaw large, in zone | 13K Coins | |
| 4 | `coral.rare3` FN | Rare Reef | Catch 3 Rare or better pets in Coral | rarity >= rare, n 3, in zone | 13K Coins | |
| 5 | `coral.shell5` | Shell Collector | Crack 5 shell blocks | shell, n 5 | Decor: Shell Pile | |
| 6 | `coral.titan` | Tide Titan | Thaw a Titan block in Coral | thaw titan, in zone | Beam: Lagoon | |
| 7 | `coral.found12` | Reef Naturalist | Find 12 Coral species | found coral >= 12 | Income Rush 10 min (rev 151; was Ember) | |

### 4 Pine Gorge (7)

| # | Id | Name | How | Rule | Reward | Teaches / needs |
|---|---|---|---|---|---|---|
| 1 | `pine.night` FN | Night Shift | Catch a night species | nightSpecies | 320K Coins | night species |
| 2 | `pine.large` FN | Gorge Boulder | Thaw a Large block in Pine | thaw large, in zone | 320K Coins | |
| 3 | `pine.sparkA` FN | Star Spark | Catch a pet with Spark A or better | spark >= 7 | 320K Coins | |
| 4 | `pine.catch25` FN | Gorge Regular | Catch 25 pets in Pine | catch, n 25, in zone | 320K Coins | |
| 5 | `pine.od` | Full Power | Thaw a block in Overdrive in Pine | mode overdrive, in zone | Beam: Moonbeam | Overdrive (needs OVH-02); listed once the Forge is unlocked (rev 117: Overdrive opens there, rev 109) |
| 6 | `pine.nightAll` | Night Owl | Find all 5 night species | foundSet pine_bat, night_moth, moon_owl, midnight_puma, will_o_wisp (rev 148: the Will-o'-Wisp added; a row earned with 4 stays earned) | Decor: Pine Lantern Post | |
| 7 | `pine.found12` | Gorge Naturalist | Find 12 Pine species | found pine >= 12 | Income Rush 10 min (rev 151; was Ember) | |

### 5 Obsidian Forge (8)

| # | Id | Name | How | Rule | Reward | Teaches / needs |
|---|---|---|---|---|---|---|
| 1 | `forge.overdrive` FN | Overdrive Burst | Burst a layer in Overdrive | overdrive (rev 106) | 13M Coins | the burst (needs OVH-02) |
| 2 | `forge.warm` FN | Warm Welcome | Thaw a warm block | warm | 13M Coins | warm vents |
| 3 | `forge.large` FN | Black Slab | Thaw a Large block in Forge | thaw large, in zone | 13M Coins | |
| 4 | `forge.epic` FN | Forge Find | Catch an Epic or better pet in Forge | rarity >= epic, in zone | 13M Coins | |
| 5 | `forge.catch40` FN | Forge Regular | Catch 40 pets in Forge | catch, n 40, in zone | 13M Coins | |
| 6 | `forge.warm5` | Vent Hopper | Thaw 5 warm blocks | warm, n 5 | Decor: Little Anvil | |
| 7 | `forge.core` | Core Melt | Thaw a Core block in Forge | thaw core, in zone | Beam: Molten Gold | |
| 8 | `forge.found12` | Forge Naturalist | Find 12 Forge species | found forge >= 12 | Income Rush 10 min (rev 151; was Ember) | |

### 6 Mushroom Grotto (8)

| # | Id | Name | How | Rule | Reward | Teaches |
|---|---|---|---|---|---|---|
| 1 | `grotto.large` FN | Cave Slab | Thaw a Large block in Grotto | thaw large, in zone | 360M Coins | |
| 2 | `grotto.epic2` FN | Glow Pair | Catch 2 Epic or better pets in Grotto | rarity >= epic, n 2, in zone | 360M Coins | the glow |
| 3 | `grotto.variant` FN | Cave Shine | Catch a Frost, Golden or Crystal pet in Grotto | variant, in zone | 360M Coins | |
| 4 | `grotto.catch50` FN | Grotto Regular | Catch 50 pets in Grotto | catch, n 50, in zone | 360M Coins | |
| 5 | `grotto.star3` FN | Three Stars | Evolve a pet to 3 stars | evolve >= 3 | 360M Coins | |
| 6 | `grotto.legend` | Lantern in the Dark | Catch a Legendary or better pet in Grotto | rarity >= legendary, in zone | Decor: Mushroom Trio | the bright glow |
| 7 | `grotto.core` | Deep Core | Thaw a Core block in Grotto | thaw core, in zone | Beam: Spore Glow | |
| 8 | `grotto.found12` | Grotto Naturalist | Find 12 Grotto species | found grotto >= 12 | Income Rush 10 min (rev 151; was Ember) | |

Co-thaw needs another player, so it stays in the general list (Helping Hand), not here (R28: no zone
achievement needs another player).

### 7 Polar Observatory (9)

| # | Id | Name | How | Rule | Reward | Teaches |
|---|---|---|---|---|---|---|
| 1 | `polar.slide` FN | Slip Slide | Catch a sliding pet | twist slide | 9.6B Coins | Sliders |
| 2 | `polar.slick` FN | Skate Catch | Catch a pet on slick ice | slick | 9.6B Coins | slick ice |
| 3 | `polar.large` FN | Ice Slab | Thaw a Large block in Polar | thaw large, in zone | 9.6B Coins | |
| 4 | `polar.epic3` FN | Polar Trio | Catch 3 Epic or better pets in Polar | rarity >= epic, n 3, in zone | 9.6B Coins | |
| 5 | `polar.night` FN | Polar Night | Catch a pet at night in Polar | night, in zone | 9.6B Coins | |
| 6 | `polar.catch60` FN | Polar Regular | Catch 60 pets in Polar | catch, n 60, in zone | 9.6B Coins | |
| 7 | `polar.aurora` | Aurora Catch | Catch a pet that comes with the aurora | condSpecies aurora (aurora_reindeer, starlight_moth) | Decor: Star Scope | Aurora species |
| 8 | `polar.titan` | Observatory Titan | Thaw a Titan block in Polar | thaw titan, in zone | Beam: Starlight | |
| 9 | `polar.found12` | Polar Naturalist | Find 12 Polar species | found polar >= 12 | Income Rush 10 min (rev 151; was Ember) | |

### 8 Radiant Scar (9)

Spec rev 147 (SCAR-01, owner 2026-12-08): zone 8 was the Sanctuary of the First Thaw; names and how-to
lines follow `docs/notes/RADIANT-SCAR-147.md` §2, every id is unchanged.

| # | Id | Name | How | Rule | Reward | Teaches |
|---|---|---|---|---|---|---|
| 1 | `sanctum.rite` FN | Rite of Thaw | Thaw a rite block | rite, in zone | 290B Coins | rite seams |
| 2 | `sanctum.legendary` FN | Radiant Treasure | Catch a Legendary or better pet in the Radiant Scar | rarity >= legendary, in zone | 290B Coins | |
| 3 | `sanctum.sparkS` FN | Pure Spark | Catch a pet with Spark S or better | spark >= 8 | 290B Coins | |
| 4 | `sanctum.large5` FN | Crater Five | Thaw 5 Large blocks in the Radiant Scar | thaw large, n 5, in zone | 290B Coins | |
| 5 | `sanctum.catch80` FN | Scar Regular | Catch 80 pets in the Radiant Scar | catch, n 80, in zone | 290B Coins | |
| 6 | `sanctum.ray` FN | First Shard | Light a star shard | ray | 290B Coins | the star shards |
| 7 | `sanctum.rite5` | Rite Keeper | Thaw 5 rite blocks | rite, n 5, in zone | Decor: Sundial | |
| 8 | `sanctum.core` | Heart of the Star | Thaw a Core block in the Radiant Scar | thaw core, in zone | Beam: Sunrise Halo | |
| 9 | `sanctum.found12` | Scar Naturalist | Find 12 Radiant Scar species | found sanctum >= 12 | Income Rush 10 min (rev 151; was Ember) | |

Coins per zone (identical to the Field Notes, `notes.share` 2 % of the next zone's unlock, the Radiant Scar its
own price x 30, 2 significant digits): 90 / 2,160 / 60K / 1.92M / 90M / 2.6B / 72B / 2.22T.

## General achievements (26 active, revision 175)

Always visible. A row shows its next open tier (name, how, reward) and one pip per tier. Rows 1-20 carry
the 46 titles of rev 46, Starstruck (rev 110) and Core Warden (rev 147) (rule = the title's rule in `Config/Titles`, unchanged). "Secret" rows show as a
"?" row until done (R23, R28).

| # | Id | Name | Tiers: how -> reward | Notes |
|---|---|---|---|---|
| 1 | `gen.freed` | Pet Rescuer | Free 1 / 25 / 100 / 500 / 2,500 / 10,000 pets -> First Thaw, Thaw Apprentice, Ice Breaker, Frost Melter, Glacier Mover, Endless Spring | titles |
| 2 | `gen.rarity` | Rare Finds | Catch a Rare / Epic / Legendary / Mythic / Celestial pet or rarer -> Lucky Find, Epic Eye, Legend Seeker, Myth Hunter, Star Catcher | titles |
| 3 | `gen.divine` | Beyond the Ice | Catch a Divine pet -> Beyond the Ice | secret |
| 4 | `gen.looks` | Rare Looks | Catch a Frost / Golden / Crystal pet, 10 Crystal pets -> Frostbitten, Golden Touch, Crystal Clear, Prism Keeper | titles; tiers cascade on lifetime counters |
| 5 | `gen.zones` | Explorer | Unlock 2 / 5 / 8 zones -> Explorer, Trailblazer, World Thawer | titles |
| 6 | `gen.species` | Naturalist | Find 10 / 40 / 80 species -> Naturalist, Field Scholar, Living Atlas | titles |
| 7 | `gen.albums` | Album Keeper | Complete 1 / 4 / 8 zone albums -> Album Keeper, Grand Curator, Starkeeper | titles (star shards; Starkeeper's id stays `sunkeeper`) |
| 8 | `gen.evolve` | Evolver | Evolve once / evolve to 5 stars -> Evolver, Five Star | titles |
| 9 | `gen.heater` | Heat Seeker | Own heater tier 3 / 6 / 9 / 12 -> Warmed Up, Heat Seeker, Furnace Heart, Living Sun | titles |
| 10 | `gen.trades` | Trader | Trade 1 / 25 times -> Fair Trader, Market Regular | titles; needs another player |
| 11 | `gen.cores` | Core Crew | Join 1 / 25 / 100 Core Ice rewards -> Core Breaker, Core Crew, Core Warden (rev 147, COR-02: the Core Ice counter's long goal) | titles |
| 12 | `gen.comets` | Comet Chaser | Claim 1 / 25 comets, catch a Starfall pet -> Stargazer, Comet Chaser, Starstruck | titles (rev 110: Starstruck is the third tier, Integration 4) |
| 13 | `gen.helped` | Helping Hand | Help thaw 1 / 25 co-thaw blocks -> Helping Hand, Warm Hands | titles; needs another player |
| 14 | `gen.snowfall` | Snow Angel | Catch 25 pets in Snowfall -> Snow Angel | title |
| 15 | `gen.warmFront` | Meltwater | Catch 25 pets in a Warm Front -> Meltwater | title |
| 16 | `gen.blizzard` | Blizzard Walker | Catch 25 pets in a Blizzard -> Blizzard Walker | title |
| 17 | `gen.aurora` | Night Light | Catch 10 pets on Aurora Nights -> Night Light | secret |
| 18 | `gen.brightEye` | Bright Eye | Catch 10 pets with Spark S or better -> Bright Eye | title |
| 19 | `gen.sparkScholar` | Spark Scholar | Catch 30 species at Spark A or better -> Spark Scholar | title |
| 20 | `gen.pristine` | Pristine Finder | Catch a pet with Spark S+ -> Pristine Finder | secret |
| 21 | `gen.daily` | Week of Thaws (REMOVED, spec rev 168, owner 2026-12-10: the daily reward is removed; id never reused, a saved done mark is dropped on load) | was: Claim the Daily reward 7 times -> Income Rush 15 min | `stats.dailyClaims` stays in the template, never read |
| 22 | `gen.gallery` | Full Gallery | Show 10 pets at your pen -> Income Rush 10 min | show >= 10 (Coins slots reach 10) |
| 23 | `gen.pack` | Pack Leader | Own 5 follow slots -> Income Rush 15 min | `followSlots` >= 5 |
| 24 | `gen.huddle` | Best Buddies | Complete a huddle -> Decor: Pet Bed | needs HDL-01 |
| 25 | `gen.research` | Deep Research | Reach Bestiary research level 4 -> Income Rush 15 min (rev 151; was an Ember for your newest zone) | |
| 26 | `gen.secrets` | Wanderer | Find 5 secrets / all 12 built secrets (was 14, then 13; owner 2026-12-09) -> Wanderer (Rare title), Secret Keeper (Legendary title) | new titles |
| 27 | `gen.fairy` | She was a fairy | Catch any fairy in a chase | Secret, Epic title in pink #FF93CC. Lifetime catches only. |

New titles (rev 111): `wanderer` (Rare), `secretKeeper` (Legendary), `lanternKeeper` (Epic), `starReader`
(Epic); rule kinds `secrets` (found count) and `secret` (one secret id). 46 + 4 = 50; with Starstruck (rev 110) and Core Warden (rev 147) 52 (rev 155 count).

## Beam looks (16 + the heater's own)

Owner 2026-12-09: Fern (`fern`, from `sec.hollowLog`) and Smoke Quartz (`smokeQuartz`, from `sec.lavaFall`)
are removed with their secrets' hosts; the two ids are never reused. A saved profile that owns or wears one
loads safely: `StyleLogic.repair` drops the unknown id and a worn one falls back to the default (`""`).

A look is cosmetic only (R28): it recolours the drawn beam, its hit glow and the glow's light; never the
heater model, Heat, speed, width of a thaw line or the corridor. Default `""`: the held heater's own colour
(today). No look uses the overheat band (hue under 40 or over 345 degrees at saturation over 0.45), so the
red-orange overheat tint (R42) stays unique; while a sweep costs, the tint replaces the look. Styles:
`solid`; `pulse` (the drawn width breathes +-15 % at 1.2 Hz; solid with Reduced Motion); `sparkle` (at most
8 particles a second along the first 70 % of the beam from the heater, never over the trace face; solid with
Low effects and for other players' beams beyond the 3 nearest).

| Id | Name | Core | Edge | Style | From |
|---|---|---|---|---|---|
| `birchDawn` | Birch Dawn | #FFFBEA | #9EE6B8 | solid | `birch.night` |
| `honeyGlow` | Honey Glow | #FFF6D6 | #F2C94C | solid | `amber.calm` |
| `dustDevil` | Dust Devil | #FFFFFF | #E3CFA0 | sparkle | `amber.low` |
| `lagoon` | Lagoon | #E9FFFC | #2EC4B6 | solid | `coral.titan` |
| `moonbeam` | Moonbeam | #F2F5FF | #8FA6FF | pulse | `pine.od` |
| `moltenGold` | Molten Gold | #FFF8E1 | #FFD23F | pulse | `forge.core` |
| `sporeGlow` | Spore Glow | #F6EDFF | #B98CFF | pulse | `grotto.core` |
| `starlight` | Starlight | #FFFFFF | #A8DCFF | sparkle | `polar.titan` |
| `sunriseHalo` | Sunrise Halo | #FFFFFF | #FFE9A3 | sparkle | `sanctum.core` |
| `wishwater` | Wishwater | #F0FFFF | #5FC8E8 | sparkle | secret `sec.wishingWell` |
| `oreGlint` | Ore Glint | #FFFFFF | #C9C2B8 | sparkle | secret `sec.lunchbox` |
| `highNoon` | High Noon | #FFFFFF | #FFF3A0 | solid | secret `sec.topTerrace` |
| `nightSky` | Night Sky | #E6EBFF | #3D4FD1 | sparkle | secret `sec.owlHollow` |
| `glowworm` | Glowworm | #EFFFF6 | #4DEBB0 | sparkle | secret `sec.echoCave` |
| `glacier` | Glacier | #FFFFFF | #CFF3FF | pulse | secret `sec.lostSled` |
| `lotus` | Lotus | #FFF5FA | #FF8FC8 | pulse | secret `sec.shrineBell` |

## Pen decor (12 items, 6 fixed slots)

Each item is a recognisable multi-part prop (`PropKind` attribute) of at most 12 parts and 1,000
triangles, no lights, particles, sounds or scripts; footprint at most 4 x 4 studs; at most 4.5 studs tall in
the front yard (S1-S4, so the gallery stays in view from the plaza) and 6 at the back (S5, S6). Its main body
collides; small details do not. Every item has one home slot shared with one other item; showing one hides
its slot-mate. A newly earned item is shown at once when its slot is empty; nothing replaces a shown item by
itself.

Slots in the pen's local frame (X right, Z back from the pen centre; front edge Z -18, pedestals Z 1-10,
collector (13, -11), sign (-14, -13.5), the walk from the front opening to the pedestals X -4..4). They form
an uneven clump of three front-left, a single front-right and a pair at the back right, with clearings
front-centre and back-left; no row, mirror, ring or grid. Each base turns and nudges every slot by its own
seeded jitter (yaw +-15 degrees, position +-0.75 studs, `Random` seeded by the base index), so no two pens
match and no prop lines up with its copies along a column.

| Slot | X, Z | Yaw | Items (either one) |
|---|---|---|---|
| S1 | -11, -9 | 17 | Birch Stump Stool / Mushroom Trio |
| S2 | -15.5, -5.5 | -42 | Amber Geode / Pet Bed |
| S3 | -7.5, -4 | 68 | Shell Pile / Toad Statue |
| S4 | 8.5, -15.5 | -27 | Little Anvil / Tide Bell |
| S5 | 11.5, 13.5 | 152 | Pine Lantern Post / Snow Friend |
| S6 | 5.5, 12.5 | -103 | Star Scope / Sundial |

| Id | Name | Looks like | From |
|---|---|---|---|
| `birchStump` | Birch Stump Stool | a cut birch stump with ring marks and a red-capped mushroom at its foot | `birch.show4` |
| `amberGeode` | Amber Geode | a split grey boulder full of amber crystal points, two loose crystals beside it | `amber.titan` |
| `shellPile` | Shell Pile | a big spiral shell, two clams, a starfish and a coral sprig on a sand patch | `coral.shell5` |
| `pineLantern` | Pine Lantern Post | a wooden post with a crossbar, a paper lantern (unlit) and a pine sapling | `pine.nightAll` |
| `littleAnvil` | Little Anvil | an anvil on a log with tongs leaning on it and a hammer | `forge.warm5` |
| `mushroomTrio` | Mushroom Trio | three violet-capped mushrooms of uneven size on a mossy mound (no glow) | `grotto.legend` |
| `starScope` | Star Scope | a small brass telescope on a wooden tripod, a snow cap on one leg | `polar.aurora` |
| `sundial` | Sundial | a white stone dial with a gold pointer and a lotus at its foot | `sanctum.rite5` |
| `petBed` | Pet Bed | a round cushioned pet bed with a chew toy | `gen.huddle` |
| `snowFriend` | Snow Friend | three stacked snowballs with stick arms, a scarf and a carrot nose | secret `sec.snowFriend` |
| `tideBell` | Tide Bell | a small ship's bell on a driftwood post with a rope | secret `sec.tideBell` |
| `toadStatue` | Toad Statue | a stone toad sitting on a mossy rock | secret `sec.toad` |

---

## SPOILERS: secrets (14)

**Spoiler section.** Player-facing material (store page, social posts, loading tips, the Achievements panel)
never names, hints at or maps these. The secret catalogue lives server-only
(`ServerScriptService/Server/Secrets`); world props carry no secret marker the client can read.

Triggers (all checked on the server, R28): **place** = the character's root within the radius of the
secret's anchor for 1 s while standing on ground, with no R21 movement flag in the last 2 s; **prompt** = a
ProximityPrompt on the prop with one verb (no object text, 8 studs, line of sight), re-checked on the server
(root within 10 studs of the anchor, a clear ray from the head, at most 2 tries a second); **dig catch** =
a catch of a `dig` twist pet whose catch point is within 15 studs of the anchor; **chain** = ordered steps
saved per player, a step out of order does nothing. A condition (night, a weather) must hold at that moment.
A secret in a locked zone cannot be found (the zone must be unlocked). Hidden places are reached by the
default character with Boots level 0 along natural dressing (rock steps, roots, drifts) that reads as part
of the zone, never a ladder or a sign.

| # | Id | Name | Place | Prop (multi-part, grounded) | Trigger | Condition | Reward |
|---|---|---|---|---|---|---|---|
| 1 | `sec.snowFriend` | Snow Friend | hub, the snowed-in strip behind the east pens: behind pen 8, between two snow banks, its mouth to the lobby wall (owner 2026-12-09: hidden for real) | a snowman with stick arms, scarf and carrot nose among drifts | place, 6 studs | Blizzard | Decor: Snow Friend |
| 2 | `sec.wishingWell` | Wishing Well | hub, behind pen 2 (west column) in a grey rock alcove, its mouth to the lobby wall (was on the Core Ice crater's outer rim) (owner 2026-12-09: hidden for real) | a stone well with a small roof, a bucket and ice in the shaft | prompt "Warm", hold 1.5 s | none | Beam: Wishwater |
| 3 | `sec.hollowLog` | Hollow Log (REMOVED with the hollow log, owner 2026-12-09: unhosted, `built = false`, no reward, id kept for saves) | Birch, a gully beside the frozen pond | a fallen hollow birch log, 7 studs tall inside (rev 119), ferns at both ends | place inside, 2.5 studs | none | none (was Beam: Fern, removed) |
| 4 | `sec.lunchbox` | Miner's Lunchbox | Amber, an old ore cart in a nook of ochre rock at the hill's foot away from the path (owner 2026-12-09: hidden for real) | a tipped ore cart on a short bit of rail with a pick | dig catch within 15 studs | none | Beam: Ore Glint |
| 5 | `sec.topTerrace` | Top Terrace | Amber, the highest ochre terrace, up a run of rock ledges, set back behind a low crest of rock (owner 2026-12-09: hidden for real) | a stone cairn with a ribbon on a stick | place, 4 studs | none | Beam: High Noon |
| 6 | `sec.tideBell` | Tide Bell | Coral, a limestone and coral-red alcove west of the reef arch (was under it) (owner 2026-12-09: hidden for real) | a ship's bell wrapped in frozen seaweed on a driftwood frame | prompt "Ring" | none | Decor: Tide Bell |
| 7 | `sec.owlHollow` | Owl's Hollow | Pine, a small cave behind the timber gate, its mouth half hidden by a fallen pine | a twig nest with three painted pebbles | place inside, 3 studs | night | Beam: Night Sky |
| 8 | `sec.lavaFall` | Behind the Lava Fall (REMOVED with the lava fall, owner 2026-12-09: unhosted, `built = false`, id kept for saves) | Forge, a frozen lava fall on a black ledge; a gap at one end opens to a warm nook | a cooled anvil-stone with a dented kettle | place in the nook, 3 studs | none | none (was Beam: Smoke Quartz, removed) |
| 9 | `sec.toad` | Sleeping Toad | Grotto, under a giant mushroom cap off the path, in a nook of dark rock (owner 2026-12-09: hidden for real) | a frosted stone toad as big as a player | prompt "Warm", hold 1.5 s | night | Decor: Toad Statue |
| 10 | `sec.echoCave` | Echo Cave | Grotto, a side cave behind the domed vault through a narrow gap (3.6 x 7 studs, rev 119) between mushroom columns | a pool of still water with glowing pebbles (unlit parts, Neon only) | place inside, 3 studs | none | Beam: Glowworm |
| 11 | `sec.lostSled` | Lost Sled | Polar, in the lee of a snow bank near the zone's outer wall (owner 2026-12-09: hidden for real) | an overturned wooden sled with a rope and an unlit lantern | place, 5 studs | Snowfall | Beam: Glacier |
| 12 | `sec.shrineBell` | Hidden Shrine | Heartwood (the Radiant Scar's inner part), the keeper's ruined shrine beside the court, turned away from the walk behind a thicket (owner 2026-12-09; was on the crater's far rim, rev 147) | a squared bronze bell hanging from a yoke between the shrine's back posts | prompt "Ring" | none | Beam: Lotus |
| 13 | `sec.lanternPath` | Lantern Path (chain) | each in a rock nook (owner 2026-12-09): Birch east of the pond, Coral by the beached boat, Grotto beside the mushroom vault, Radiant Scar uprange of the crater (rev 147) | 4 old stone lanterns | prompt "Warm" (1 s) on each, in that order | none | Title: Lantern Keeper |
| 14 | `sec.starStones` | Star Stones (chain) | hub behind pen 10 among blue-grey rocks (was at the heat tower's green circle; owner 2026-12-09), Pine on a cliff top, Polar beside the telescope dome | 3 carved star stones set in the ground | place on each, in that order, 2.5 studs | hub and Pine at night, Polar on an Aurora Night | Title: Star Reader |

Chain clues (no UI): a warmed lantern stays lit for that player only (client-side from the replicated step
count; at most 4 PointLights) and the next zone's emblem glows on its cap; a lit star stone glows for that
player and shows the next stone's zone emblem carved on its face. Steps out of order leave the prop dark.

Props: 12 singles + 4 lanterns + 3 star stones = 19 (17 hosted: the lava fall nook and the hollow log were
removed, owner 2026-12-09), each at most 30 parts, placed in the zone's organic
clumps (a secret prop is never alone on open ground unless the place itself is the hideout), passing
`PlacementLint`; hidden routes count toward the zone's dressing budget.
