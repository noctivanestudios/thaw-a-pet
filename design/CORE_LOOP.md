# Thaw a Pet! — Core loop, progression and world (revision 3)

Status: design approved in direction by the owner on 2026-12-03 ("орієнтуйся на це, організуй краще"). It replaces the auto-collect loop of revision 1. Numbers live in `src/shared/Config/EconomyData.json` (read by the game and by `tools/sim/economy_sim.mjs`); simulation results are in `docs/ECONOMY_SIM.md`. `GAME_SPEC.md` holds the binding rules; this document explains how the systems fit together and why.

**Positioning:** a satisfying collection simulator with a tycoon economy. Simple active play (trace a crack, catch the pet), exponential numbers, beautiful collectible pets and visible wealth (your heater, your exhibit, your rare catches).

## 1. The loop

```
see a block ─▶ thaw it ─▶ catch the pet ─▶ exhibit earns Coins ─▶ upgrade ─▶ bigger blocks, next zone
   (prize      (trace the    (it runs; you    (passive income,    (heater, beam,  (rarer pets,
   visible)     seams)        chase it)        better pets win)    boots, net,     more income)
                                                                   slots)
```

| Time scale | What the player does | Reward |
|---|---|---|
| Seconds | Thaw a block and catch the pet | Pet, Coins, album entry |
| Minutes | Buy the next heater, boots, net, beam level or slot | Bigger blocks become thawable, catches get easier |
| Tens of minutes | Unlock the next zone | ×10 income per pet, new species, new block colours |
| Hours | Catch Mythic and Celestial pets in Titan and Core blocks | Big income jumps, server-wide banners |
| Days | Divine pets, rare variants, evolved (★) pets | Prestige, trade value |
| Weeks | Complete albums, variants and ★5 collections | Collection milestones, trade economy |

Why players keep going: a new zone always shows huge blocks they cannot thaw yet (Titan, Core) with incredible pets visible inside; the next heater is always a visibly different tool; older rare pets stay useful because rarity can outweigh one zone step (§5).

## 2. Thaw & Catch

A thawed pet is not granted automatically: after centuries in the ice it is scared and runs. The player catches it by staying close (no extra button, phone first).

1. **Pick a block.** The prize is fixed at spawn and visible: silhouette, rarity, class (size of the block), species name if discovered.
2. **Thaw.** Trace the seams with the heat beam (unchanged tracing rules, GAME_SPEC R3–R5). The block's class decides the heat needed (§3).
3. **Catch.** The ice splits, the pet jumps out and flees. A catch ring fills while the pet is inside the player's net radius; out of range it drains slowly. Full ring → caught: card, Coins, the pet hops to the exhibit.
4. **Earn.** The pet works on the exhibit.

**Six archetypes** cover all 120 species (no per-species AI):

| Archetype | Behaviour | Counter |
|---|---|---|
| Runner | runs fast in straight bursts | Boots |
| Jumper | hops and changes direction | Net radius |
| Heavy | slow, but the ring fills slowly (struggles) | Net power |
| Trickster | sudden dashes every 2–3 s | Boots + radius |
| Flyer | flutters up for 2–3 s out of reach | wait under it, Net radius |
| Phantom | vanishes for ~1 s (ring pauses, no drain) | stay on its path |

**Catch time targets** (with gear matched to the zone; better gear makes old zones almost instant):

| Rarity | Common | Uncommon | Rare | Epic | Legendary | Mythic | Celestial | Transcendent | Divine |
|---|---|---|---|---|---|---|---|---|---|
| Seconds | 1–2 | 2–3 | 3–5 | 4–6 | 5–8 | 6–10 | 8–12 | 10–15 | 12–20 |

**Fair, not punishing:**
- Pets stay on a leash around their block (≈ 45 studs) and turn back at walls, so a chase never crosses the map.
- After 25 s a pet tires (−30 % speed). Nobody else can catch or steal your pet; others only watch.
- If you walk away (> 60 studs) or stop chasing for 20 s, the pet re-freezes into a personal block on the spot (Small, or bigger for a big animal: a block is never smaller than the animal): same pet, reserved for you for 90 s, half thaw time. Nothing is lost unless you leave it for 90 s. Every prize has one id and one ending (caught or gone), so it can never be duplicated or rerolled (GAME_SPEC R20).
- The three starter pets and Core Ice rewards are sleepy: they hop straight to you (no chase) so the first 20 s stay a pure "trace, crack, meet" moment. The first chase is taught on a slow Common in zone 1.

