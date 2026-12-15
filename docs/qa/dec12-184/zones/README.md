# Biome dressing | WLD-02 and WLD-03

The builder tests local offsets around a prop after route and wall clearance. The pass preserves the ground height. It keeps fixed structures in place and omits a conflicting optional decoration if no offset works. The eight default layouts moved 144 items up to seven studs horizontally and omitted 17. The optimized builder in 1e896cab caches part bounds. The artist compared the geometry hashes against 7a53aac9 at the default and two alternate salts and reported no changes.

| Dressing audit | Models | Visible parts | SpatialAudit clips | NSIE over 0.6 studs | Row flags |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Offline before](before.txt) | 1639 | 12044 | 178 | 181 | 11 |
| [Offline after](final.txt) | 1622 | 11898 | 2 | 2 | 12 |
| [Play at 7a53aac9](studio.txt) | 1614 | 11992 | 2 | unmeasured | 7 |

All three had zero floating, sunk and mirrored objects. Studio used its own layout. Both remaining contacts belong to authored Grotto structures. The MushroomToad cap meets Cover at 1.4 studs. The CaveGrotto roof meets HideoutCrag at 0.72. Neither is a loose prop.

The [offline flags](rows.txt) are five groups mixing kinds under shared names and seven four-object alignments spread across 204 to 380 studs. The Studio flags are Hero in Birch, Coral, Polar and Sanctum, rock in Amber and Pine, and Polar drift. The raw reports include the density, scale and material distribution per zone.

[Live lint](r7-lint.json) returned zero across all eight zones, hub and Heartwood. [PlacementLint](r7-engine-PlacementLint.json) passed 15/15, [WorldLimits](r7-engine-WorldLimits.json) 6/6 and the [World filter](r7-engine-World.json) 83/83. This run predates the stricter test for reading the pair names. Check the raw reports above for the actual pairs.

## Blind recognition | first pass

An independent GPT-6.3 Astra reviewer saw eight shuffled entry frames with no UI, at eye height 6.5 studs in clear weather at FOV 70. This pass looks into each biome at the threshold. The reviewer did not see the key, overheads or any descriptive text. Scores out of five are palette, lighting, readability, composition, materials and mood, in order.

| Entry | Reviewer description | Zone key | Frozen | Scores | Remaining issue |
| --- | --- | --- | --- | --- | --- |
| [A](A.jpg) | Tropical coral reef | Coral | yes | 4/3/4/3/3/3 | Sparse crowns and very bright cloud |
| [B](B.jpg) | Desert quarry or mine | Amber | yes | 3/3/3/3/3/3 | Blank slab at left |
| [C](C.jpg) | Glowing mushroom forest | Grotto | yes | 4/3/4/4/3/4 | Green patches and a crystal in front of landmark |
| [D](D.jpg) | Industrial forge | Forge | weak | 3/2/2/2/2/3 | Dark route disappears and ice reads poorly |
| [E](E.jpg) | Birch meadow | Birch | yes | 3/3/4/3/3/3 | Repeated crowns, unclear destination |
| [F](F.jpg) | Golden world-tree sanctuary | Sanctum | yes | 4/4/4/3/3/4 | Crown crop and beam compete with tree |
| [G](G.jpg) | Glacier observatory | Polar | yes | 4/3/4/3/3/4 | Repeated wall texture, tree behind observatory |
| [H](H.jpg) | Evergreen forest settlement | Pine | yes | 3/3/3/3/3/3 | Tree partly hides settlement |

The same perimeter walls and road geometry repeat. The Forge entry needs another pass. The dressing-only numbers above exclude landmark, boundary and wall contacts. Full-zone inspection found a pine and a log in Pine and a tree in Polar penetrating visible scenery. Track these separately.

## Boundaries and follow-up

In [16 live attempts](walls.json) the avatar started at x ±111, speed 16, and tried to walk to ±134. Each attempt ended inside the ±119.5 inner face, with a maximum absolute x of 118.968 after 1.18 s. [Rays](r7-wall-rays.json) also probed the end walls and gate lanes. These are sampled locations.

Overheads in the same order as the entry review | [Coral](A-top.jpg) | [Amber](B-top.jpg) | [Grotto](C-top.jpg) | [Forge](D-top.jpg) | [Birch](E-top.jpg) | [Sanctum](F-top.jpg) | [Polar](G-top.jpg) | [Pine](H-top.jpg)

