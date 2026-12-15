# The pet in the ice keeps its shape at every distance (spec rev 127)

Branch `worktree-agent-abf362752038b50b8`, offline (no Studio: the owner was playing). Owner input:
`design/owner-input/2026-12-06-silhouette-pop.md` ("І коли здалеку я підбігав до криги, то силует пета в
ній змінився. Це треба поправити").

## Cause

Rev 48's level of detail (Codex audit 3.2): a block farther than 90 studs from the camera drew its body
plan's generic `Shared/Silhouette` (one of four shapes, 6-9 parts, stretched to the pet's box); within 90
studs the species' PetBuilder model was swapped in, beyond 110 swapped back. The ice is translucent, so
the outline visibly changed at about 90 studs. The 2026-12-04 fix had matched only the box.

## Fix

- `src/shared/IcePet.luau` (new) is the only builder of a block's pet: the species' PetBuilder model in
  the variant's ice tint at its world size, side-on in the block. It takes no camera or distance.
- `IceController` builds a block's shell and pet in one queue job and never swaps the pet. The queue
  stays: nearest the camera first, at most 48 parts a frame, re-ranked on arrival, when a batch runs out
  and every 0.25 s while blocks wait; nothing runs when none wait. No stand-in is needed: a block is never
  drawn without its pet (one block is at most 44 parts, under the 48-part frame budget).
- `Logic/IceLodLogic` keeps the queue, the pose and bounds; the tiers (`tier`, `NEAR`, `FAR`,
  `CHEAP_PARTS`, `cheapScale`, `FIT_STEPS`, `centred`) are gone. `Shared/Silhouette` is uniform-scale
  only and is used just for other players' far followers and a runner whose build failed.
- `IceController.stats()` / `PlayerScripts.IceQA:Invoke("stats")` now returns `drawn`, `waiting`, `pets`,
  `parts`, `petParts`, `builds`, `peakFrameParts`, `peakFrameMs`, `buildMs` (no `full`, `cheap`,
  `swaps`).

## Numbers behind the choice

`lune run tools/sim/ice_lod_probe.luau [--world] [--detail]` (exact part counts; times are a Lune CPU
proxy only).

| | rev 48 tiers | rev 127 (own shape everywhere) |
|---|---|---|
| pet parts per block | 6-9 far, 14-39 near (median 26) | 14-39 (median 26, mean 26.4) |
| zone of 30 blocks after it streams in | 363-464 | 818-992 |
| walking through the zone | 35-55 swaps, up to 607-749 alive | no swaps, 818-992 |
| crowded zone, 36 blocks | Pine 561 arrival, 875 walking | Pine 1,176; 1,584 at the 40-part cap |
| 36 blocks of the zone's own species (mean) | - | Coral 958 ... Pine 1,178 (spec cap 1,250) |
| zone arrival | 9-15 frames, at most 48 parts a frame | 29-36 frames, at most 48 parts a frame |
| within a 1,024-stud stream radius | 135 blocks, 1,851 parts | 135 blocks, 4,236 parts |
| the zone's own world | 1,609 (Pine) - 2,783 (Sanctuary); hub 4,676 | same |

Budget (GAME_SPEC §13): the client may already draw up to 109 full pet models in the hub (84 exhibit,
own 5, the nearest 20 others' followers), about 2,900 pet parts at the median; a zone's 30-36 full ice
pets stay inside that, and the per-frame build stays at most 48 parts. Option (b), a reduced far shape
that still looks the same (parts dropped while the outline moves under 0.1 stud, under a pixel at 90
studs), drops 33 % of pet parts (zone 501-705 instead of 818-992) but needs a generated per-species table
and keeps a swap; it is the documented fallback if the phone check below fails.

Assumption: the place's `StreamingTargetRadius` is not in the repo; 1,024 is Roblox's default.

## Studio checklist (not run yet)

Setup: `rojo serve default.project.json --port 34880` with this branch merged, plugin connected, assert
`game.PlaceId == 91425961797923`, Play solo. StreamingEnabled: `PivotTo` the character into a zone before
measuring there.

1. **Walk up to every body plan, desktop 1920 x 1080.** For each block below (or any block of the same
   plan), stand 150 studs away on a clear line to the block's long side, then walk straight at it at
   normal speed to 5 studs. Capture a short video, or screenshots at 150, 110, 100, 90, 80 and 20 studs
   from the same line. Pass: the pet's outline in the ice never changes; only its size on screen grows.
   - Birch: `birch_fawn` (quad), `moss_bun` (sitter), `reedling` (bird), `puddlehop` (frog), `lilynewt`
     (lizard), `hootlet` (owl), `pebbleback` (turtle).
   - Coral: `stripefin` (fish), `pinch_crab` (crab), `tidestar` (star), `bubble_jelly` (jelly),
     `inky_octopus` (octopus), `coral_seahorse` (seahorse), `tide_seal` (seal), `puff_blowfish` (blob),
     `manta_glider` (ray), `tusk_narwhal` (whale).
   - Others: `pine_bat` (bat), `amber_beetle` (insect), `wiggle_grub` (serpent), `spore_snail` (snail),
     `grotto_hydra` (hydra), `snow_penguin` (penguin), `ice_wyvern` (wyvern), `cloud_crane` (crane).
   The plans whose old generic shape differed most (crab, star, jelly, octopus, snail, hydra, serpent)
   are the ones the owner would have seen change; check those first.
2. **The same at phone size.** Device Simulator, the low-end phone preset used before (667 x 375), the
   same walks for at least one block of each of the four old generic families (quad, sitter, flyer,
   swimmer) and crab, star, jelly. Pass: no outline change at any distance.
3. **No switch distance left.** `PlayerScripts.IceQA:Invoke("reset")`, walk the length of a zone, then
   `IceQA:Invoke("stats")`. Pass: `pets == drawn`, `waiting == 0` once the zone settles, `builds` equals
   the blocks that streamed in or respawned (no rebuilds of blocks already drawn), `peakFrameParts <= 48`.
4. **Parts per zone.** Standing mid zone in each reachable zone, read `stats`: record `drawn`, `parts` and
   `petParts`. Expect about 818-992 ice parts per fully streamed 30-block zone (plus the neighbours'
   blocks the stream holds); `petParts / pets` near 26.
5. **Frame rate.** Low-end phone profile with a full test server if available: >= 30 FPS walking through
   a stocked zone and while crossing a gate into a zone that streams in; desktop >= 55 FPS. Record
   `peakFrameMs` and the MicroProfiler frame around the zone arrival. If the phone misses 30 FPS and the
   ice is the cause, build option (b) (`ice_lod_probe.luau --detail` has the numbers), never the generic
   silhouette.

## Open

- Other players' followers past the nearest 20 are still drawn as the generic 6-9-part silhouette in the
  pet's colour (GAME_SPEC §4 Pets drawing budget; FollowerController). That is the same kind of shape
  change at a distance; it was outside this task (ice-block visuals only). Coordinator / owner call.
