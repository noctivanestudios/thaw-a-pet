# Pet eyes: hidden key for the blind pairs (2026-12-10)

Do not open this before judging `pet-eyes-blind-pairs.md`.

## Runs

All runs are in `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/eyes-2026-12-10/`.

- **before**: `before/`. This is base `integration-10` at 8d746db, exported from `src-before/shared`. All 151 species, with `sheets/`, `metrics.json`, `eyes.csv` and `dump.json`.
- **after**: `after3/`. This is branch `fix/pet-eyes`, and covers the 39 changed species, with the same files.
  - Two earlier iterations are kept beside it. `after1/` (61 species) moved each eye together with its frame. `after2/` (40 species) used a 0.001 wider highlight margin; at that margin the guard still moved the amber beetle's highlights by up to 0.001 studs.
- **pairs**: `blind/pairs/`. Seed 1210; the key is also in `blind/key.json`.
- Commands, run from the repository root:

```
node tools/pet-audit/run.mjs --out <run> [--src <shared dir>] [--ids ...]
python tools/pet-audit/eyes.py before/dump.json --after after3/dump.json --changed-only
python tools/pet-audit/metricsdiff.py before/metrics.json after3/metrics.json
python tools/pet-audit/eyepairs.py --a before --b after3 --ids <changed> --out blind --seed 1210
```

## Key and pre-filter

- **Ratio** is eye height over face height: the head's height, or the body's on a plan without a Head part. The band is 0.30–0.42.
- **Aspect** is eye height over eye width. The drawn shape is 1.282.
- **Pre-filter** is my own blind look, judged only to screen the pairs. Codex is the real judge (owner rule).
  - I judged the face close-ups of the `after2` pairs, which were in a different random order. The verdicts below are translated to before or after.
  - `after3` differs from `after2` only in 15 highlights, which moved by 0.001 studs or less. A difference that small cannot be seen.
  - "after (data)" means my look was unsure, and the part data decided it: the highlight was before grown out past the eye.

| # | Species | 1 | 2 | Ratio | Aspect | Pre-filter |
|---|---|---|---|---|---|---|
| 01 | pebbleback | after | before | 0.32 | 1.282 | after: the highlight no longer sticks out |
| 02 | hootlet | after | before | 0.432 → 0.42 | 1.282 | same |
| 03 | wiggle_grub | after | before | 0.384 | 1.282 | after: the highlight is inside the frame |
| 04 | cheeky_gopher | after | before | 0.23 → 0.30 | 1.282 | after: cuter, clean highlight. Likeness risk: in 2026-12-04 big eyes read as a hamster |
| 05 | rollshell | before | after | 0.32 | 1.282 | after |
| 06 | geode_tortoise | before | after | 0.32 | 1.282 | after |
| 07 | stripefin | after | before | 0.297 → 0.30 | 1.282 | same |
| 08 | tidestar | before | after | 0.48 → 0.42 | 1.282 | after: the smile reads between the eyes |
| 09 | shell_hermit | before | after | 0.447 → 0.379 | 1.511 → 1.282 | same; after has the standard shape |
| 10 | reef_turtle | after | before | 0.32 | 1.282 | after |
| 11 | inky_octopus | before | after | 0.25 → 0.30 | 1.282 | after (slight) |
| 12 | manta_glider | before | after | 0.512 → 0.42 | 1.282 | after: the frames no longer swallow the smile |
| 13 | tusk_narwhal | after | before | 0.274 → 0.30 | 1.282 | same |
| 14 | pearl_leviathan | after | before | 0.448 → 0.42 | 1.282 | same |
| 15 | moon_owl | after | before | 0.432 → 0.42 | 1.282 | same |
| 16 | magma_slime | after | before | 0.479 → 0.42 | 1.323 → 1.282 | same |
| 17 | kiln_tortoise | after | before | 0.32 | 1.282 | after |
| 18 | spore_snail | before | after | 0.436 → 0.288 (eye on a stalk, sized to the cube) | 1.939 → 1.282 | after: the eye stays inside its cube |
| 19 | olm_drifter | after | before | 0.336 | 1.282 | after (data): my look leaned to before, but the before highlight was 0.163 wide instead of 0.09 |
| 20 | fungus_tortoise | before | after | 0.32 | 1.282 | after |
| 21 | hypno_chameleon | before | after | 0.312 (turret eyes keep their size) | 1.282 | after |
| 22 | grotto_hydra | before | after | 0.32 | 1.282 | same |
| 23 | snow_penguin | before | after | 0.336 | 1.134 → 1.282 | same |
| 24 | puffin_scout | after | before | 0.336 | 1.146 → 1.282 | same |
| 25 | beluga | after | before | 0.274 → 0.30 | 1.282 | after (slight). The eyes tuck a little further under the forehead melon (a new Eye–Melon overlap); the smile was already joined to the eyes |
| 26 | ice_wyvern | before | after | 0.48 → 0.42 | 1.282 | same |
| 27 | jade_carp | after | before | 0.297 → 0.30 | 1.282 | same |
| 28 | cloud_crane | after | before | 0.48 → 0.42 | 1.282 | after (slight): a gap between the eyes |
| 29 | golden_monkey | before | after | 0.352 | 1.098 → 1.282 | same |
| 30 | seraph_owl | before | after | 0.432 → 0.42 | 1.282 | same |
| 31 | templeback | before | after | 0.32 | 1.282 | after |
| 32 | lanternwhale | after | before | 0.243 → 0.30 | 1.282 | after (slight); the smile's ends are smaller |
| 33 | glowcap_slime | after | before | 0.477 → 0.42 | 1.432 → 1.282 | same |
| 34 | frost_slime | after | before | 0.495 → 0.42 | 1.421 → 1.282 | same |
| 35 | clockwork_centipede | after | before | 0.464 → 0.42 | 1.282 | after (slight) |
| 36 | ironclad_golem | before | after | 0.336 | 0.955 → 1.282 | after: standard eyes; the frames are still uneven, cream mostly on the outer side |
| 37 | shieldhorn | after | before | 0.429 → 0.42 | 1.282 | same |
| 38 | will_o_wisp | before | after | 0.448 → 0.42 | 1.282 | same |
| 39 | mist_steed | before | after | 0.272 → 0.30 | 1.282 | same |

