# Comet prize and arrival (spec rev 110; SOC-02-AC2, SOC-02-AC3, CNT-02-AC5)

Owner 2026-12-05 (`design/owner-input/2026-12-05-comets.md`): "в чому сенс комети?" then "Обидва" (both:
better odds and a comet-only variant), then "І візуально треба зробити падіння комети, з характерним БУХ і
ефектом як вона падає" (the comet must be seen falling, with a characteristic BOOM). Built offline by the
Comets agent (branch `worktree-agent-a24f9597137f92864`, no Studio). Feature status is unchanged (the
coordinator runs `game-plan`). Rules: GAME_SPEC §11 "Comet blocks", §3 Variants, §10 policy, §12.

## What was built

- **Odds** (`Config/Comets` SHIFT 1, FLOOR "rare"; `IceLogic.cometWeights`, `cometTier`, `cometExcluded`,
  `cometOdds`; `rollClass` opts `comet`, `starfall`): the class weights one tier up, nothing below Rare. A
  Large comet: Rare 52 %, Epic 36.5 %, Legendary 10.4 %, Mythic 1.0 % (Amber on), Celestial 0.2 % (Forge on).
  The draw order of `rollClass` is unchanged, so no other roll moves.
- **Rests (R35)**: resting tiers weigh 0 and the roll is drawn again from the open comet tiers; `fitTier`
  and the species conditions skip resting tiers and the tiers below Rare (`RareRest.roll(..., comet)`).
  All rare tiers resting: a Large comet is Rare 58.8 % / Epic 41.2 % (sampled 59.1 / 40.9).
- **Starfall** (`EconomyData.variants` with `source = "comet"`, `Economy.COMET_VARIANTS`): 1 in 10 comet
  pets, drawn before the ordinary variant roll, no weather multiplier; income ×5 (spec rev 122: none, a look only; docs/notes/VARIANT-VISUAL.md). Look (`Config/Variants`):
  night blue body with starlight highlights (two-tone like Golden), warm star sparkle at rate 6 (Crystal's
  is higher), night blue ice; swatch `#2E3A8C`. Never in `Economy.VARIANTS`, so no ordinary block, Core Ice,
  Ember or QA block rolls it. `Migrate` accepts `va = "starfall"` (no new field, no version bump).
- **Album and titles**: the fifth look in `AlbumLogic.LOOKS`; its Bestiary swatch reads "Comets" where the
  others show their chance; Starstruck (Epic title, "Catch a Starfall pet.") counts `byVariant.starfall`.
- **Disclosure**: every Rare-or-rarer species a comet can hold gets a second chance line "X% of comets in
  <zone>" (`AlbumLogic.cometChanceTable`), with the rest line where it rests; at level 4 it adds
  ", Starfall 10.00%".
- **Arrival**: `Comets.land` holds the spot (`Ice.holdComet`, kept out of other spawns), rolls the prize and
  sends `falling` { zone, from, to, at = server time + 2.6 s }; at `at` it spawns the block (`Ice.spawnComet`)
  and sends `landed` (the toast). A fall stuck for any reason is forced to land 1 s late by `Comets.step`.
  Client `Effects/CometFall` (numbers in `Logic/CometFallLogic`): neon head + Trail + sparks + light from a
  sky point 380 studs up and 200–300 studs out, eased by server time; whoosh 1.6 s before; impact flash,
  shockwave ring 8 → 96 studs, 36 snow/ice chunks and 12 smoke puffs (Low effects: 12 and 4, no head
  sparks or lights), the BOOM (3D, 900 studs), a 0.5 s shake within 110 studs (off with Reduced Motion or
  the Camera shake setting off). One `CometFx` folder, removed at server impact + 2.5 s or by the next comet.
- **Analytics**: `CometClaimed` fields zone, rarity, variant.
- **QA**: `comet [zone] [starfall]` (Studio and allowlist only, unchanged gate): `comet birch starfall`
  forces Starfall.

## Economy

`node tools/sim/economy_sim.mjs --check` (200 runs) has a gated "Comets" section (`economy_model`
`opts.comets`): with comets on, every G1 window holds (zone 2 5.8 min, zone 3 15.4 min, zone 8 8.23 h; without
comets 5.9 min, 15.7 min, 8.17 h), first Legendary-or-rarer catch 3.59 h instead of 5.86 h; 0.5 comets taken an
hour in the farm zone, 10.3 when walking to any zone (zone 8 then at 8.72 h, inside its window). No tuning.