- [Forge after adaptation](r7-settled-1-entry-small.jpg) and its [lighting sample](r7-settled-1-entry-light2.json) confirm the low contrast.
- [NSIE on Studio geometry](r7-nsie-analysis.txt) isolates visible part contacts from the invisible boundary. Pine has 5.362 studs between a crown and ledge and 1.092 between a fallen trunk and landmark. Polar has 1.284 between a crown and ledge.
- [Offline translation counts](dy.txt) include non-rendering items in model exports. [Three salts](optnsie.txt) passed the dressing-only pair check. Alternate seeds 1 and 7 still have unrelated baseline failures in hub walkway seams, Birch lake, Amber cairn placement and bridge, and Polar crack distribution. They are excluded from the default result.
- a039bcbd corrects the Luau pattern for the literal pair separator and rejects any mismatch between reported and parsed pair counts. The old layout fails on Birch trees 11 and 27. 7a53aac9 through a039bcbd keep the same default layout.

The avatar [crossed the unlocked Birch gate](r7-gate-birch.json) from z -628 into Amber and [stopped at the terminal barrier](r7-gate-sanctum.json) around -3884.27 while aiming at -3916. Detail views of the cross-group contacts before correction | [Pine crown](r7-close-pine10-small.jpg) | [Fallen log](r7-close-log1-small.jpg) | [Polar crown](r7-close-snowPine12-small.jpg).

## Cross-group correction | d4537905

The corrected parser in a039bcbd ran 63 offline checks successfully. Studio [Seams](r7-engine-Seams.json) passed all seven including the one Play-only check skipped offline. The parser correction affects a World test only.

1e2804c4 raises the basalt value and darkens the warm road in Forge. d4537905 adds wall ledges and landmark parts to the relocation check. Loose drifts and rocks may blend into wall feet. Offsets away from walls can now reach 11 studs. [Per-prop changes](crossdiff.txt) show five more moved in the default layout with no additional removals, three removed at salt 1 and none removed at salt 7. [Cross-group NSIE](crossnsie.txt) found no unintended contacts over 0.6 studs in these 24 layouts or the two replays of the Studio contacts. The new World regression failed at Pine pine13 against ELedge6 on the old layout and passed on all three salts after the fix.

The fresh [Play dressing audit](r8-studio.txt) counted 1,614 models and 11,992 visible parts. There were zero floating, sunk or mirrored objects and the same two authored Grotto joins and seven incidental row flags as the earlier Studio run. [NSIE with visible structures](r8-nsie-analysis.txt) measured 0.000 studs of penetration for each of the three previously flagged pairs. Check the [Pine crown](r8-close-pine10-small.jpg), [fallen log](r8-close-log1-small.jpg), [Polar crown](r8-close-snowPine12-small.jpg) and [Forge overhead](r8-view-6-top-small.jpg). Rock and snow blending at wall feet remains intentional.

## Polar gate and Radiant Scar | d4537905

[Live counts](r8-scar-counts.json) from build 85 show 88 of 260 allowed face blocks. The 44 sandstone blocks use three tones. Their area near the gate is 793.875 square studs against 41.625 beyond 50 studs. The two sides reach 48 and 63 studs. The top reaches y 28.5 and the worst face offset is zero.

The crater landmark has 303 of 313 allowed parts. Across Radiant Scar there are 4 of 6 allowed lights, 8 of 10 emitters and 55 of 110 Neon parts. Shards 1 to 8 each carry the tag. The client reads its own album in SunGateController and colours the tagged parts locally. The World cases exercise zero, three and eight complete biomes. SeamMechanics and Integration offline passed nine cases including the ZON-09 rite and Sunkeeper cases with one Play-only check deferred.

## Blind recognition | second pass

Same reviewer and rubric as the first pass, with reshuffled [cameras](r8-cameras.json) in clear weather at FOV 70. The reviewer examined the full-size anonymous frames in two batches. These screenshots are smaller copies.

