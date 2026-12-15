# Pet eyes: blind before/after pairs (2026-12-10)

Owner question: "Don't you think my pets' eyes are not quite one style?" Then: "I don't know what is best. You can. Just don't let it spoil how the pets look."

Branch `fix/pet-eyes`. The change gives every pet one eye rule (`docs/PETBUILDER.md`, Decisions, "One eye style"). It changed 39 of 151 species. The owner rules for pets: cute, never broken; blocky cartoon with no round shapes; minimal clutter.

## What the judge does

- Each image is one species. Column 1 and column 2 show two builds of the same pet: one before the change and one after it, in random order. The key is in `pet-eyes-blind-key.md`. Do not open it before judging.
- Each column has three tiles, top to bottom:
  - a front close-up of the face;
  - a close-up of the face from the card view;
  - the whole pet in the card view.
- Both columns' close-ups use the same window.
- For each pair, write one verdict:
  - `1` or `2`: that column looks better as a cute blocky pet face.
  - `same`: no difference you would care about.
  - `broken N`: column N breaks the face. Breaks are: eyes overlapping the snout, mouth, brows or ears; eyes off the face; one eye unlike the other; an eye or its highlight sticking out of its frame or cube.
- The "Change" column names what differs, not which side has it. "Size" means eye height. "Shape" means eye width for its height. "Highlight" means the white square on the eye.
- A pet is reverted when the judge finds its new eyes worse or broken.

Images: `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/eyes-2026-12-10/blind/pairs/<NN>_<species>.png`

| # | Species | Change | Look at | Verdict |
|---|---|---|---|---|
| 01 | pebbleback | highlight | highlight edge | |
| 02 | hootlet | size | | |
| 03 | wiggle_grub | highlight | highlight inside the cream frame | |
| 04 | cheeky_gopher | size, highlight | still a gopher, not a hamster | |
| 05 | rollshell | highlight | | |
| 06 | geode_tortoise | highlight | | |
| 07 | stripefin | size | | |
| 08 | tidestar | size | eyes against the smile | |
| 09 | shell_hermit | size, shape | | |
| 10 | reef_turtle | highlight | | |
| 11 | inky_octopus | size | | |
| 12 | manta_glider | size | frames against the smile | |
| 13 | tusk_narwhal | size | | |
| 14 | pearl_leviathan | size | | |
| 15 | moon_owl | size | | |
| 16 | magma_slime | size, shape | | |
| 17 | kiln_tortoise | highlight | | |
| 18 | spore_snail | shape | eye inside its white cube | |
| 19 | olm_drifter | highlight | | |
| 20 | fungus_tortoise | highlight | | |
| 21 | hypno_chameleon | highlight | | |
| 22 | grotto_hydra | highlight | | |
| 23 | snow_penguin | shape | | |
| 24 | puffin_scout | shape | | |
| 25 | beluga | size | eyes against the forehead melon and the smile | |
| 26 | ice_wyvern | size | | |
| 27 | jade_carp | size | | |
| 28 | cloud_crane | size | | |
| 29 | golden_monkey | shape | eyes in the blue mask | |
| 30 | seraph_owl | size | eyes under the brows | |
| 31 | templeback | highlight | | |
| 32 | lanternwhale | size | frames against the smile | |
| 33 | glowcap_slime | size, shape | | |
| 34 | frost_slime | size, shape | | |
| 35 | clockwork_centipede | size | | |
| 36 | ironclad_golem | shape | eyes in their cream frames | |
| 37 | shieldhorn | size | | |
| 38 | will_o_wisp | size | eyes against the blush | |
| 39 | mist_steed | size | eyes under the forelock | |

## After the verdicts

- For each pet judged worse or broken:
  - set `ctx.flags.eyeOwnSize` in one of its fx for a size verdict;
  - otherwise give the reason to the eye code;
  - rebuild and re-render it.
- Record each verdict and what was done in `pet-eyes-blind-key.md`, with evidence.

## Codex verdict and resolution (2026-12-10)

Codex judged the 39 pairs blind. The coordinator un-blinded them with `pet-eyes-blind-key.md`. Totals: after preferred 25, same 11, before preferred 3, broken 0.

Codex also flagged face faults that both builds share (they were there before this change). They were fixed on the after build. Each fixed face keeps a gap of face colour from its smile, blush and melon (0.05 studs or more, seen from the front at recipe scale 1) and an even frame round each eye.

Renders: `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/eyes-2026-12-10/after4/` (the 10 species changed by this round; sheets in `sheets/`).

