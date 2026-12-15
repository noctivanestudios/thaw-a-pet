# Bestiary expansion (spec rev 148)

Spec and plan only (offline, no Studio, no pets built). Owner input:
`design/owner-input/2026-12-08-bestiary-expansion.md` ("Ідеї мені подобаються, дозволяю розширити бестіарій";
infected woodland creatures in the Radiant Scar "і звичайних, і вищих рідкостей") and
`design/owner-input/2026-12-08-golems-sentinel.md` (Forge stone and metal golems; a big Epic Sentinel; a big,
not giant, horned armoured beast; the three reference images are mood only). Data source for every table
below: `docs/notes/BESTIARY-148.json` (ids, numbers, rarities, sizes, plans, chase, conditions, bonuses,
briefs, text). Sim: `lune run tools/sim/bestiary_sim.luau --add docs/notes/BESTIARY-148.json --compare`.

Depends on: rev 145 (Glimmeye, Grotto Epic, night, Bestiary #121, branch `feat/grotto-night-eye`) and rev 147
(the zone renamed Radiant Scar, its inner part behind the 75 % Overworld gate, branch `spec/radiant-scar`;
spec rev 154 lowered the gate to 70 %).
The zone id stays `sanctum` (ids are saved).

> **Spec rev 159 (owner 2026-12-09): the Mimic Crate is shelved.** "Shelve it. We'll do without the mimic for
> now; no such thing at release" and "Don't add the mimic as a pet to the game at all for now". `mimic_crate`
> (Forge, Epic, #131 below) is in `Config/Pets.SHELVED`: its recipe, B1 model, dex entry, size class, Catch
> Coins talent and §5.2 twist numbers stay in the repo, but no catalogue list, number, roll path, count, gate,
> milestone, achievement, grant or trade holds it (GAME_SPEC §3 "Shelved species"). Rev 148 therefore ships
> 30 of these 31 species: the catalogue is 151 (Forge 18, Epic 22), the numbers after #130 move down one
> (#132–#152 here are #131–#151 in the game, no gap: nothing was released and saves hold species ids), the
> Heartwood gate is 103 of 147 and BST-07 (§5.2) is blocked. Restoring it is one line (delete it from
> `SHELVED`); it then takes the next free number. The tables below keep the rev 148 plan as written.

## 1. Counts per zone and rarity

Before = main (120) plus rev 145's Glimmeye; after = rev 148.

| Zone | C | U | R | E | L | M | Ce | T | D | Total |
|---|---|---|---|---|---|---|---|---|---|---|
| Birch | 5 → 6 | 4 | 3 | 2 → 3 | 1 | | | | | 15 → 17 |
| Amber | 4 | 4 | 3 → 5 | 2 | 1 | 1 | | | | 15 → 17 |
| Coral | 4 → 5 | 3 → 4 | 3 | 2 | 2 | 1 | | | | 15 → 17 |
| Pine | 3 → 4 | 3 | 3 → 4 | 3 | 2 | 1 | | | | 15 → 17 |
| Forge | 2 → 3 | 3 | 3 | 2 → 3 | 2 → 3 | 2 → 3 | 1 | | | 15 → 19 |
| Grotto | 2 → 3 | 2 → 3 | 2 | 4 → 5 (rev 145: 3 → 4) | 2 | 2 → 3 | 1 | 1 | | 16 → 20 |
| Polar | 1 → 2 | 1 → 2 | 1 → 2 | 2 | 3 → 4 | 2 | 3 | 2 | | 15 → 19 |
| Radiant Scar | 1 → 3 | 1 → 3 | 1 → 3 | 1 → 3 | 1 → 2 | 2 → 3 | 3 | 2 | 3 → 4 | 15 → 26 |
| **All** | 22 → 30 | 21 → 26 | 19 → 25 | 18 → 23 | 14 → 17 | 11 → 14 | 8 | 5 | 3 → 4 | 121 → 152 |

31 new species (#122–#152). No zone gains a tier it did not have, and no tier's size-class fallback
(rev 38) changes: every new species sits in a tier that already has a species of its size class or
smaller (checked in §6), so the rarity odds of every block class in every zone are unchanged.

The Polar and Scar low tiers go from 1 / 1 / 1 to 2 / 2 / 2 and 3 / 3 / 3 (owner gap 2). Pine gets a day
Common (by day its Common tier was the Striped Skunk alone). Slimes are Commons in the five zones whose
Common tier was thin or had no slime (Coral, Pine, Grotto, Polar, the Scar); Birch (5 Commons) and Amber
(4, all burrowers) get none, and the Forge already has the Magma Slime, so its new Common is the Cobble
Golem (reversible).

## 2. The species

Rarity income at ★1, Spark C (rev 136 table: zone base × rarity; catch reward = 15 s of it). Chase:
archetype (+ twist). Bonus: every Epic-or-rarer species has exactly one talent or follower skill
(`tools/sim/petmeta_catalog.mjs` enforces it).

| # | Id | Name | Zone | Rarity | Size | Plan | Chase | Condition | Bonus (Epic+) | Income/s ★1 C | Batch |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 122 | `sproutling` | Sproutling | Birch | Common | tiny | plant (seed) | Runner |  |  | 1 | D |
| 123 | `honey_queen` | Honey Queen | Birch | Epic (owner 2026-12-08; was Legendary) | medium | insect (bee) | Flyer |  | talent collector | 45 | E |
| 124 | `jarling` | Jarling | Amber | Rare | small | object (jar) | Vaulter |  |  | 30 | B1 |
| 125 | `glowball_scarab` | Glowball Scarab | Amber | Rare | tiny | insect (beetle) | Heavy |  |  | 30 | E |
| 126 | `tidepool_slime` | Tidepool Slime | Coral | Common | small | blob | Vaulter |  |  | 100 | A |
| 127 | `glowlure_angler` | Glowlure Angler | Coral | Uncommon | tiny | fish | Zigzagger |  |  | 150 | E |
| 128 | `sap_slime` | Sap Slime | Pine | Common | small | blob | Vaulter |  |  | 1K | A |
| 129 | `will_o_wisp` | Will-o'-Wisp | Pine | Rare | tiny | spirit (wisp) | Blinker | night only |  | 3K | D |
| 130 | `cobble_golem` | Cobble Golem | Forge | Common | small | golem | Heavy |  |  | 10K | B2 |
| 131 | `mimic_crate` | Mimic Crate | Forge | Epic | small | object (crate) | Runner + mimic |  | talent coins | 450K | B1 |
| 132 | `ironclad_golem` | Ironclad Golem | Forge | Legendary | medium | golem | Heavy |  | talent capacity | 1.5M | B2 |
| 133 | `clockwork_centipede` | Clockwork Centipede | Forge | Mythic | large | serpent (centipede) | Zigzagger |  | talent mastery | 4.1M | B1 |
| 134 | `glowcap_slime` | Glowcap Slime | Grotto | Common | small | blob | Vaulter |  |  | 100K | A |
| 135 | `capling` | Capling | Grotto | Uncommon | tiny | plant (mushroom) | Runner |  |  | 150K | D |
| 136 | `snapbloom` | Snapbloom | Grotto | Epic | medium | plant (bloom) | Heavy |  | talent catch | 4.5M | D |
| 137 | `crowned_slime` | Crowned Slime | Grotto | Mythic | medium | blob | Vaulter |  | talent income | 41M | A |
| 138 | `frost_slime` | Frost Slime | Polar | Common | small | blob | Vaulter + slide |  |  | 1M | A |
| 139 | `drift_pika` | Drift Pika | Polar | Uncommon | tiny | sitter | Zigzagger |  |  | 1.5M | E |
| 140 | `orrery_beetle` | Orrery Beetle | Polar | Rare | tiny | insect (beetle) | Zigzagger |  |  | 3M | E |
| 141 | `mist_steed` | Mist Steed | Polar | Legendary | large | quad (foal) | Runner |  | skill sureFoot | 150M | D |
| 142 | `gilded_slime` | Gilded Slime (infected) | Radiant Scar | Common | small | blob | Vaulter |  |  | 10M | A |
| 143 | `giltbun` | Giltbun (infected) | Radiant Scar | Common | small | sitter | Vaulter |  |  | 10M | C |
| 144 | `shardling` | Shardling (infected) | Radiant Scar | Uncommon | tiny | quad | Zigzagger |  |  | 15M | B2 |
| 145 | `glintfox` | Glintfox (infected) | Radiant Scar | Uncommon | small | quad | Zigzagger |  |  | 15M | C |
| 146 | `lantern_watchcat` | Lantern Watchcat | Radiant Scar | Rare | small | sitter | Vaulter |  |  | 30M | E |
| 147 | `prismquill` | Prismquill (infected) | Radiant Scar | Rare | tiny | quad | Runner |  |  | 30M | C |
| 148 | `radiant_sentinel` | Radiant Sentinel (infected) | Radiant Scar | Epic | large | golem | Heavy | inner part only | skill steady | 450M | B2 |
| 149 | `gildhorn_stag` | Gildhorn Stag (infected) | Radiant Scar | Epic | large | quad | Runner | inner part only | talent cooling | 450M | C |
| 150 | `shieldhorn` | Shieldhorn (infected) | Radiant Scar | Legendary | large | quad | Runner |  | talent emergency | 1.5B | B2 |
| 151 | `lumenbark_bear` | Lumenbark Bear (infected) | Radiant Scar | Mythic | large | sitter | Vaulter | inner part only | talent thaw | 4.1B | C |
| 152 | `wandering_bellshrine` | Wandering Bellshrine | Radiant Scar | Divine | medium | object (shrine) | Blinker | inner part only | talent heat | 120B | B1 |

"Infected" is a design tag only: no player text says it; the Hallow look (§3) tells it.

### Briefs and text

Feature = the Bestiary look line (`feature`), hint = the short line (`hint`), dex = the found entry (`DEX`,
at most 120 plain ASCII characters, unique, never another species' name; the sim's data check passes).
Briefs are a target for the builder, not a pixel spec; every model obeys PETBUILDER "Shapes" (Block and
Wedge only, stepped masses, at most 40 parts, flat square eyes with a square highlight, cream rims on dark
heads, mirrored twins, the z-fight guard) and is cute, never creepy: no teeth, no empty eyes, no cracked
or broken look, friendly eyes on every species.

| # | Name | Visual brief (parts, palette) | Feature | Hint | Dex |
|---|---|---|---|---|---|
| 122 | Sproutling | Stepped seed body tan #C9A26B with a cream belly #F2E3C4, two leaf wedges #7CC15A on top, three short root-toe bars #6B4A2E a side, face on the seed front; about 16 parts. | Two fresh leaves sprout from its head | Pops up where the ice melts | Plants itself in warm puddles at night and wakes up a little taller every morning. |
| 123 | Honey Queen | Plush bee: stepped round body gold #F2B630 with two dark stripes #4A3420, cream glass wings #FFF6E0, short antennae, a tiny gold crown #F2C440 with an amber gem #FFB320; about 26 parts. | A tiny crown sits between its antennae | Hums a tune the whole hive knows | Visits every flower in the backwater before noon and leaves a drop of honey in each frozen one. |
| 124 | Jarling | Walking clay jar: terracotta belly #C8754A in two steps, a cream glaze band #F1DDB5 carrying the eyes, a narrow neck and lip, a dark lid cap #6B3B22 with two amber bead cubes #FFC24A, two stubby feet; about 18 parts. | A clay jar that walks on two stubby feet | Rattles when it hops | Keeps shiny pebbles under its lid and hops away rattling whenever someone tries to peek inside. |
| 125 | Glowball Scarab | Bronze beetle #5A3E1E with a green-gold shell #7FA04A / #E0B43C and a short head horn, pushing a glowing amber block ball (neon #FFC24A) as big as its body that touches its front legs; about 22 parts. | Pushes a glowing ball of amber | Never lets go of its ball | Rolls the same glowing ball up and down the quarry all day and naps curled around it at night. |
| 126 | Tidepool Slime | Translucent turquoise slime #4FD1C5 (glass) round a darker sea-green core cube #2E9C8F, a little pink shell #F49AB0 and a starfish speck #FFB36B stuck on top; about 10 parts. | A little seashell sticks to its head | Wobbles from puddle to puddle | Soaks up the tide every morning and squeezes out a little rain whenever it gets too full. |
| 127 | Glowlure Angler | Round deep-blue fish #2E4C8C with a pale belly #BFD6F2, big friendly eyes and no teeth, a bent stalk on its head holding a warm neon square lure #FFE07A, small fins; about 18 parts. | A little lantern dangles over its nose | Follows its own light | Swims with its lantern held high at dusk so lost little fish can find their way home. |
| 128 | Sap Slime | Honey-amber translucent slime #E0A040 (glass) round a dark amber core #8A5A1E, a pine sprig (two needle bars #3E6B3A) and a tiny cone #7A4E2A stuck on top; about 11 parts. | A pine cone is stuck in its sticky top | Sticks to anything it bumps | Drips down the pine trunks in the afternoon sun and picks up a new needle every time it bounces. |
| 129 | Will-o'-Wisp | Floating teardrop flame: stepped neon body pale teal #9FF5E6 over an edge #4FC7C0, narrowing to a tail tip that touches the ground, a curling flame tip on top, two dark square eyes with cream rims, no legs; about 12 parts. | A floating teal flame with a sleepy face | Glimmers just out of reach | Bobs between the pines after dark and blinks away whenever someone tries to follow it home. |
| 130 | Cobble Golem | Stout pebble golem standing upright: stepped stone torso #8A8580 / #5C5752, a small head block, short arms with big square fists resting near the ground, stumpy legs, thin ember-orange neon seams #FF8A3A at the joints; about 22 parts. | A pebble golem with warm glowing seams | Stomps along the slag heaps | Stacks warm stones into tiny towers by the smelter, then knocks them over and starts again. |
| 131 | Mimic Crate | Wooden supply crate #A0703C with dark bands #5A3A1E and iron corner caps #6B6B70; the lid, hinged at the back, is open a crack in front like a smile, showing a soft pink inside #E88A9A and a little tongue (no teeth); two big eyes on the front panel; four stubby legs; about 24 parts. | A supply crate with eyes and a happy lid | Hides among crates | Sits very still among the smithy's supply crates and giggles with its lid when someone walks past. |
| 132 | Ironclad Golem | Upright iron golem: dark iron plates #4A4E57 with rivet cubes #B0B6BF, a furnace belly grate glowing orange (neon #FF7A2E), a light face plate #8C929C with cream eye rims, a little chimney on each shoulder with a detached smoke puff; about 32 parts. | A little furnace glows in its belly | Its belly glows when it is happy | Guards the smithy yard all night and warms its furnace belly on the coals before dawn. |
| 133 | Clockwork Centipede | Six brass segments #C9A04A in a straight line with copper bands #B5653A, a dark leg pair #4A3A2A per segment, square gear plates on both sides, a wind-up key on its back, a round-faced head with big eyes and two antenna bars; about 34 parts. | A wind-up key turns on its back | Ticks as it scurries | Winds itself up at the smithy every morning and clicks off down the rails until its key stops turning. |
| 134 | Glowcap Slime | Violet translucent slime #9A6BD8 (glass) round a deep plum core #4A2A78, a tiny mushroom on top: cream stem #EDE1C8 and a glowing teal cap #6FF0C8 (neon); about 11 parts. | A tiny glowing mushroom grows on top | Glows brighter when it hops | Grows a new mushroom every time it naps in the damp and shares the old one with the cave toads. |
| 135 | Capling | Walking mushroom: a stout cream stem body #EDE1C8 with the face under the brim, a wide stepped cap #C04A6A with cream spots #F4E8D0, two root feet #8A6A4A; about 16 parts. | A little mushroom that walks on its roots | Tips its cap to say hello | Waddles from puddle to puddle and lifts its cap to drink the drips from the grotto ceiling. |
| 136 | Snapbloom | Bulb flower: root-ball body #6B4A2E on short root feet, a green stem #4FAA5A with two leaf arms, a round bud head of two magenta petal halves #E0508A slightly open (soft pink inside #FFB3C8, rounded nubs, no teeth), eyes on the upper petal; about 26 parts. | Its bud snaps shut like a little mouth | Snaps at fireflies, never at you | Opens its petals wide to catch glowing spores, then snaps shut and hums while it chews. |
| 137 | Crowned Slime | Big royal-blue translucent slime #6A7BE8 (glass) round a deep indigo core #2E2A78, a gold crown #F2C440 with three square gems (ruby #E0405A, teal #3FD0C0, pearl #FFF6E0), little gold drips down its sides; about 16 parts. | A gold crown sits on its wobbly head | Every slime bows to it | Holds court in the deepest pool of the grotto and wobbles proudly whenever another slime hops by. |
| 138 | Frost Slime | Pale icy-blue slime #A8DDF5 (glass) round a cobalt core #3A6AB0, a little cap of snow #F2F7FF and two ice-crystal wedges #E8F6FF on top; about 11 parts. | Wears a little cap of fresh snow | Slides on its belly down every slope | Glides across the slick ice on its belly and wobbles back up the slope to do it all again. |
| 139 | Drift Pika | Round fluffy pika: snow-white body #F2F5FA, small round grey-blue ears #B8C6D6, a tiny pink nose, a tuft of dry grass #C9B46A in its mouth, no visible tail; about 16 parts. | Carries a tuft of dry grass everywhere | Squeaks and darts between drifts | Stores dry grass under the observatory steps and squeaks at anyone who walks too close to its pile. |
| 140 | Orrery Beetle | Navy shell #2A3A6E with star specks #FFF1B8, two thin brass ring bars #C9A04A arching over its back holding three planet cubes (blue #5AA0E8, orange #F08A3A, white #F2F7FF); about 24 parts. | Tiny planets circle over its shell | Hums when the stars come out | Lives in the observatory's old brass instruments and sets its planets turning whenever the sky is clear. |
| 141 | Mist Steed | Silver-blue foal #CFDDEB with long legs and a big head, mane and tail of drifting white mist #F2F7FF (glass, stepped), an aurora-green streak #7FE8C0 in the mane, hooves fading into small mist puffs; about 30 parts. | Its mane and tail are drifting mist | Gallops off into the fog | Gallops across the snowfield on foggy nights and leaves hoofprints that fade before morning. |
| 142 | Gilded Slime | Cream-gold translucent slime #F5E3A8 (glass) round a glowing gold core #FFD86A (neon), three small Hallow crystals #FFF6D6 growing on top; about 11 parts. | Gold flecks shimmer inside it | Shinier every day | Soaked up the golden light near the crater and now leaves a faint shining trail wherever it hops. |
| 143 | Giltbun | Cream bunny #EDE3CF with long ears tipped by Hallow crystals #FFE7A0, thin gold vein bars #E8B33A on its back, one small crystal on its fluffy tail; about 22 parts. | Crystal tips grow on its ears | Its ears chime when it hops | Was a plain woodland bunny until the light reached its burrow, and now its ears ring like tiny bells. |
| 144 | Shardling | Little four-legged critter of pale quartz #F4F0FF (glass) with a glowing gold core cube #FFD86A inside, three stepped Hallow crystals down its back, dark square eyes with cream rims; about 18 parts. | Living crystal with a warm core | Chimes when it skitters | Broke off a fallen sky shard and skitters around the crater, chiming whenever it bumps into a stone. |
| 145 | Glintfox | Russet fox kit #C8693A with a cream chest #F4E6CC, its fluffy tail half turned into a pale-gold crystal brush #FFE7A0, gold veins on its legs, a small gem on its forehead; about 24 parts. | Its tail is half crystal | Leaves a glint where it turns | Darts through the turning woods, and the crystal half of its tail flashes every time it changes course. |
| 146 | Lantern Watchcat | Pale stone cat #D8D2C2 sitting upright like a shrine guardian, darker joints #A89E88, gold-leaf ear tips #E8B33A, a small stone lantern on its back with a warm neon light #FFD27A, calm square eyes; about 24 parts. | A stone cat with a lantern on its back | Keeps watch over the path | Sits perfectly still by the old paths all day, then lights its lantern and patrols the woods at dusk. |
| 147 | Prismquill | Low hedgehog with a brown face #8A6440 and a cream belly, its quills grown into pale crystal wedges #FFF1C8 with gold tips #E8B33A (stepped, mirrored); about 24 parts. | Every quill is a little crystal | Curls into a glittering ball | Hid in a crystal patch through the whole spread and came out wearing a coat of shining quills. |
| 148 | Radiant Sentinel | Tall pale-stone guardian #E6E1D3 / #BFB59A with gold veins #E8B33A, a glowing core in its chest #FFF1B8 (neon), a stepped helm head with a small crest, broad shoulder plates with Hallow crystals on both, big gentle hands, warm eyes; about 34 parts. | A stone guardian with a glowing heart | Stands guard by the great tree | Stood by the old path for a thousand years and woke up the day the light reached its heart. |
| 149 | Gildhorn Stag | Cream-white stag #EDE6D8 with gold-leaf spots #E8B33A, branching antlers of pale-gold Hallow crystal #FFE7A0 with glowing tips (neon), a crystal pendant growing at its chest; about 32 parts. | Its antlers have turned to crystal | Its antlers glow at dusk | Walks under the great tree and rings its crystal antlers to call the other turned creatures home. |
| 150 | Shieldhorn | Heavy, low four-legged beast: warm sand hide #B89A6E under pale stone armour plates #D9D2BF, a wide rounded shield frill behind the head rimmed in gold #E8B33A with a glowing gem #FFF1B8 in its middle, a short nose horn and two brow horns #F4EAD2, thick post legs, a short plated tail, small Hallow crystals along the spine, big friendly eyes; about 36 parts. | A shield-like frill with a glowing gem | Charges, then stops to sniff flowers | Grazes along the crater rim and lowers its great frill like a shield whenever something startles it. |
| 151 | Lumenbark Bear | Honey-cream bear #E9D9B0 sitting, Hallow crystal patches on both shoulders #FFF6D6, a small crystal sapling on its back (gold trunk bars #C99A3A, glowing crystal leaf cubes #FFF1B8 neon); about 34 parts. | A crystal sapling grows on its back | Naps in the great tree's light | Sleeps between the roots of the great tree, and the little sapling on its back grows a new leaf each year. |
| 152 | Wandering Bellshrine | Little walking shrine: a stepped pale-stone base #E6E1D3 on four stubby feet with the face on its front, two small pillars #BFB59A, a gold roof with upturned wedge corners #E8B33A and a gold finial, a bronze bell #C99A3A hanging inside with a glowing clapper #FFF1B8 (neon); about 30 parts. | A bell rings under its little roof | Rings before it vanishes | Walks the roots of the great tree ringing its bell, and every creature nearby stops to listen. |

Names: original; none uses a protected name (no "Living Jar", "King Slime", "Eye of Cthulhu", "Plantera",
"Torrent", "Crystalian", "Tree Sentinel"). "Mimic Crate", "Will-o'-Wisp", "Crowned Slime", "Clockwork
Centipede" and "Sentinel" are generic words. Shieldhorn is not "Drillhorn" (Amber) by sound or look.

## 3. Families and new building blocks

Four new body plans (25 → 29) and two flags on existing plans. Each new plan follows the rev 145 precedent
only where one species needs it (Glimmeye is `bat` + `eye = true`); a plan gets its own module where a
family of species shares it, so parallel batches own separate files (§8).

| Plan | New in | Species | Build (all stepped boxes and wedges) | Animation family (§7) | Default archetype |
|---|---|---|---|---|---|
| `object` (forms `jar`, `crate`, `shrine`) | B1 | Jarling, Mimic Crate, Wandering Bellshrine | A living object on stubby feet: the object's body is the head (eyes on its front face, as the blob plan does); jar: a stepped belly, neck, lip and lid cap on two feet; crate: a cube with bands and a lid hinged at the back, open a crack in front, on four legs; shrine: a stepped base on four feet, two pillars, a roof with wedge eaves, a hanging bell | slime (hops) | Vaulter |
| `golem` | B2 | Cobble Golem, Ironclad Golem, Radiant Sentinel | Upright: a stepped torso, a small head block on it, shoulder blocks, two arm bars (`Arm` rig groups) ending in big square fists near the ground (a knuckle stance), two short thick legs (`Leg`), feet | heavy | Heavy |
| `plant` (forms `seed`, `mushroom`, `bloom`) | D | Sproutling, Capling, Snapbloom | seed: a stepped seed body with two leaf wedges and root toes; mushroom: a stem body with the face under a wide stepped cap (the hat line keeps the eyes under the brim); bloom: a root-ball body on root feet, a stem neck with two leaf arms, a two-petal bud head slightly open | slime (hops) | Runner |
| `spirit` (form `wisp`) | D | Will-o'-Wisp | No legs: a stepped teardrop body standing on its tail tip (the tip touches the ground, so the model connects and rests on its floor), a flame tip on top, face on the body front | flyer (float) | Blinker |
| `serpent` + `p.centipede` | B1 | Clockwork Centipede | The crawl branch with segments on the centre line (no winding in the static pose, so every leg pair mirrors) and one leg pair per segment; the snake family's wave animates it | snake | Zigzagger |
| `blob` + slime options | A | the six slimes | The existing blob with a glass shell (Kit finish `glass`) round a darker core cube, a topper per zone; the Crowned Slime is the medium class with a crown | slime | Vaulter |

Family cues the builders keep:

- **Slimes** (6 new + the Magma Slime, Uncommon, Forge): one silhouette (the blob), told apart by the shell
  colour and the topper (shell, sprig and cone, glowing mushroom, snow cap, crystals, crown). Each reads at
  phone size as "a slime of that zone".
- **Golems**: the Forge Golem Pup (Rare, `quad`, on all fours) is the young one. Grown golems stand upright
  (`golem`): Cobble Golem (Common, stone, glowing seams), Ironclad Golem (Legendary, iron, furnace belly)
  and the Scar's Radiant Sentinel (Epic, pale stone and gold, chest core). Shared cues: a glowing core or
  seams, square fists, a small head on a big body. The Pup keeps its recipe.
- **Hallow look (infected)**: one shared crystal piece (`PetParts/Hallow.luau`, batch C): a square base
  block plus a wedge tip, pale gold #FFF1C8 to #FFE7A0 with a neon tip on the larger ones, always mirrored
  in pairs or on the centre line, plus thin gold vein bars. Five infected species echo a Birch original
  (Giltbun - Mossbun, Glintfox - Fernfox, Prismquill - Barkquill, Gildhorn Stag - Silverbirch Stag,
  Lumenbark Bear - Elderbark Bear) and must read as related but never as a recolour: a cream and gold
  palette instead of the woodland one, and crystals that change the silhouette (ear tips, tail brush,
  quills, antlers, a sapling). The Gilded Slime, Shardling, Shieldhorn and Radiant Sentinel carry the same
  crystals. Never cracked, sick or creepy: crystals grow like gems, eyes stay clear and friendly.
- **Shieldhorn** (the horned armoured beast): large class (4.6 studs, not huge), Legendary (the Sentinel is
  the Epic; the Scar had one Legendary). A low, wide quadruped with plates, a rounded shield frill and three
  short horns, cute-tough: big eyes, a short snout, a little plated tail. Mood references only: no face,
  saddle, silhouette or colour scheme of the reference characters.
- **Spirits and living objects** answer the owner's gap 1 ("almost all pets are real animals"): 4 living
  objects or constructs, 1 spirit, 3 plants, 6 slimes.

## 4. Where the new Scar species live (coordination with rev 147)

Assumptions (stated because rev 147 is not written yet; the rev 147 agent or the coordinator confirms):

- A1. The zone keeps the id `sanctum`; "Radiant Scar" is its display name (rev 147).
- A2. The inner part is part of the same zone (one unlock price, income base 10M, the same tier mix and
  class weights) and holds ice blocks of its own; it opens per player at 75 % of the Overworld species
  (owner; spec rev 154: 70 %). The species roll of a block knows which part the block stands in.
- A3. The 75 % gate counts against the Overworld species that can spawn outside the inner part, computed
  from the catalogue (never a hard-coded number): 148 after rev 148, so 111 species (121 × 0.75 = 91 before).
  Counting the 4 inner-only species too would ask for 114 of 152 with 4 of them unreachable before the gate.
  Spec rev 154 (owner 2026-12-08: "Знизити до 70 %"): the gate is 70 %, so 104 of 148 (106 of 152 if the
  inner-only species counted).
- A4. Lore: the crater (outer part) is where the light broke through and the woodland is turning; the tree
  (inner part) is where it is strongest.

So:

| Part | New species there | Why |
|---|---|---|
| Both parts | Gilded Slime, Giltbun, Shardling, Glintfox, Lantern Watchcat, Prismquill, Shieldhorn | The turning woodland and its low tiers: every part needs Commons to Rares; the Shieldhorn grazes the crater rim |
| Inner part only (`area = "inner"`) | Radiant Sentinel (Epic), Gildhorn Stag (Epic), Lumenbark Bear (Mythic), Wandering Bellshrine (Divine) | The tree's guardian and the fully turned creatures under it: a reason to enter the inner part, never a gate on the outer part's tiers |

The temple roster (rev 137's divine beasts) spawns in both parts, as now (owner: keep them as the zone's
"divine beasts"). Every tier keeps species without conditions (ZON-04-AC1), so no tier empties in the outer
part.

## 5. New rules

### 5.1 R25: the `area` condition

- `Config/Pets` `Conditions` gains `area: string?`; the only value is `"inner"` (the Radiant Scar's inner
  part, rev 147). `Logic/SpeciesConditions.Context` gains `area` (`""` everywhere else). `holds` fails an
  `area` species unless `ctx.area` equals it; the replacement rule (same tier the class may hold, else the
  nearest tier) is unchanged.
- The server rolls a block in the inner part with `area = "inner"`: the part is chosen before the roll
  (rev 147's split of the zone's block slots), the roll gets the context, the placement keeps the block in
  that part. Every other roll path that applies conditions passes `""` (outer blocks, comets that land
  outside the inner part, Core Ice), so an inner species never comes from them. QA blocks waive conditions
  as today.
- Embers waive time and weather, not area: `AlbumLogic.emberPool` leaves out `area` species until the player
  has the inner part unlocked (rev 147's per-player flag); with it, an Ember of an inner species spawns its
  block in the inner part's entry band.
- Bestiary: the "when" line (R25; L2 for unfound) reads "Inner part only" until rev 147 names the part
  ("<name> only" after that). The chance line stays the zone table's row (as for night species).
- Trading is unchanged: an inner species can be traded to a player without the inner part.
- Until F2 wires the context (after rev 147's inner part exists), `ctx.area` is always `""`, so the four
  inner species do not spawn at all; batch 0 already excludes them from Embers.

### 5.2 R27: the `mimic` twist (Mimic Crate)

Shelved by spec rev 159 with its species (BST-07 blocked); the numbers stay in `Config/Archetypes.TWISTS.mimic`
for its return.

A server steering state like Dig and Slide, read from `Config/Archetypes.TWISTS.mimic`; every interval is
divided by the zone's trick rate (Forge 1.1). The chase never shows hidden information: everything a
client receives is on screen for everyone.

| Key | Value | Meaning |
|---|---|---|
| every | 7 | s between mimic acts at most |
| near | 10 | owner within this many studs starts one |
| decoys | 2 | decoy crates |
| spreadMin, spreadMax | 3.5, 6 | decoy distance from the pet, studs |
| pose | 0.35 | s: the pet stops and shuts its lid; the decoys pop up from the floor with a sawdust puff |
| swaps, swapFor | 2, 0.45 | the three crates swap places in pairs, each slide 0.45 s |
| hide | 4 | s at most standing still as three crates |
| tellEvery, tellFor | 1.0, 0.2 | the real crate's lid lifts 0.15 studs with two eye glints (Reduced Motion: the glint only) |
| find, findFor | 3, 0.25 | the owner's root within 3 studs (horizontal) of a crate for 0.25 s picks it |
| daze, dazeMult | 1.2, 0.5 | a found mimic pops out dazed: 1.2 s at half speed |

- **Start:** the pet stands on walkable floor, no act is running, the owner is within `near`, and 2 decoy
  spots exist: walkable floor 3.5–6 studs from the pet, at least 3.5 studs from each other and the pet,
  inside the leash and the zone, with a 2.6-stud crate's room clear of props, blocks and players. Else no
  act this tick (the timer stays ready).
- **Clocks:** from `pose` to the pop the ring and the re-freeze clocks pause (as a Blinker's wait or a
  Digger underground). Decoys are visual only (no collision, no query).
- **Find:** the server checks the owner's root against each crate on its tick. The real crate: it pops out
  dazed and the ring resumes. A decoy: it bursts in a harmless puff and is gone; the hide goes on. After
  `hide` s the real crate pops out at full speed and the remaining decoys puff away.
- **Replication:** the act carries the crate spots as an unordered list, the swap pairs and each tell as it
  happens; the pet's own position is not sent while it hides (its crate is one of the spots). A watcher can
  track the real crate from where the pet stood, as an attentive player can; nothing else tells it apart.
- **Only the owner** picks a crate (only the owner catches); other players see the crates.
- **Gate:** `catch_sim --twist mimic` (F1) with a bot that picks the real crate first 2 times in 3: every
  chase caught, no stuck runner, the Epic catch time within 20 % of the Runner's Epic median.

### 5.3 Animation families and twists in the spec

- §7 "Plans to families" gains: object slime, golem heavy, plant slime, spirit flyer (a legless floater: the
  flyer's bob; R28's 1.6-stud limit holds). Rule (2) already makes the Honey Queen a flyer.
- `Config/Archetypes.BY_PLAN`: object `jumper`, golem `heavy`, plant `runner`, spirit `phantom`;
  `BY_SPECIES` holds the per-species choices of the table where they differ from the plan's.
- `TWIST_BY_SPECIES`: `frost_slime = "slide"`, `mimic_crate = "mimic"`.

### 5.4 Bestiary numbering and screen

- New species are appended: #122–#152 in zone order, then rarity, then catalogue order (the rule of #1–#120),
  after rev 145's Glimmeye #121. Existing numbers never change; saves hold species ids, so nothing migrates.
  If rev 145 were dropped before release, #121 would shift down by one (numbers must stay dense).
- The list stays in number order. A list grouped by zone would show an unfound entry's zone at research
  level 0, which rev 81 forbids (its zone is an L1 reveal), so the new entries sit together at the end.
- No paging is needed: the list is already virtualised (rows are plain frames, at most 11 live icons,
  `AlbumLogic.TOTAL` drives it); "152 / 152 found" fits the header's 170 px count; 152 rows of 64 px scroll.

## 6. Economy

### 6.1 Tier odds are unchanged

Species are equally likely inside a tier among those the block class may hold (rev 38). No zone gains a tier
(the `mix` entries that were 0 stay 0), and no size-class fallback moves: each new species joins a tier that
already has a species of its size class or smaller (Birch Epic medium badger + medium queen, owner 2026-12-08; Forge
Legendary medium ram; Forge Mythic large bull; Grotto Mythic large basilisk; Polar Legendary medium cub;
Scar Legendary large crane, Epic medium lion pup, Mythic large tapir; Divine has no Small-to-Large class
weight). So every class's rarity odds per zone, every income and every price stay as they are. What
changes: each species' share inside its tier, the talents and skills a catch brings (G1–G5 through the
pet meta), and how fast zone pages fill.

### 6.2 Per-species chance and time to fill a zone

`lune run tools/sim/bestiary_sim.luau --add docs/notes/BESTIARY-148.json --compare` (Poissonized coupon
collector on the Bestiary's own odds, night 1/3 of the time, Aurora Night 10 % of nights; hours = blocks ÷
the free profile's catches per hour in that zone from economy_sim; no Embers, no rests, so long tails are
upper bounds).

| Zone | Species | Lowest / highest chance of a new block | 10 found | Every C–E | Every species (median) |
|---|---|---|---|---|---|
| Birch | 15 → 17 | 0.074 % / 14.1 → 11.4 % | 13 → 11 min | 2.2 → 4.0 h | 9.2 → 10.0 h |
| Amber | 15 → 17 | 0.091 % / 14.5 % | 20 → 18 min | 1.7 → 2.0 h | 11.8 → 11.8 h |
| Coral | 15 → 17 | 0.091 % / 14.5 → 11.6 % | 22 → 13 min | 2.2 → 2.2 h | 15.3 → 15.3 h |
| Pine | 15 → 17 | 0.106 % / 45.2 → 24.2 % | 28 → 17 min | 3.4 → 3.5 h | 10.6 → 10.6 h |
| Forge | 15 → 19 | 0.032 → 0.030 % / 29.0 → 19.4 % | 24 → 13 min | 33 min → 1.0 h | 16.5 → 24.4 h |
| Grotto | 15 → 20 | 0.011 % / 29.0 → 19.4 % | 56 → 16 min | 50 min → 2.4 h | 27.6 → 31.5 h |
| Polar | 15 → 19 | 0.0004 % / 58.1 → 29.0 % | 8.0 → 1.4 h | 25 → 25 min | 691 → 691 h |
| Scar, outer part | 15 → 26 (22 spawn there) | 0.0007 % / 58.1 → 19.4 % | 28.7 h → 11 min | 8 → 13 min | 794 → 794 h |
| Scar, inner part | 15 → 26 | 0.0005 % / 19.4 % | 10 min | 57 min | 1,232 h |

("Before" for Grotto is main's 15, without Glimmeye.) Readings:

- No single species dominates a tier any more: Pine's day Commons (the Striped Skunk took 45 % of Pine's
  blocks by day), Polar's and the Scar's one-species low tiers (58 %).
- The full page is slower only where a rare tier gained a species: Forge (+1 Legendary, +1 Mythic) and
  Grotto (+1 Mythic, two more Epics incl. the night Glimmeye); the Scar's inner part (+1 Divine, inner
  only). Birch: 9.2 → 10.0 h with the Honey Queen an Epic (owner 2026-12-08; as a second Legendary it was
  9 → 31 h), and every Birch Common-to-Epic 2.2 → 4.0 h (a third Epic shares the Epic draw). Embers (each zone's
  10-found one, the Scar's achievement one, the global milestones) cut these tails; the Bestiary research
  levels show the chances.
- The early milestones come sooner: 10 found in Polar 8.0 → 1.4 h and in the Scar 28.7 h → 11 min.

### 6.3 Zone milestones (Bestiary income bonus): not in economy_sim

The Bestiary pays +2 / +3 / +5 % income at 5 / 10 / 15 found per zone (they add up; Coins and an Ember at 10).
`economy_sim` does not model them ("Not modelled: ... Bestiary milestones"), so its G1 windows are set
without them. bestiary_sim estimates them within the free profile's time in each zone (its catches there):

| Zone | P(10 found) before → after | P(15 found) before → after | Expected bonus before → after |
|---|---|---|---|
| Birch | 0.01 → 0.03 | 0 → 0 | +1.7 → +1.8 % |
| Amber | 0.09 → 0.13 | 0 → 0 | +2.2 → +2.3 % |
| Coral | 0.36 → 0.82 | 0 → 0 | +3.1 → +4.5 % |
| Pine | 0.64 → 0.93 | 0 → 0 | +3.9 → +4.8 % |
| Forge | 0.94 → 1.00 | 0 → 0.03 | +4.8 → +5.2 % |
| Grotto | 0.90 → 1.00 | 0 → 0.39 | +4.7 → +6.9 % |
| Polar | 0.14 → 0.96 | 0 → 0.01 | +2.4 → +4.9 % |
| Scar (outer) | 0.07 → 1.00 | 0 → 0.60 | +2.2 → +8.0 % |
| **All zones** | | | **+25.0 → +38.4 %** |

- By the Polar unlock the expected bonus rises from +20.4 to +25.5 % (×1.042 income), by the Scar unlock from
  +22.8 to +30.4 % (×1.062). That moves the modelled zone 7 and zone 8 unlocks a few per cent earlier
  (estimate: zone 7 ≈ −2 %, zone 8 ≈ −3 to −5 %), inside their §1 windows (zone 7 4.18 h in 3.6–5.0 h;
  zone 8 8.44 h in 7.0–9.5 h on the model without milestones).
- The bigger finding is older than rev 148: the live game already pays about +20 % income from these
  milestones by the Polar unlock, which the model leaves out. Follow-up (economy owner, not this revision):
  model the zone milestones in economy_sim so G1 sees them.
- The ids stay `zone5/10/15:<zone>` with the same thresholds (no migration). 15 found no longer means a
  complete zone page; nothing in the game says it does (the Bestiary header shows "next milestone").

### 6.4 economy_sim before and after (G1–G5)

`node tools/sim/economy_sim.mjs --check` on this branch (main + integration 10, 120 species) and on a
scratch copy with the 32 species (31 + Glimmeye) registered with their rarities, sizes, talents and skills
(`build/b148/make-after.mjs`, not committed), 200 runs per profile:

| Gate / measure | Before (120) | After (152) | Window / limit |
|---|---|---|---|
| `--check` | PASSED | PASSED | |
| G1 free windows (rev 55 on) | 10/10 | 10/10 | |
| zone 2 / 3 / 4 | 5.1 / 15.4 / 33.4 min | 5.1 / 15.4 / 33.4 min | 4–6 / 12–17 / 27–38 min |
| zone 5 Forge | 66.6 min | 66.9 min | 55–80 min |
| zone 6 Grotto | 2.20 h | 2.23 h | 1.80–2.60 h |
| zone 7 Polar | 4.18 h | 4.26 h | 3.60–5.00 h |
| zone 8 Radiant Scar | 8.44 h | 8.84 h | 7.00–9.50 h |
| zone 8, follow slots not bought (informational) | 8.68 h | 9.15 h | |
| first Epic (median / P90) | 13.3 / 62.4 min | 13.3 / 63.3 min | |
| first Legendary-or-rarer (median / P90) | 7.08 / 16.30 h | 6.37 / 15.84 h | |
| first Legendary-or-rarer, comets on | 5.33 h | 4.83 h | |
| crowds, first Legendary-or-rarer: 1 / 8 / 16 players | 6.95 h / 7.79 h / never (29.8 % within 8 h) | 7.19 h / 8.00 h / never (30.2 %) | no gate |
| G2 Daily worst session | 0.786 | 0.811 | ≤ 0.83 |
| G3 Field Notes over limit | none | none | |
| G4 ×24 stress: wallet / kept playing / collector | 5.47e15 / 5.70e15 / 3.44e15 | 5.47e15 / 5.36e15 / 3.32e15 | clamp 9.01e15 |
| G5 Birch Legendary ★1 Income talent at 8 h | +28.0M/s (200/200 rise) | +21.2M/s (200/200 rise) | rises |
| free peak wallet | 9.29e13 | 7.32e13 | ≤ 1e15 |
| catalogue read by the sim | 58 Epic+ (45 talents, 13 skill species) | 71 Epic+ (56 talents, 15 skill species) | |
| species found by 20 h (median) | 60 of 120 | 79 of 152 | |
| runs that ever followed Hearth / Sure-foot / Steady | 159 / 130 / 133 | 113 / 141 / 124 | |

Readings:

- Tier odds are the same (column (e), the model without the pet meta, is identical: zone 8 at 8.31 h in
  both), so every shift comes from the pet meta. The model keeps a pet on show while its talent counts;
  with 13 more Epic-or-rarer species (11 talents, 2 skills; Glimmeye included) it keeps one more on show at 8 h (6 of 10 pens, was 5) and gains a Catch
  Coins talent (+8 % at 4 h, the Mimic Crate), so the best earners hold fewer pens: zone 8 is 0.40 h later
  (+4.7 %), still inside its window. The Hearth skill (Flare Fennec, Forge) is followed in fewer runs
  because two more Forge Epic-to-Mythic species dilute it.
- The 6.3 milestone estimate pulls the other way (−3 to −5 % at zone 8); together they roughly cancel. Both
  are inside the window; nothing is retuned.
- The first Legendary-or-rarer catch moves with the random draws (tier odds are unchanged); the 0.7 h
  difference is within run noise (the crowd medians move the other way).
- G2 moves 0.786 → 0.811 (Daily rewards are fixed; the run mix changed); still under 0.83, the closest
  gate to its limit. The economy owner re-checks it in batch 0 with the real catalogue.

### 6.5 Rarity income

Unchanged table (rev 136): income/s = zone base × rarity × 2.5^(★−1) × Spark; each new species' ★1 Spark C
income is in §2. No new income rule, source or sink.

## 7. Knock-ons (owner of each in §8)

| Area | Today | Change |
|---|---|---|
| `Config/Pets` | 120 + 1 | 31 species in per-batch blocks (§8), SIZED, NUMBERED #122–#152, DEX, CONDITIONS (`will_o_wisp` night; four `area = "inner"`); the `Conditions` type gains `area` |
| `Config/Biomes` `mix`, `EconomyData.json` `zones[].mix` | counts per tier | the new counts (only `> 0` is read; no tier changes); a Catalog.spec check that `mix` equals the catalogue's counts |
| `Config/Talents`, `Config/Abilities` | 45 talents (+ Glimmeye 46), 7 skills | +10 talents (collector, coins, capacity, mastery, catch, income, cooling, emergency, thaw, heat), Sure-foot + Mist Steed, Steady + Radiant Sentinel; kind counts in the comments |
| `Config/Archetypes` | 2 twists | `TWISTS.mimic` (5.2), TWIST_BY_SPECIES +2, BY_SPECIES for the table's choices, BY_PLAN for the 4 new plans |
| `Logic/SpeciesConditions`, `Logic/AlbumLogic` | time, weather | `area` (5.1); `emberPool` leaves out area species until the inner unlock; `whenText` "Inner part only" |
| `Logic/PetAnim` `PLAN_FAMILY` | 25 plans | + object slime, golem heavy, plant slime, spirit flyer |
| Achievements | `pine.nightAll` "Find all 4 night species" | "Find all 5 night species", + `will_o_wisp` (Pine's night species); done achievements stay done (`design/ACHIEVEMENTS.md`) |
| Album milestones | global at 30 / 60 / 90 / 120 found | + `found140` (1 Ember, reversible); zone 5 / 10 / 15 unchanged (6.3) |
| Titles | Naturalist 10 / 40 / 80; Album Keeper 1 / 4 / 8 zones complete; Sunkeeper | unchanged rules; a complete zone now needs 17–26 species; earned titles stay (TitleLogic: a title earned once stays earned). Sun Gate rays (R34) light per complete zone and dim for players whose zone gains species; rev 147 decides the Gate's fate |
| Zone achievements `<zone>.found12` | 12 of 15 | unchanged (easier: 12 of 17–26) |
| Field Notes (36 Coins ids, G3) | | unchanged: none counts species totals |
| Huddles | 18 | none required; optional proposals in §9 |
| Tests pinning 120 | Catalog (120, 15 per zone, tier totals), Album (TOTAL, list, #1–120 pins, NUMBERED[120]), Arc01, IceSilhouette, PetAnim (two), PetAnimAudit, PetBuilder (#counts 120, #PLANS 25) | Catalog.spec pins the new numbers (152; 17/17/17/17/19/20/19/26; 30/26/25/22/18/14/8/5/4); Album.spec appends the #121–#152 pins; the other files read `#Pets.NUMBERED`; `#PLANS` becomes "every plan has a family and a default archetype" |
| `tools/sim/petmeta_catalog.mjs` | throws unless 120 | reads the count from `Pets.NUMBERED` |
| Bestiary screen | "N / 120" | data-driven already; check the header and scrolling at 152 in the Studio batch |
| Pet gallery | `tools/pet-audit/run.mjs --steps export,gallery`, `tools/studio/pet-gallery.luau` | both read the catalogue: 152 species, 51 rows in the Studio gallery; no code change |
| `docs/PETBUILDER.md` | 25 plans | the 4 plans, the flags and the Hallow kit |
| GAME_SPEC | §3 Biomes "8 × 15 = 120" | rev 148 note, §3 table and totals, R25, R27, R33, §4 Bestiary, §7 families (this revision) |

## 8. Implementation breakdown

Integration branch `feat/bestiary-148`, cut from the integration branch that holds rev 145 and the rev 147
spec. Batch 0 first, alone; then waves of at most 5 agents (owner rule); one feature per agent. Every batch
branches from `feat/bestiary-148` after batch 0 and merges back into it; nothing reaches main before every
batch, the audits and the Studio batch pass.

### File ownership

| Batch | Feature | Species | Owns (writes) | Reads |
|---|---|---|---|---|
| 0 | BST-00 | all 31 registered with placeholders | `Config/Pets` structure: one block per batch ("-- rev 148 batch A: slimes" ...) at the end of the species list, each species placed with `biome()` and `S()` on an existing plan; SIZED, NUMBERED, DEX, CONDITIONS; `Config/Talents`, `Config/Abilities`, `Config/Archetypes` (BY_SPECIES, BY_PLAN, TWISTS.mimic numbers, TWIST_BY_SPECIES), `Config/Biomes` + `EconomyData.json` mix, `Config/Economy` ALBUM_GLOBAL, `Logic/SpeciesConditions` (area), `Logic/AlbumLogic` (emberPool, whenText), `Logic/PetAnim` PLAN_FAMILY, `Config/Achievements` + `design/ACHIEVEMENTS.md` (pine.nightAll), the empty plan and fx modules and their loaders in `PetParts/Plans.luau` and `PetParts/Fx.luau`, every count pin, `tools/sim/petmeta_catalog.mjs`, `docs/CATALOG.md` (regenerated by its test) | |
| A | BST-01 | tidepool_slime, sap_slime, glowcap_slime, crowned_slime, frost_slime, gilded_slime | Pets block A (recipes only), `PetParts/FxSlime.luau`, `Plans.blob` | Hallow look spec (builds its 3 small crystals itself, same shape) |
| B1 | BST-02 | jarling, mimic_crate (model), clockwork_centipede, wandering_bellshrine | Pets block B1, `PetParts/PlansObject.luau`, `PetParts/FxConstruct.luau`, `Plans.serpent` (centipede branch only) | |
| C | BST-03 | giltbun, glintfox, prismquill, gildhorn_stag, lumenbark_bear | Pets block C, `PetParts/Hallow.luau` (crystal and vein helpers), `PetParts/FxHallow.luau` | |
| D | BST-05 | sproutling, will_o_wisp, capling, snapbloom, mist_steed | Pets block D, `PetParts/PlansPlant.luau`, `PetParts/PlansSpirit.luau`, `PetParts/FxSpirit.luau` | |
| E | BST-06 | honey_queen, glowball_scarab, glowlure_angler, drift_pika, orrery_beetle, lantern_watchcat | Pets block E, `PetParts/FxCritter.luau`, `Plans.insect` (bee body if needed) | |
| B2 | BST-04 | cobble_golem, ironclad_golem, shardling, radiant_sentinel, shieldhorn | Pets block B2, `PetParts/PlansGolem.luau`, `PetParts/FxGolem.luau` | `PetParts/Hallow.luau` (C) |
| F1 | BST-07 | (mimic twist) | `Logic/CatchLogic` (mimic act), `Systems/Catch`, the runner drawing controller, `Shared/MimicCrateProp.luau` (one crate model for the hiding pet and the decoys), `tests/Mimic.spec.luau`, `tools/sim/catch_sim.luau` (`--twist mimic`) | `Config/Archetypes` TWISTS.mimic |
| F2 | BST-08 | (inner-part species) | `Systems/Ice` (part before the roll), comets' roll context, the Ember spawn in the inner part, `tests/Conditions.spec.luau` additions | rev 147's inner-part module and unlock flag |

Rules: a batch edits only its own Pets block (recipe fields `plan`, `c`, `p`, `fx`; not the name, rarity,
size, number, text, talents or conditions, which batch 0 owns; a size class that must change after the
audit goes back to the coordinator). New fx ids live in the batch's own Fx module; the loader refuses a
duplicate id, so two batches never define one id. Shared Kit primitives are not edited; a batch that needs
one adds a local helper in its own module (or asks the coordinator to add it to `Kit` in batch 0's branch).

### Order and dependencies

1. Rev 145 merged (Glimmeye #121) and the rev 147 spec merged.
2. Batch 0 (BST-00), alone: registration, data, rules, pins; placeholders are existing plans and fx, so
   every spec passes; `economy_sim --check`, `bestiary_sim`, `rbx-check`, the Lune specs.
3. Wave 1 (5 agents): A, B1, C, D, E.
4. Wave 2: B2 (after C's Hallow kit), F1 (after batch 0; independent of the art).
5. Wave 3: F2 after rev 147's inner part is built.
6. Studio batch (owner rule: one session per batch of merges): gallery shots of all 31, the Bestiary at 152,
   a mimic chase in the Forge, a night wisp, the inner-part spawns; then the merge to the main integration.

### Each art batch

1. Build the recipes and plan/fx modules; `node tools/rbx-check.mjs`; the Lune specs
   (`lune run tools/sim/run_specs.luau`, PetBuilder, PetAnim, PetAnimAudit, symmetry, z-fight, eye test).
2. Visual audit (offline): `node tools/pet-audit/run.mjs --out C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/b148-<batch> --ids <ids>`
   (export, render, compose: four views per species plus the card view) and a family lineup with
   `--ids` adding the relatives (slimes + magma_slime + puff_blowfish; golems + forge_golem_pup; infected +
   their Birch originals; critters + their zone's look-alikes).
3. A short-lived visual-review subagent (opus, high) judges every view and returns per species: cute or not,
   anything broken (floating, crossing, sunk, eyes hidden, asymmetric), reads as its brief at card size and
   at phone scale (60–80 px), distinct from its family. At most 3 fix rounds; the result and image paths go
   in `docs/notes/BESTIARY-148-<batch>.md`.
4. Regenerate the gallery: `node tools/pet-audit/run.mjs --out C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery-work --steps export,gallery`.
5. Merge into `feat/bestiary-148`; Studio checks wait for the Studio batch.

## 9. Open owner questions

1. The Crowned Slime lives in the Grotto (slimes' cave court; a Mythic tier without a fallback change). Or
   the Radiant Scar (a gold crown fits the light) or Coral (Coral has one Mythic, a huge one: a medium
   Mythic there would give Coral's Large blocks a 0.2 % Mythic draw, a small economy change).
2. Shieldhorn rarity: Legendary (proposed; the Sentinel is the Epic, the Scar had one Legendary). Mythic is
   the alternative.
3. Inner-part-only species (Sentinel, Gildhorn Stag, Lumenbark Bear, Bellshrine): a reason to enter the inner
   part. Fine, or should every Scar species spawn in both parts?
4. The 75 % gate (rev 147): count against the species that can spawn outside the inner part (111 of 148) as
   proposed, or against all Overworld species (114 of 152)?
5. The Honey Queen as a second Birch Legendary makes a complete Birch page about 3 × slower (9 → 31 h of Birch
   farming without Embers). Keep (as approved), or make it Epic?
6. Extra species beyond the approved list, to fill thin tiers and keep zones even (reversible): Tidepool
   Slime and Glowlure Angler (Coral had no new species), Capling (Grotto Uncommon), Drift Pika and Orrery
   Beetle (Polar Uncommon and Rare). Keep or cut?
7. Optional huddles for the new families (each needs an economy_sim re-run when built): Slime Court (Crowned
   Slime, Magma Slime, Glowcap Slime), Golem Works (Forge Golem Pup, Cobble Golem, Ironclad Golem), Turned
   Woods (Giltbun, Glintfox, Prismquill).
8. A global album milestone at 140 found (1 Ember) as the next step after 120. Keep?

**Owner answers (2026-12-08, `design/owner-input/2026-12-08-bestiary-expansion.md` on main):** 1 the Crowned
Slime stays in the Grotto (coordinator default); 2 the Shieldhorn is Legendary; 3 the four inner-only species
stay inner-only; 4 the 75 % counts without them (111 of 148; spec rev 154: 70 %, 104 of 148); 5 **the Honey Queen is Epic** ("Birch stays
reachable"; §1, §2, §6 and the JSON updated); 6 the five extras stay; 7 no huddles in this wave; 8 the 140-found
milestone stays (1 Ember, coordinator default).

## BST-00 as built (batch 0, branch `feat/bst-00-register`)

- **Registration.** `Config/Pets` holds 152 species; #1-#121 unchanged, #122-#152 appended in the JSON's
  order. Per zone 17/17/17/17/19/20/19/26; per tier 30/26/25/23/17/14/8/5/4 (Honey Queen Epic; the plan's
  AC1 text still says 22/18, the spec revision that wrote it predates the answer). The 31 species sit in six
  blocks at the end of the species list (`-- rev 148 batch A: slimes (BST-01)`, B1, B2, C, D, E), each a
  placeholder on an existing plan and existing fx, always the JSON `placeholder` plan. The Clockwork
  Centipede is a straight serpent with antennae only: ring bands are not mirrored on the straight serpent
  (symmetry), and the curled form gives its Core block a face taller than the Forge seam metric (SeamLayout).
- **Plan and fx modules.** Empty `PetParts/PlansObject`, `PlansGolem`, `PlansPlant`, `PlansSpirit` and
  `FxSlime`, `FxConstruct`, `FxGolem`, `FxHallow`, `FxSpirit`, `FxCritter`; `Plans.luau` and `Fx.luau` load
  them and refuse a plan or fx id defined twice. `Kit.PlanFn` and `Kit.FxHandler` are the module types.
  `PetAnim.PLAN_FAMILY` and `Archetypes.BY_PLAN` already map the four new plans.
- **Chase.** `Archetypes.BY_SPECIES` names all 31 (so the archetype does not change when a batch moves a
  species to its target plan); `TWISTS.mimic` holds the §5.2 numbers; `frost_slime` slides; `mimic_crate`
  carries the `mimic` twist, which CatchLogic does not act on until BST-07 (the crate runs as a Runner).
- **R25 area.** `Conditions.area` (only `"inner"`, `Pets.AREAS` maps it to `sanctum` and the config
  asserts it); `SpeciesConditions.context(now, epoch, weather, area?)` carries `area` (`""` unless given;
  `live()` passes none), `holds` fails an area species unless the context names its area,
  `SpeciesConditions.areaOf`. Every roll path still passes `""`, so the four inner species never spawn
  until BST-08. `AlbumLogic.emberPool/emberPick(..., areas?)` leave them out unless `areas.inner` is set;
  `emberFor` and `freeCompleted` read `profile.areas`. `Systems/Album` is unchanged: the `areas` profile
  field arrives with SCAR-04 and BST-08 passes it to `emberPick` and places the Ember block in the entry
  band. When-line "Heartwood only" and chance line "in the Heartwood" (rev 147's R46 wording; §5.1's "Inner
  part only" was the placeholder).
- **Bonuses, milestones, achievements.** Ten talents and two skills as §2 (tool kinds now 16);
  `ALBUM_GLOBAL` 30/60/90/120/140; `pine.nightAll` lists five species ("Find all 5 night species"); a saved
  tier stays done.
- **Pins.** Catalog.spec (152, zone counts, tier totals, the mix check, twelve conditioned species), Album.spec
  (#122-#152 pinned from the JSON, order, Ember area rule, the when-line, found140), Conditions.spec (area),
  Arc01.spec (archetypes on any plan, twists, mimic numbers), Achievements.spec (nightAll, titles stay),
  PetMeta, Ovh03, PetBuilder (no plan count pin: every plan has a family and an archetype), and every other
  `121` reads `#Pets.NUMBERED`. `tools/sim/petmeta_catalog.mjs` reads the count from `Pets.NUMBERED`;
  `bestiary_sim` runs its data checks on the plain catalogue too; `overworld_sim` reads `area` conditions
  and leaves the inner-only species out of the Overworld; `economy_model.test.mjs` pins the new counts.
- **Sims on the branch.** `bestiary_sim`: the catalogue table equals the `--add` table of the JSON on the
  base commit line for line; Data checks OK. `economy_sim --check` PASSED (base = integration-10 with 121
  species → branch):

| Measure | Base (121) | Branch (152, Honey Queen Epic) | Window |
|---|---|---|---|
| zone 2 / 3 / 4 | 5.1 / 15.4 / 33.4 min | 5.1 / 15.4 / 33.4 min | 4–6 / 12–17 / 27–38 min |
| zone 5 / 6 / 7 | 66.6 min / 2.20 h / 4.19 h | 67.2 min / 2.23 h / 4.26 h | 55–80 min / 1.80–2.60 h / 3.60–5.00 h |
| zone 8 (follow slots not bought) | 8.50 h (8.85 h) | 8.84 h (9.23 h) | 7.00–9.50 h |
| first Epic, median / P90 | 13.3 / 62.4 min | 13.3 / 63.3 min | |
| first Legendary-or-rarer, median / P90 (comets on) | 7.08 / 16.67 h (5.23 h) | 6.31 / 15.84 h (4.68 h) | |
| G2 Daily worst session | 0.786 | 0.811 | ≤ 0.83 |
| G4 ×24: wallet / kept playing / collector | 5.46e15 / 5.70e15 / 2.07e15 | 5.47e15 / 5.32e15 / 3.32e15 | 9.01e15 |
| G5 Birch Legendary ★1 Income talent at 8 h | +25.6M/s | +21.1M/s | rises |
| free peak wallet | 6.34e13 | 1.11e14 | ≤ 1e15 |
| runs that followed Hearth / Sure-foot / Steady | 159 / 130 / 133 | 115 / 140 / 125 | |

  The branch matches §6.4's "after" (the Honey Queen as Epic or Legendary moves no gate: zone 8 8.84 h in
  both). `overworld_sim` (75 % of the 148 Overworld species, collector): 17.8 h alone (P90 25.8 h), 13.8 h
  with 8 others.

## BST-03 as built (batch C, branch `feat/bst-03-infected`)

Offline only (no Studio). The review record, verdicts and image paths: `BESTIARY-148-C.md`. After the three
allowed review rounds **Giltbun and Gildhorn Stag pass; Glintfox, Prismquill and Lumenbark Bear fail** (cute and
unbroken, but not yet distinct enough from their originals at card size). The coordinator approved a fourth
round (branch `fix/bst-03-infected-r4`, at most two more rounds): the three reworked as described below, the
Gilded Slime moved onto Hallow's crystal; its blind review is still pending (see `BESTIARY-148-C.md`).

- **Recipes** (`Config/Pets` block C; name, rarity, size, number, text, talents, conditions and area stay
  BST-00's). Palettes (body, secondary, accent) and fx:
  - Giltbun: sitter `#EDE3CF / #FFF8EA / #D9A441`, long ears, fluffy tail; `crystal_ear_tips` (each ear tip a V
    of two tapering blades, the tall one glowing, and a three-crystal cluster on the crown where the Mossbun's
    tuft grows), `gold_veins_ears` (a gold vein up each inner ear bending to the blade), `crystal_tail_tip`.
    37 parts.
  - Glintfox (round 4): quad `#C8693A / #F4E6CC / #3A2A20`, `ears = "huge"`, `tail = "none"` (its own tail);
    `crystal_tail` (a short russet fur root held out behind and a fan of three blades in the tail's upright
    plane, about twice the fur's width: a long gold one along the tail, a deeper gold one under it, a short
    glowing one over it; held low, so the head hides it from the front), `crystal_ruff` (a fan of three thorns
    on each cheek sweeping out and back, short pale, long gold and glowing at the eye line: the fox's cheek fluff),
    `gold_veins_legs` (gold cuffs at the paws). 37 parts. The round-3 `forehead_gem` is gone (it read as a bar
    from the front and a coin from the side; its handler is removed).
  - Prismquill (round 4): quad `#A47A4E / #F6E9D0 / #3A2A1C`, `paleHead`, `hs = 0.92`; `crystal_quills` (one dark
    umber dome of coat from inside the back of the head to past the rump, as tall as and much wider than the
    head; a front crest of three forward-facing blades behind the head; middle and back rows of a fat tooth on
    the spine leaning back, the middle one glowing, between a pair of blades on the dome's upper flanks). 35
    parts.
  - Gildhorn Stag: quad `#EDE6D8 / #FFF8EC / #B8862E`; `crystal_antlers` (beams as long blades spreading wider
    than the head, two glowing thorn tines each; eyes x1.15), `crystal_pendant` (a glowing pale-gold diamond
    flush in a cream diamond on the chest), `gold_leaf_spots` (three fawn spots along each flank). 37 parts.
  - Lumenbark Bear (round 4): sitter `#DDB57A / #FFF1D6 / #4A3222` (warm honey, a cream muzzle, belly and paws),
    arms, `bw = 1.3`, `bh = 1.05`, `feet = 1.3`, `ears = "nub"` (low round bear ears), `hs = 1.0`; `lumen_sapling`
    (a bark mound sunk into the upper back, two roots gripping it, a stout gold trunk standing straight up
    close behind the head, a crown over the back of the head: five leaf crystals in two saturated golds,
    `shiny`, and three glowing tips, the top and the two outer leaves, on two branches). 36 parts. The round-3
    `lumen_shoulders` is gone (the shoulder thorns read as a tusk in the paw; its handler is removed).
- **The Hallow kit** (`PetParts/Hallow.luau`, for batch A's Gilded Slime and batch B2's golems too). Palette
  `Hallow.C`: crystal `#FFDC7A`, pale `#FFF1C8`, glow `#FFE7A0`, vein `#E8B33A`, deep `#C99A3A`, bark `#A8834E`
  (the prism a shade warmer than the brief's `#FFE7A0`: on cream coats `#FFE7A0` prisms and `#FFF6D6` neon read
  white). Pieces, all in pet space on a frame from `Hallow.frame(root, dir, out?)` (Y along `dir`, X toward
  `out`):
  - `Hallow.blade(ctx, name, at, len, w, o?)`: a tapering upright triangle (two half wedges on the axis, a
    `Kit.pair`, so a centre-line blade is exactly symmetric), seen along the frame's Z;
    `{ glow, paint, finish, depth, sink }`.
  - `Hallow.shard(ctx, name, at, len, w, o?)`: one wedge, a thorn whose slope faces the frame's +X.
  - `Hallow.crystal(ctx, name, at, len, w, o?)`: a square prism with a narrower wedge tip ("chisel" or "gable";
    `depth` makes it a blade). Thin and two-tone it reads as a sharpened pencil (round 2), so batch C no longer
    uses it; keep it stout if used.
  - `Hallow.grow(ctx, name, host, size, q, len, w, o?)`: any of the three (`form = "crystal" | "blade" |
    "shard"`) growing out of a face of a box or stepped mass at shares `q`, along the normal plus `lean`.
  - `Hallow.onFace`, `Hallow.vein` (thin raised gold bars along face points, `lift` for thin hosts),
    `Hallow.gem` (a square turned 45 degrees with an inner gem; `glowFinish = "shiny"` for one that does not
    glow), `Hallow.leaf(ctx, name, at, d, paint?, finish?)` (a cube turned 45 degrees, neon unless `finish`
    says otherwise: a crown of neon leaves washes into one white cloud, so glow only the tips).
  - Users outside batch C: the Gilded Slime (`PetParts/FxSlime`, `slime_gilded`, round 4 of BST-03) grows a
    pale-gold `Hallow.blade` and two glowing `Hallow.shard` thorns on its dome instead of its local square
    prism crystals, which read as mushrooms.
  Rules learnt in review: crystals taper from a wide root and grow in clusters of two or three of different
  sizes; one colour per crystal; veins never neon (they read as cracks); no flat gem between or level with the
  eyes (a third eye); no squares in a row on a flank (stickers or tally marks).
- **Deviations from §2.** Giltbun's veins run up the inner ears, not across the back (the back sits under the
  head and tail; branching flank veins read as letters). Glintfox's leg veins became gold paw cuffs (diagonal
  veins read as scratches) and its gem sits on the head's top (on the face it is level with the eyes). The
  Lumenbark's shoulder "lumen patches" became bark pads with crystals (a glowing diamond in bark read as a
  pocket). Part counts are above the briefs' "about" figures (33-39 of 40).
- **Checks.** `lune run tools/sim/run_specs.luau PetBuilder.spec PetAnim.spec PetAnimAudit.spec SeamLayout.spec`
  passed 50, failed 0; with `--dom Cnt02.spec IceSilhouette.spec ExhibitSize.spec` passed 16, failed 2 (the two
  known Cnt02 baseline failures), skipped 2 (baseline the same before the batch). `node tools/rbx-check.mjs`
  PASS. Pet-audit export 0 failures, 0 unmirrored parts; metrics nothing floating or hidden. Gallery regenerated
  (`pet-gallery-work`).

## BST-01 as built (batch A, the slimes, branch `feat/bst-01-slimes`)

Details, renders and per-round verdicts: `docs/notes/BESTIARY-148-A.md`.

- **Body.** `Plans.blob` gains a `p.slime` branch (the plain blob and the Magma Slime's `p.dome` are unchanged): a glass
  stepped gumdrop in `c[1]` round a darker heart cube in `c[2]` (`p.core = "glow"`: neon), a narrower glass dome, a thin
  glass puddle round the foot, big eyes and a smile on the front face; `bw` / `bh` set the outline. The dome is recorded
  as `ctx.flags.slimeTop` / `slimeTopSize` for the toppers.
- **Toppers** (`PetParts/FxSlime.luau`, ids `slime_*`): Tidepool a pink scallop and an orange starfish; Sap a stacked pine
  cone, a low pine sprig and a sap drip down each flank; Glowcap a cream-stemmed mushroom with a two-step glowing teal
  cap; Crowned a gold crown with five diamond points, a pearl, a ruby and two teal gems; Frost a stepped snow cap and a
  cluster of ice shards each side; Gilded three Hallow crystals (built locally to the §3 look: base block + wedge tip,
  glowing gold tips; since BST-03 round 4 Hallow's own blade and two glowing shards) and glowing gold flecks. Outlines differ too: Sap tall, Glowcap small, Crowned wide, Frost low and
  wide. 19-29 parts each.
- **Recipes** (block A, plan/c/p/fx only): `{ slime = true, bw, bh }` plus one `slime_*` fx each; the Gilded Slime's
  accent is the crystal base #FFF1C8 (the Hallow pale gold) instead of #FFF6D6.
- **Visual audit.** Two judged rounds (`C:/Noctivane/Sandbox/thaw-a-pet/bst-01/judge1`, `judge2`): final PASS for all six,
  low notes only (sap drip tabs in the front view, frost tufts at 64 px, gilded crystals pale at phone size, glowcap cap
  boxy). Fixed on the way: a pineapple read (sap), ears (frost), a second face on the mushroom (glowcap), stick-like veins
  (gilded). The opus/high review subagent could not be spawned (five-agent cap), so the implementing agent judged; an
  independent read belongs in the Studio batch. Gallery regenerated (`C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery`).

## BST-04 as built (batch B2, golems and the armoured Scar beasts, branch `feat/bst-04-golems`)

Offline only (no Studio). Details, renders and per-round verdicts: `docs/notes/BESTIARY-148-B2.md`. After the three
allowed review rounds **Cobble Golem, Ironclad Golem, Radiant Sentinel and Shardling pass; Shieldhorn fails** (its
ivory beak reads as a tooth and its crossed frill slabs as staggered slats; open for the next round). Round 4
(branch `feat/bst-04-shieldhorn-r4`): no beak, a stepped frill that is one flat slab per colour from the side, brow
horns from the top of the head pointing forwards; still 32 parts; awaiting its blind review.

- **`golem` plan** (`PetParts/PlansGolem.luau`, family heavy): stumpy legs, an optional waist block, a stepped torso,
  shoulder blocks, arm bars to big square fists (or open hands: a palm over two fingers), a small stepped head; frames
  in `ctx.flags.golem` for the fx (`PetParts/FxGolem.luau`). Eye size is `p.es`.
- **Recipes** (block B2; name, rarity, size, number, text, talents, conditions and area stay BST-00's): Cobble
  `#8A8580 / #5C5752 / #FF8A3A` (31 parts), Ironclad `#4A4E57 / #8C929C / #FF7A2E` (39), Shardling quad
  `#F4F0FF / #FFD86A / #FFF1C8` (23), Radiant Sentinel `#E6E1D3 / #BFB59A / #E8B33A` (37), Shieldhorn quad
  `#A0825C / #D9D2BF / #E8B33A` (32; the hide darkened from `#B89A6E` to part it from the Guardian Lion Pup).
- **Sanctum part budget** (GAME_SPEC §13, `IceSilhouette.spec`): the three Scar species were cut by 10 parts in round 3
  to bring the zone to 1,246 of 1,250; about 2 parts of headroom remain for the whole zone.