| Entry | Reviewer description | Zone | Frozen | Scores | Remaining issue |
| --- | --- | --- | --- | --- | --- |
| [J](J.jpg) | Tropical coral reef | Coral | yes | 4/3/4/3/3/3 | Sparse palm crowns, empty foreground |
| [K](K.jpg) | Glacier observatory | Polar | yes | 4/4/4/3/3/4 | Wall texture repeats, distant tree competes |
| [L](L.jpg) | Evergreen forest settlement | Pine | yes | 3/3/3/3/3/3 | Settlement obscured by trees, green ice blends into foliage |
| [M](M.jpg) | Birch meadow | Birch | yes | 3/3/4/3/3/3 | Repeated mint canopies and coarse gravel |
| [N](N.jpg) | Golden world-tree sanctuary | Sanctum | yes | 5/4/4/3/3/5 | Cropped crown and warm snow |
| [O](O.jpg) | Desert quarry or mine | Amber | yes | 3/3/3/3/3/3 | Blank slab in foreground |
| [P](P.jpg) | Luminous mushroom grove | Grotto | yes | 4/3/4/4/3/4 | Grass rectangles and crystal occlusion |
| [Q](Q.jpg) | Industrial forge | Forge | weak | 3/3/3/3/2/3 | Road recovered but surface still reads as stone and ice obscures pets |

At d4537905 the static check passed 579 compiles, formatting, lint, types and Rojo. World and Seams passed 64 offline with the single Play-only skip. The next Forge pass changes the exposed frozen surface to snow, retains the basalt revealed after thaw, and lightens the veined ice around the trapped pet.

## Play checks and landmark review | build 85

[World and HeartwoodWorld](r8-engine-World.json) passed 84/84, [Seams](r8-engine-Seams.json) 7/7. [PlacementLint and ConnectLint](r8-lint.json) returned zero across all ten areas. The WLD-02 review accepts the four frozen zones at this build with the readability issues in the second-pass table. The side-wall samples came from the preceding run on the same boundaries.

[SeamMechanics](r8-engine-SeamMechanics.json) passed 6/7, then [7/7](r8-seam-repeat.json) on the same code. [Five monitored trials](r8-sampling.json) with a loaded profile isolated two failures. Layouts 147587310 and 223233856 drew a single first-layer line, leaving no unlit target to test. The prize RNG does not seed this layout. e99a6eb8 sets the fixture's seed, server layout and replicated Seed to the same six-line case 113425076 before starting the rite. The rejection assertions and the production roll are unchanged.

### SCAR-02

The independent Astra review compared the archived before and after1 pairs (entry_eye, crater_rim, furrow_head, overview in C:/Noctivane/Sandbox/thaw-a-pet/scar-crater) with the [approach](N.jpg), [impact](r8-scar-crater-small.jpg), [overhead](r8-scar-crater-high-small.jpg) and [furrow head](r8-scar-head-small.jpg). Roads, lights and walls align in the archive, but exact transforms were unavailable and the old stairs obscured most of the rim. The recessed glowing basin, displaced rim and irregular airborne debris read as an impact. No unintended floating, sinking or clipping was identified. The basin looks square from above and the glow washes out core details. Two slabs at the head look nearly mirrored.

Lantern 4 sits among rocks and conifers | [Approach](r8-scar-lantern-small.jpg) | [Side](r8-scar-lantern-side-small.jpg) | [Rim](r8-scar-lantern-rim-small.jpg). The face appears through a narrow gap from the side. The [window bearing](r8-lantern-bearing.json) from the actual firebox points 17.19 degrees from west and 68.76 degrees off the crater. It meets the landmark-side WLedge9 at x -115.5. This matches the owner's build 64 direction. Scores 5/4/4/3/3/5 and qualitative review 4/5 each for impact and lantern.

### SCAR-03 | first check

[Front](r8-scar-gate-front-small.jpg) | [Elevated](r8-scar-gate-high-small.jpg) | [Left](r8-scar-gate-left-small.jpg) | [Right](r8-scar-gate-right-small.jpg) | [Reverse](r8-scar-reverse-small.jpg). Scores 4/4/4/3/3/4. Some sandstone strips appeared detached and a tan crest crossed the wall. A [probe](r8-reverse-probe-wall.json) confirmed NECrest1 from the wrong side. Build 87 leaves full-depth crests icy, checks that ledges meet the face branches and grows a stepped connection from each clump to the gate or another branch.

## Forge | third blind check at 95794691

[View V](r9-blind-6-entry-small.jpg) used the same [clear-weather camera](r9-blind-6-entry.json) as Q. The reviewer identified a frozen industrial forge or foundry from the smoke, chimneys and embers, 4/3/3/3/3/4. The silhouette competes with the dark wall, bright clouds and wide ice foreground. Controls U and W repeated P and K. Both still read as frozen, with 5/4/4/3/3/4 and 4/4/4/3/3/4. [Overhead](r9-view-6-top-small.jpg) | [Golem](r9-trapped-golem-small.jpg) | [Chick](r9-trapped-cinder-small.jpg). The snow and cyan ice separate from the dark road. The smaller bird is less legible. Placement and connectivity [lint](r9-lint.json) returned zero in all ten groups.