**Spectacle:** a Mythic+ chase shows a banner ("Lina is catching a Celestial Moonfox!") and a beacon over the pet, so the server watches and wants that gear.

**Server authority:** the server simulates the fleeing pet (simple steering at 10 Hz, raycast walls), checks distance to the player's character, fills the ring and grants. The client only renders and interpolates. Walk speed is set by the server from Boots; movement sanity checks apply.

**Plan B (if catching tests badly on phones):** *Thermal Overdrive* — no chase; the heater has an Overdrive toggle that speeds thawing ×2.8 but builds heat; overheat stalls the tool. Upgrades become Cooling, Capacity and Recovery. Decided only after the phone test (§11).

## 3. Ice block classes

Every zone has five block classes. On entering a zone the player can thaw only Small blocks, but already sees Large, Titan and Core blocks with far better pets inside.

| Class | Heat needed (× zone base) | Seams | Thaw at exactly the needed heat | Pet size | Rarity pool | Spawn points (of 30) | Where |
|---|---|---|---|---|---|---|---|
| Small | ×1 | 1–2 | 3 s | 0.8–1.0 | Common–Rare | 13 | near the zone entry |
| Medium | ×3 | 2–3 | 5 s | 1.0–1.25 | Common–Epic | 8 | first half |
| Large | ×10 | 3–4 | 7 s | 1.25–1.6 | Uncommon–Mythic | 5 | around the landmark |
| Titan | ×25 | 4–5 | 9 s | 1.6–2.1 | Rare–Transcendent | 3 | second half |
| Core | ×50 | 5–6 | 12 s | 2.1–2.6 | Epic–Divine | 1 | far end, by the next zone's barrier |

Spec rev 20 (2026-12-04): no fixed spawn points any more. A refilled slot rolls its class per spawn (weights 65/26/7/1.5/0.5, at most 3 Large, 1 Titan and 1 Core per zone, none of the last two in Birch) and takes a random place in the class's area; see GAME_SPEC §3 and §4 Ice.

Rarities are limited to those present in the zone (Divine only in the Sanctuary). Difficulty grows through seam count, seam shape and heat requirement, never through holding the beam for minutes: thaw time = class seconds × (needed heat ÷ your heat)^0.6, min 0.6 s. A heater 100× above the requirement thaws old blocks almost instantly.

## 4. Progression tracks

| Track | What it does | Answers | Bought with |
|---|---|---|---|
| **Heater** (12 tiers) | Heat power: which block classes you can thaw, and how fast | "Can I open that block?" | Coins (headline purchase) |
| **Beam Width** (20 levels; rev 90: **Thaw Speed**, narrower lines) | Wider tolerance on the seam, slightly faster thaw | "Tracing feels comfortable" | Coins |
| **Boots** (30 levels) | Walk speed 16 → 29.5 | "Can I catch fast pets?" | Coins |
| **Net** (30 levels) | Catch radius 7 → 16 studs, ring fills faster | "Can I hold slippery pets?" | Coins |
| **Exhibit slots** (4 free → 10, passes to 14) | How many pets earn | "How big is my income?" | Coins |
| **Evolution** (★1–★5) | 3 pets of one species, variant and star count → 1 pet one star higher, ×2 income per star (rev 204) | "What do I do with duplicates?" | Duplicates |
| **Release** | bulk-release pets you do not need (collection cap 500) | "My collection is full" | free |

The tracks lock into each other: heat frees bigger pets, boots and net catch them, income funds everything, slots and evolution turn the collection into income. A strong heater without gear means long chases; gear without heat means small blocks only.

**Heaters** — the visible symbol of progress (a different tool model and beam colour per tier, seen by everyone):

| # | Heater | Heat | Price (Coins) | First useful in |
|---|---|---|---|---|
| 1 | Pocket Heater | 1 | free | zone 1 Small |
| 2 | Heat Gun | 3 | 100 | zone 1 Medium, zone 2 Small |
| 3 | Thermal Blaster | 10 | 900 | zone 1 Large, zone 3 Small |
| 4 | Flame Lance | 30 | 18K | zone 1 Titan, zone 4 Small |
| 5 | Magma Cannon | 100 | 330K | zone 1 Core, zone 5 Small |
| 6 | Plasma Reactor | 300 | 5.6M | zone 6 Small |
| 7 | Star Furnace | 1K | 120M | zone 7 Small |
| 8 | Comet Torch | 3K | 3.6B | zone 8 Small |
| 9 | Nova Lance | 10K | 110B | zone 8 Medium/Large |
| 10 | Solar Forge | 30K | 3.5T | zone 8 Large/Titan |
| 11 | Aurora Engine | 100K | 110T | zone 8 Titan/Core |
| 12 | Divine Sun | 300K | 3.6Qa | zone 8 Core, near-instant everywhere |