## Sounds: unverified candidates (prove in the next Studio batch)

No verified `SoundBank`/`FeedbackBank` entry was a boom or a fall. Both roles are in `Config/SoundBank`
with `verified = false`, so they are silent until proven. For each role, in Play: create a Sound with the
id, `ContentProvider:PreloadAsync`, check `IsLoaded`, measure `TimeLength`, listen. Take the first that
loads, measures inside the band and sounds right; set `id`, `length` (measured) and `verified = true`;
record it in `docs/ASSET_LOG.md` "Comet sounds".

| Role | Band | Candidates in order |
|---|---|---|
| comet_impact | 1–5 s | 9113551995 Boom Thump Rumble Deep Resonant Impact 1 (listed 5 s); 9117876319 Power Explosions Big Heavy Searing Boom 1; 9125404320 Boom Impact Deep Distant Thumping Hits Boomi (all ProSoundEffects) |
| comet_whoosh | 1.5–3.5 s | 9114428748 Fireball Burning Whoosh By 2 (listed 5 s: above the band if the listing is right, then take the next); 9114428742 Fireball Burning Whoosh By 1; 137984723690096 Small meteor falling (MagmaBombe) |

## Studio checklist (coordinator)

Engine specs: `Soc02.spec` (AC1 engine with `instant`, the grant hook now forced Starfall with
`CometClaimed` variant and Starstruck, and "SOC-02-AC3 engine rev 110": falling first, no block before the
impact, the block at the impact, `landed` after), `Rar01.spec` "AC4 engine" (a comet obeys the rests).

1. **Fall, desktop.** Stand in Birch: QA `comet birch`. A bright head with a trail falls for about 2.6 s and
   lands; flash, ring, snow burst, a small shake (you are near). The block appears at the impact, not before;
   tracing it before the impact is impossible. The toast shows at the impact.
2. **From the hub.** Stand at the pens facing the chain: QA `comet birch` and `comet amber`. The fall is
   readable in the sky from there; no shake (far).
3. **Two clients (Studio Test, 2 players).** Both see the same path and the impact at the same moment
   (record both clients' `Workspace:GetServerTimeNow()` at the impact frame; within 0.1 s).
4. **Low effects on one client, Reduced Motion or Camera shake off on one.** Low: no sparks on the head,
   fewer chunks; Reduced Motion / Camera shake off: no shake at all.
5. **667x375 (Device Simulator).** The fall and the impact read; no UI over the block; the toast is one line.
6. **Cleanup.** 3 s after the impact `Workspace.CometFx` is gone; land three comets in a row (claim each):
   never more than one `CometFx`.
7. **Starfall.** QA `comet birch starfall`, claim it: the pet reads as Starfall in its ice, the catch card,
   the exhibit, as a follower, in the trade preview and in the Bestiary (swatch caught, "Comets"); it differs
   from Golden and Crystal at 667x375; no badge or text over the pet; Starstruck earned; Studio
   `[analytics] custom CometClaimed ... starfall`. Trade it to the second client.
8. **Sounds.** Prove the candidates above, then repeat step 1 and listen: whoosh before the impact, the BOOM
   at it, audible across the zone.

## Ready-to-paste evidence

- `--evidence "SOC-02-AC2=Soc02.spec unit (lune --dom, <commit>): comet weights one tier up, never below Rare in every zone, sampled within 1.5 points over 20k rolls; Starfall 1 in 10 with and without the weather; all rests: Rare/Epic 58.8/41.2 within 2 points, never a resting tier; Bestiary comet lines and Starfall 10.00% at L4; engine: CometClaimed carries the variant (Studio <date>)"`
- `--evidence "SOC-02-AC3=Soc02.spec unit (fall path, timing, shake, Low counts) and engine (no block before the impact, block at the impact, landed after); Studio <date>: two clients land together, Low effects, Reduced Motion, 667x375, cleanup, sounds proven (ids, TimeLength)"`
- `--evidence "CNT-02-AC5=Soc02.spec unit (comet-only over 50k ordinary rolls, earns as Normal (rev 122), look distances, titles) and Data.spec (saved Starfall loads); Studio <date>: six views desktop and 667x375, trade"`