The world v86 offline suite passed 96 with 12 Play-only skips across World, Seams, SkillFx, Ice01, Ice02 and IceSilhouette. Static checks on 95794691 passed formatting, lint, types, compilation of 579 files and Rojo.

## Polar wall | build 87

[Front](r9-gate-front-small.jpg) | [Left](r9-gate-left-small.jpg) | [Right](r9-gate-right-small.jpg) | [High](r9-gate-high-small.jpg) | [Reverse](r9-reverse-small.jpg). The independent review gives 4/4/5/3/3/4. The reverse [probe](r9-reverse-probe-wall.json) confirms the crest is Glacier again. [Live geometry](r9-scar-counts.json) has 46 sandstone blocks across three tones in 89 face parts. Near area 781.9375 vs far 104.4375, reaches 51 and 66, top 28.5, zero face error. The branches look flush with no visible stickers or mirror. The thin connectors and rectangular loop on the left still look drawn on a grid. Keep SCAR-03 open until reviewed again.

The separate SCAR-07 review of the build 85 crater gives 5/4/4/3/3/5. The molten footprint, uneven debris and core connection are visible. Check the narrow dark mark on the near bank and the slab pair beside the ice notch. SCAR-02 requires ZON-09 before sign-off, even with the landmark evidence above.

## ICE-07 | R14 timing

Ran `lune run tools/sim/trace_sim.luau --only ice07 --check` at 8410b6a3. Each class uses 12 blocks per biome across eight biomes at full-speed heat and speed and width 1. Time is divided by the rarity factor. All five active-hand medians pass the 15% gate. The longer mouse times include travel. Revision 189 synchronizes the old ICE-07 checklist to the existing R14 revision 136 targets. The focused simulator also writes a partial economy input. The checked-in aggregate is preserved.

| Class | R14 target s | Active p10 | Median | Active p90 | Mouse median |
| --- | ---: | ---: | ---: | ---: | ---: |
| Small | 6 | 6.00 | 6.13 | 6.48 | 7.28 |
| Medium | 10 | 9.85 | 10.00 | 10.53 | 11.96 |
| Large | 14 | 13.74 | 13.99 | 14.37 | 16.68 |
| Titan | 18 | 17.69 | 18.02 | 18.41 | 21.49 |
| Core | 24 | 23.56 | 23.91 | 24.39 | 28.39 |

On v87 (95794691), the client was set to Level01 in Play at 1919 x 1079. Each image has matching setup, actual and restored JSON. Quality returned to 21 and the HUD was restored. Independent Astra review rated palette 4, lighting 4, readability 5, composition 4, materials 3 and mood 4. [Polar Medium](r9-close-q1-polar-medium.jpg) holds a compact silhouette. [Coral Titan](r9-close-q1-coral-titan.jpg) shows tentacles. [Grotto Core](r9-close-q1-grotto-core.jpg) shows a thin low animal. [Birch Small](r9-close-q1-birch-small.jpg) is the weakest against the green patch but still legible. [Quality sample](r9-close-q1-polar-medium-actual.json) | [restore](r9-close-q1-polar-medium-restored.json) | [engine](r9-engine-IceSilhouette.json).

## Radiant Scar evidence for dependent gates

- [Court](r9-tree-court-small.jpg) | [west](r9-tree-whole-left-small.jpg) | [east](r9-tree-whole-right-small.jpg) | [entry](r9-tree-scar_entry-small.jpg) | [probe](r9-heartwood.json). Independent landmark scores 5/4/5/4/3/5 in the order above. Flat canopy faces and hard edges on the light remain. Sixteen ice blocks, 384 of 2970 parts persistent, nine lights, 122 Neon and eight emitters. The shared rest check receives the area in both stocking paths. [Seam rejection](r9-pinned.json) passed five times on seed 113425076. The old random layout could have no unlit segment.
- [Crater](r10-crater-small.jpg) | [high](r10-crater-high-small.jpg) | [bank](r10-head-small.jpg). After e8d33136 the exposed strip is gone. Two high chunks remain similar. Independent scores 5/4/4/4/4/5. [Server](r9-pool-Server.json) | [client](r9-pool-Client.json). In the QA immunity control the player kept three hearts for 6.5 s. After leaving and re-entering normally, losses came at 0.52, 2.87 and 4.95 s. One death and one moltenPool hazard report, then three hearts on respawn. Local sparks and the loaded advancing sizzle ended outside.
- [Normal](r9-hallow-normal.json) moved 115 of 115, [Low FX](r9-hallow-low.json) and [server](r9-hallow-server.json) zero. [Three](r9-rays-Client-3.json), [eight](r9-rays-Client-8.json) and [zero](r9-rays-Client-0.json) album rays on the client. No lit rays on the server. OS Reduced Motion could not be toggled through the read-only property. These probes leave dependent gates open.