Rev 90 (2026-12-05): heat numbers are ×10 (heaters 10 … 3M) and a player's Heat = heater heat × (1 + a bonus from Heat talents, Heat huddles and Bestiary research, at most +100 %); a class needs less than its full-speed heat, so a bonus can open it one heater early. The current numbers and prices are in `GAME_SPEC.md` §3 Heaters and §3 Heat; this table keeps the rev 3 design.

Rule for every paid boost: it may make thawing or catching faster, it never counts as heat for the class requirement. Block classes are earned, not bought.

## 5. Economy

- **Pet income/s** = zone base × rarity × 2^(★−1) (rev 51: size is visual only; no season stamp; × Spark since rev 39; rev 122: the variant is visual only).
- **Thaw reward** (one-time Coins) = 15 s of that pet's income.
- **Zone base income** grows ×10 per zone: 1, 10, 100, 1K, 10K, 100K, 1M, 10M.
- **Rarity multipliers:** Common ×1, Uncommon ×1.5, Rare ×3, Epic ×6, Legendary ×15, Mythic ×40, Celestial ×100, Transcendent ×300, Divine ×1,000. A zone-1 Legendary (×15) still beats a zone-2 Common (×10); a Divine from any zone stays valuable for a long time, which keeps old pets tradable.
- **Variants** (rolled at spawn, visible in the block): Normal; Frost 1/10; Golden 1/40; Crystal 1/250. Shiny from rev 1 is merged into these. Rev 122 (owner): a variant is visual only (it was ×1.5 / ×3 / ×8 income).
- **Size:** continuous, from the block class (0.8–2.6), visible in the block and on the model; no income effect (rev 51, owner).
- **Example card:** *Golden Axolotl* · Legendary · Mushroom Grotto · Golden · size 2.4× · ★3 → 100K × 15 × 6.25 = 9.4M Coins/s (rev 1 multipliers; size changes nothing since rev 51, the Golden look nothing since rev 122).
- **Zone unlocks:** 0, 1.5K, 120K, 6M, 225M, 7.8B, 240B, 16T Coins. Slots 5–10: 400, 3.5K, 30K, 300K, 3M, 30M. Boots/Net: 60 × 2.15^level. Beam: 90 × 2.1^level.

**Simulated pacing** (free player, active play, 200 runs; `docs/ECONOMY_SIM.md`):

| Milestone | Median |
|---|---|
| First pet | 8 s |
| Exhibit full (4 pets) | 43 s |
| Heat Gun | 62 s |
| First Rare / first Epic | 1.5 min / 3 min |
| Zone 2 | 5.3 min |
| Zone 3 | 17 min |
| Zone 4 | 47 min |
| Zone 5 | 85 min |
| Zone 6 | 2.7 h |
| Zone 7 | 5.0 h |
| Zone 8 | 8.7 h |

The sim asserts these ranges (`node tools/sim/economy_sim.mjs --check`). Offline/exhibit-while-away income, Core Ice and trading shorten real-life days further; the sim measures active play only.

## 6. The first 10 minutes (target, matched by the sim)

| Time | Moment |
|---|---|
| 0:00 | Spawn at your base with the Pocket Heater. Three starter blocks with different silhouettes stand in front of you. |
| 0:08–0:20 | First pet: a sleepy bunny hops out to you. +15 Coins, +1 Coin/s on the exhibit. |
| 0:45 | All three starters done, exhibit 4/4, ~4 Coins/s. The path to zone 1 glows. |
| ~1:00 | Heat Gun (100 Coins): Medium blocks open. First real chase (a slow Common). |
| 3:00 | ~15 Coins/s, first Rare/Epic, first exhibit slot bought; the Amber barrier shows its price and pets. |
| 5:00–6:30 | Amber Quarry unlocked; even its Commons earn ×10. |
| 10:00 | ~280 Coins/s, heater 3, pets from two zones; saving for Coral Tide (17 min). |

Spec rev 19 (2026-12-04): the starter blocks are gone. The first minute is a guided walk from the pen into zone 1 and a regular Small block with a short chase (first pet 15–35 s); see GAME_SPEC §9.

## 7. World (revision 3)