| # | Species | Codex prefers | Action |
|---|---|---|---|
| 01 | pebbleback | after | kept |
| 02 | hootlet | same | kept |
| 03 | wiggle_grub | after | kept |
| 04 | cheeky_gopher | after | kept |
| 05 | rollshell | after | kept |
| 06 | geode_tortoise | after | kept |
| 07 | stripefin | same | kept |
| 08 | tidestar | after | kept. Shared fault fixed: the lower inner eye corners met the smile's ends. Eyes a little wider apart, smaller smile |
| 09 | shell_hermit | after | kept. Shared fault fixed: the eyes straddled the pale front's edge and met the smile's corners. The pale front is lower, the smile smaller and on the pale front |
| 10 | reef_turtle | after | kept |
| 11 | inky_octopus | after | kept |
| 12 | manta_glider | after | kept. Shared fault fixed: the smile covered the frames' lower inner corners. Even frames (the top edges were grown), eyes wider apart, smaller smile, head fins rooted lower |
| 13 | tusk_narwhal | same | kept |
| 14 | pearl_leviathan | same | kept |
| 15 | moon_owl | same | kept |
| 16 | magma_slime | before | before eye size restored (`eyeOwnSize` in `crust_cap`): "fuller eyes friendlier" |
| 17 | kiln_tortoise | after | kept |
| 18 | spore_snail | after | kept |
| 19 | olm_drifter | after | kept |
| 20 | fungus_tortoise | after | kept |
| 21 | hypno_chameleon | after | kept |
| 22 | grotto_hydra | after | kept |
| 23 | snow_penguin | same | kept |
| 24 | puffin_scout | same | kept |
| 25 | beluga | before | before eye size restored (`eyeOwnSize` in `melon_head`): "before gives the melon more room". Shared fault fixed: the eyes crowded the melon, and from the card view it hid part of the far eye. The melon is narrower (0.34 of the body width, was 0.44) and the smile a little lower |
| 26 | ice_wyvern | after | kept |
| 27 | jade_carp | same | kept |
| 28 | cloud_crane | after | kept |
| 29 | golden_monkey | after | kept |
| 30 | seraph_owl | same | kept |
| 31 | templeback | after | kept |
| 32 | lanternwhale | after | kept. Shared fault fixed: the smile nicked the frames' lower inner corners. Even frames (the outer sides were grown), eyes a little higher, smaller and lower smile |
| 33 | glowcap_slime | after | kept |
| 34 | frost_slime | before | before eye size restored (`eyeOwnSize` in `slime_snow_cap`): "clearer expression" |
| 35 | clockwork_centipede | after | kept. Shared fault fixed: the lower inner eye corners met the smile's ends. Eyes a little wider apart, smaller smile |
| 36 | ironclad_golem | after | kept. Shared fault fixed: the cream frames were thicker on the outer side. The face plate is narrower (0.75 of the head), so eyes and frames stay as drawn; the smile is smaller |
| 37 | shieldhorn | same | kept |
| 38 | will_o_wisp | same | kept. Shared fault fixed: the eyes covered the blush's corners. The blush is back at the default height, beside the smile |
| 39 | mist_steed | after | kept |

### Evidence

- **Changed species:** a full export of all 151 species against `after3` changes exactly these 10: beluga, clockwork_centipede, frost_slime, ironclad_golem, lanternwhale, magma_slime, manta_glider, shell_hermit, tidestar and will_o_wisp.
- **Eye size, before → after4:**
  - magma_slime: 0.479 → 0.464 of the face. The plan size, now at the drawn shape; before, the guard had grown it taller (aspect 1.323).
  - frost_slime: 0.495 → 0.447. The plan size; before, the guard had grown it to aspect 1.421.
  - beluga: 0.274 → 0.274.
- **Front-view gaps after4** (eye or frame to the nearest smile, blush or melon part, studs at scale 1; after3 in brackets; a minus is an overlap):
  - tidestar: smile 0.073 (-0.002)
  - clockwork_centipede: smile 0.065 (-0.043)
  - manta_glider: smile 0.060 (-0.061)
  - lanternwhale: smile 0.067 (-0.032)
  - shell_hermit: smile 0.106 (-0.033); pale front 0.057 (-0.088)
  - will_o_wisp: blush 0.083 (-0.039)
  - ironclad_golem: smile 0.066 (0.061)
  - beluga: smile 0.077 (0.011); melon 0.088 (-0.022)
- **Frames:** the margin inner / outer / top / bottom is now equal on each side:
  - manta_glider: 0.047 / 0.047 / 0.040 / 0.040. In after3, top 0.093.
  - lanternwhale: 0.075 / 0.075 / 0.064 / 0.064. In after3, outer 0.123.
  - ironclad_golem: 0.049 / 0.049 / 0.041 / 0.041. In after3, outer 0.119.
- **Geometry:** `metricsdiff.py` before vs after4 found 0 species worse, and all parts are Block or Wedge.
- **Spec:** `tests/PetBuilder.spec` "eye faces" holds the gaps and the centred frames for the 8 fixed faces.

### Open

The same faults show on faces that were not part of this round. They are measured with a sandbox tool, `eyes-2026-12-10/tools/facegap.py`, and have not been reviewed yet.

- Smile ends within 0.05 of an eye or frame:
  - pebbleback, wiggle_grub, kiln_tortoise and fungus_tortoise: 0.00
  - geode_tortoise: -0.01
  - reef_turtle: 0.01
  - tusk_narwhal: -0.03
  - highfin_orca: -0.12
  - magma_slime: 0.02. It keeps its before eyes, and Codex did not flag it.
  - glowcap_slime: 0.02
  - wandering_bellshrine: 0.04
  - cobble_golem: 0.00
  - capling: -0.01
  - honey_queen: -0.03
- Frames grown on one side: highfin_orca, scaleroll, cobble_golem, radiant_sentinel, shieldhorn, glowball_scarab and glowlure_angler.
- About 15 species with eyes high on the head have a thicker top frame edge on the head's top step.