## R19 | Next thaw during a chase

On v89 (7e26f995), a Birch trace [entered focus](r11-beam-enter.json) with a running moss_bun. [Server](r11-beam-server.json) confirmed the reservation, one unchanged runner and zero awards. The [exit sample](r11-beam-cancel.json) retained the same runner. The reservation [cleared](r11-release.json) under R5. The later sample also has no active runner. Owner IDs in the reservation snapshots are replaced with 1.

The [engine scenario](r11-engine-CatchEngine.json) covers a full collection refusal, second release, one retry, re-opening the same prize and zero unintended coins or pets. In a separate local fixture, two valid grant notices separated by an empty notice arrived in [focus](r11-focus-small.jpg). The [timeline](r11-fifo.json) shows sproutling first, [hidden](r11-paused-small.jpg) on rapid re-entry, [resumed](r11-unpaused-small.jpg), then [pebbleback](r11-next-small.jpg). No fixture awards were written to a profile. [Reveal suite](r11-engine-Reveal.json).

One other CatchEngine check failed in that build. [Isolating AC4](r11-focus-alone.json) and [calling the engine directly](r11-focus-runtime.json) showed that the standalone Rojo place had streaming disabled. Workspace now explicitly enables streaming as specified in section 10. The standalone XML build includes the true flag.

On 6d4400cb the [client](r12-join-client.json) and [server](r12-join-server.json) both reported streaming at join. The HUD, beam, FTUE and 56 visible ice blocks loaded. [CatchEngine](r12-engine-CatchEngine.json) passed 13/13 including CAT-03-AC4 and R19. [Reveal](r12-engine-Reveal.json) passed 4/4. [Jui01](r12-engine-Jui01.json) passed 13 with two skips for the fairy reaction and banner ordering checks. The short tablet case that previously failed now clears the touch targets. The 19-suite local run passed 163 with 40 environment skips. The static check passed formatting, lint, types, 579 compiles and Rojo. Studio Play tests used isolated local data.

## SCAR-03 | Polar gate

[Earlier face](r9-gate-front-small.jpg) | [tapered face](r10-gate-front-small.jpg) | [reverse](r10-reverse-small.jpg). In the third design round the long thin connectors and rectangular loop disappeared. A follow-up audit found the exact gold missing. Restoring only [three tile colours](r12-diff.json) preserved all transforms and dimensions. The world cache compares the complete signature including colour in Kit.signature. [Live counts](r12-scar-counts.json) give 143 flush parts, 54 sandstone, four tones, zero illegal parts, peak height 28.5 and reaches 47 and 65. Near area 964.66, far 71.85. [NSIE](r12-nsie.txt) found no positive penetrations and one connected component of 23 and 31 on the respective sides. [Lint](r12-lint.json) | [reverse crest](r12-reverse-probe-wall.json).

[Final front](r12-gate-front-small.jpg) | [left](r12-gate-left-small.jpg) | [right](r12-gate-right-small.jpg) | [high](r12-gate-high-small.jpg) | [reverse](r12-reverse-small.jpg) | [World 84/84](r12-engine-World.json). Independent Astra confirmed 4/4/5/4/4/4 on the final views. The gold is visible on the right spur and below icicles. The face is denser at the gate, spreading farther east. The two runs still hint at waves from straight on, but differ in outline and reach. The reverse is clean.

The [complementary offline Jui01 test](r12-offline-Jui01-complete.txt) passed the two source checks skipped in Studio. Its two Play-only skips passed there, covering all 15 cases. The active disposable client was [muted](r12-mute.json) at the owner's request. Future test launches must start silent while this request is in effect.