**One connected world, no portals.** The lobby and the eight zones form one chain the player walks through: lobby → zone 1 → zone 2 → … → zone 8. Each zone border is a thick wall with a gate opening sealed by a **frost barrier**. A locked barrier is a giant ice wall: next zone's name, price and its rarest pets frozen inside as a preview. Unlocking melts it for that player (it stays solid for players who have not unlocked; the server also checks positions and returns anyone inside a zone they do not own). There is no teleport between zones (rev 12): players walk, Home only shows the way to the pen, and the Speed (Boots) upgrade makes walking faster. Zones unlock only at their barrier (rev 17: no Zones screen or button).

**Lobby "Thawing Square":** larger than rev 2 (≈ 400 × 340 studs). It is the only warm place in a frozen world: the Heat Tower glows in the middle and keeps the square green; frost and snow begin at its walls. 10 bases (fenced pens with striped awnings and pedestals), Core Ice crater, the gate to zone 1. No trade building (spec rev 11): trades start face to face.

**Zones:** longer and narrower (≈ 240 wide × 440 long) so depth = difficulty: Small blocks at the entry, Medium and Large around the landmark in the middle, Titan and Core at the far end next to the barrier of the next zone. A winding path runs from entry to exit.

**The Great Freeze (every zone reads as frozen):**
- the zone keeps its theme and colours, but everything is in ice: frost on caps and props, icicles under ledges, frozen ponds, rivers and waterfalls, snow drifts, ice crystals;
- the landmark is partly encased in ice;
- ice blocks are the stars: 30 per zone in five sizes, each zone with its own ice look (pale slabs, amber chunks, turquoise plates, emerald boulders, black ice with warm veins, matte violet, cobalt with light rings, white faceted cores), pet silhouette and rarity glow inside;
- every thawed block leaves a warm patch (wet ground, a few sprouts, steam) for a minute: the world visibly comes back to life where players work.

## 8. Social and tension (instead of stealing)

The genre leader's tension comes from stealing; Thaw a Pet stays relaxed and replaces it with:
- **Comet blocks:** a special block crashes into a random zone every few minutes, server-wide announcement, first come first served (reservation rules apply).
- **Core Ice** in the lobby (shared, everyone who helps gets a personal reward).
- **Rare chases as spectacle** (banner + beacon), rare-find banners.
- **Festivals** (server-wide Coins ×2, bought by a player).
- **Trading** with wishlists; exhibits and heaters on display.
No forced chases by other players and no stealing.

## 9. Monetization and pay-to-win check

Simulated effect of buying every pass (Double Coins, Double Heat, Twin Beam, Exhibit +3, VIP — 1,345 R$ at the rev 1 grid): the same play time reaches each zone about **2× sooner** (zone 8 at 4.3 h instead of 8.7 h). This is a strong but not absolute advantage: block classes still need the heater, and catches still need gear.

Recommendations (owner decision before any price or product changes):
1. Paid speed never counts as heat for class requirements (built into the rules).
2. Keep Double Coins as the main income pass; consider dropping Twin Beam or making it cosmetic-plus-comfort, because Double Heat × Twin Beam stack to ×3.3 thaw speed.
3. No product that skips a catch. Thaw Charge cracks the block, the chase still happens (its result stays Bound).
4. VIP stays mostly cosmetic + a small daily reward.

## 10. Compared with the genre reference

| Mechanic | Break and Steal an Egg | Thaw a Pet |
|---|---|---|
| Main action | Breaking | Thawing (tracing) |
| Main upgrade | Pickaxe | Heater (12 visible tiers) |
| Second upgrade | Speed | Boots + Net (catching), Beam |
| Passive income | Pets | Pets on the exhibit |
| Risk | Being chased / robbed | Catching a fleeing pet; comet races |
| Collecting | Yes | Yes (120 species × variants × size × ★) |
| Co-op | Limited | Shared Core Ice |
| Trading | Yes | Yes |

## 11. Validation before content

Before building 120 pets and all eight zones:
1. **Economy sim** passes its targets (done: `docs/ECONOMY_SIM.md`).
2. **Vertical slice:** lobby + zones 1–2 with all five block classes, Thaw & Catch with the six archetypes on stand-in pets, heaters 1–4, boots, net, slots, exhibit income.
3. **Phone test** of catching (Device Simulator + a real phone by the owner): a Common catch must feel like 1–2 s of fun, not a second grind. If it fails, switch to Plan B (§2) before content.
4. Only then: species models, remaining zones, trading, shop.