Pre-filter totals:

- After better: 21 (2 of them decided by the part data).
- Same: 18.
- Worse or broken: 0.
- Pre-filter reverts: none.

## Measured evidence

**Eyes** (`eyes.py`). Banded species exclude fixed, stalk, blind and Glimmeye eyes: 139 of 151.

| Measure | Before | After |
|---|---|---|
| Ratio (min / median / max) | 0.230 / 0.336 / 0.512 | 0.300 / 0.336 / 0.420 |
| Species outside the band | 23 | 0 |
| Eyes not at the drawn shape | 9 (0.96–1.94) | 0 |
| Highlights grown out past the eye's edge | 14 | 0 |
| Eye colours | dark #1E1A26 for all but 3 | unchanged |

The three other colours are the Glimmeye's teal, the Midnight Puma's glow and the cavefish's closed rose.

**Geometry** (`metricsdiff.py` over the 39 changed species):

- 0 species worse: no new pass-throughs, coincident surfaces, floating groups, symmetry offsets or hidden parts.
- All parts are Block or Wedge.
- seraph_owl lost one pass-through.

**Eye-part box overlaps** (SAT, deeper than 0.01 studs, new in after): only beluga's Eye–Melon (pair 25).

**Parts built after the eyes that changed size**, from the z-fight guard or from the eye size they read:

- Proportional:
  - hootlet and moon_owl face discs: 3 % smaller with the eyes.
  - seraph_owl brows.
  - will_o_wisp blush.
- Back nearer their drawn size: the smile ends of tidestar, manta_glider, lanternwhale and clockwork_centipede, which the guard had grown into the eyes.
- Other:
  - ice_wyvern's snout is less squashed under the smaller eyes.
  - mist_steed's forelock puff is 0.05 shorter (its bottom rises) so it stays above the larger eyes.
  - beluga's melon is 0.05 deeper.

**Symmetry**: the exporter reports 0 of 151 species with unmirrored parts.

**Tried and dropped** (`after1`): moving each eye together with its frame, so that frames get an even border. It changed 26 more species, and the parts built after the eyes moved with them. The nightveil_kitsune's muzzle dots and the highfin_orca's and beluga's smile ends grew into the eyes, so frames may still be grown by the guard.

## Codex verdicts

To be filled in by the Codex review.
