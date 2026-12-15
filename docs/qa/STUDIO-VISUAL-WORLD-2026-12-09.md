# Studio visual review: the world at BUILD_VERSION 36 (2026-12-09)

Integration 10 worktree, head 5856369. Studio `c5468cd4` (place 91425961797923), Edit mode. Read-only
review: nothing was saved or published, and no source files were edited.

## Setup and evidence

- **Code in Studio.** The Rojo plugin was connected to `rojo serve` on port 34880: Studio (PID 15800) held an
  established socket to 34880. The synced `ServerStorage.WorldBuilders.World` reads `BUILD_VERSION = 36`. The
  console still shows earlier `[Rojo-Warn] Couldn't connect` lines from before the connection was made.
- **Edit world rebuilt.** `tools/studio/rebuild-edit-world.luau` ran. Its reply was lost (the MCP call
  timed out), but afterwards `Workspace.World` reported `BuildVersion = 36`, `BuildComplete = true`, signature
  `v36;...`, and there was one `ReplicatedStorage.Shared` (the original had been restored). The place is in
  a live (Team Create) editing session, so the rebuilt Edit world is in the shared draft. It was not saved
  or published.
- **Blank viewport (root cause).** The Studio main window was minimized (`IsIconic = true`), so the
  3D view stopped rendering. Captures showed only the view cube, and wireframe mode drew nothing. After the
  window was restored (`ShowWindow SW_RESTORE`), captures rendered normally. The Device Simulator and wireframe
  toggles used during diagnosis were set back to their original state.
- **Lint and round parts** (`execute_luau`, counts only), from attributes on `Workspace.World`:
  - `LintFails = 0`;
  - 25,565 `Part`s;
  - Ball parts: 0;
  - Cylinder parts: 0;
  - SpecialMesh spheres or cylinders: 0.
- **Lighting.** The place's own settings were left unchanged: ClockTime 14.5, Brightness 2.2, with Atmosphere,
  Bloom, SunRays and ColorCorrection.
- **Cameras.** The `tools/studio/*-views.luau` formulas, `Heartwood.cameras()` (from a fresh clone of
  WorldBuilders) and the Forge and Amber cameras from `design/DECISIONS.md` were evaluated in Studio. Each was
  passed to `screen_capture` as a position and look-at point. The lava nook's pivot in Studio is
  (91, 0, -2314.8), facing +Z, the same as offline, so the DECISIONS cameras were used without mirroring.
- **Screenshot files.** Each file is
  `C:\Users\User\.claude\projects\C--Noctivane\b392d24d-9cd7-4eea-a49d-6eb8307edf7d\tool-results\mcp-plugin_roblox-agent-kit_roblox-studio-blob-<id>.jpg`.
  The table lists `<id>`.

## Result

46 views: **22 OK, 22 MINOR, 2 FAIL.**

## Defects ranked

1. **FAIL, high: Heartwood seen from the Scar entry (V38).** The star beam and its floating debris stand
   right in front of the Heartwood crown. The engine's build puts the Scar crater on the other side:
   `Landmark/LightColumn` is at x -31, z -3687, where the offline layout (and the "Heartwood west move" note)
   assumes x +31. The tree moved west to x -56 to -66. Bearings from the `scar_entry` camera (6, 7, -3448):
   - the beam is at -8.8°;
   - the crown's bounding box spans -13.9° to +1.6°.

   The beam therefore crosses the crown, which is the problem the west move was meant to fix. Play builds use
   the same engine Random as this build, so players will probably see the same layout. The crater's side has
   to be fixed (deterministic), or the tree has to be placed opposite whichever side the crater lands on. A
   ray test could not confirm the occlusion: no ray hit the tree, probably because its parts are not
   queryable.
2. **FAIL, medium-high: the Forge lava nook from the front (V42).** The frozen lava fall reads as an orange
   glass cabinet:
   - four vertical bars under a translucent salmon lintel;
   - two dark crust squares that look like they float in front of the ribbons;
   - set into a plain dark box crag.

   It does not read as frozen lava, so the owner's earlier "what is this" is still open.
3. **MINOR, medium: the Scar beam over the Heartwood from Polar's far end (V41).** In the Studio layout, the
   `polar_far_end` camera sits inside an ice block. From a raised copy (V41b, y 22), the beam is visible but
   the Heartwood crown is not: it is about 1,100 studs away and lost in the haze, so the planned silhouette
   does not read.
4. **MINOR, medium: Birch lake (V26).** The fence around the stepped lake is a smooth ring, which goes
   against the no-round-shapes direction. The lake itself is stepped.
5. **MINOR, medium: the Grotto spring (V28).** The spring is a flat purple Neon plane with no ripple or
   texture, so it does not read as liquid. The mushroom caps have hexagonal (round-reading) white spots, and
   the stems have ring discs that bulge.
6. **MINOR, medium: the echo cave (V37).** Two tall mushrooms (one blue, one pink) flank the cave mouth like
   symmetric gate posts, which goes against the no-mirrored-layout rule.
7. **MINOR, medium: the igloo door (V11).** The dark doorway fill shows as a "U" or fork shape: a light ice
   block inside the tunnel shows through the opening.
8. **MINOR, medium: the Heartwood court (V40).** The trunk reads as stacked boxes, slightly out of line,
   with visible seams. The crown's underside is a tangle of overlapping slabs. The gaps between the root
   wedges were already known and left as they are.
9. **MINOR, low-medium:**
   - **Pine gate (V07).** Encasement slab `Slab4` (top at y 4.9) fills the approach to the gate at eye
     height and buries the lantern bases. The `TimberGate` renders in a brick texture.
   - **Hub crater rim (V13).** The rim slabs overlap at the octagon's corners, leaving jagged tabs.
   - **Amber flight 2 (V33).** The bottom two treads overlap or stagger at the foot. The treads hang from one
     stringer only.
10. **MINOR, low:**
    - **V06:** the veranda deck's edge board stands proud of the deck and steps against the wall sill at the
      corner.
    - **V12:** seams and small height steps between the hub court's paving slabs.
    - **V16:** the camera is blocked by a two-box green bush that reads as plain blocks.
    - **V20:** an overlap band or seam between the stepped Coral sand-patch slabs.
    - **V21:** the Forge charred tree reads as a brick chimney.
    - **V24:** the Forge cart looks closed, with ore heaped on its lid, and a dark block clips into the
      end-stop timbers.
    - **V31:** the Pine barrier shows a doubled translucent layer with an inner rectangle, a gap under the
      lintel shows a pink block behind it, and the lintel uses the Grass material.
    - **V32:** a vertical seam line in the Polar barrier sheet.
    - **V34:** the Pine crag's back is half hidden by encasement `Slab2`.
    - **V35:** the Grotto crag's back is a flat near-black silhouette.
    - **V43:** the inside of the lava nook is very dark: the embers' warm light does not show, and the kettle
      reads as a watering can.
    - **V44:** the Forge icicles read as matte flesh-pink plastic, not orange ice.
    - **V45:** the flat pale zig-zag snow slabs, and one lilac "S"-shaped slab, read as abstract paper
      shapes.

No floating props and no Ball or Cylinder parts were found. The Pine house is Japanese in style and reads at
player scale. The kettle hangs over the irori: both are at local (2.0, -0.6), and the kettle's bottom is 1.9
studs above the coals.

## Verdict table

| # | View | Verdict | Note | `<id>` |
|---|---|---|---|---|
| V01 | pine.house:front | OK | Japanese house reads at player scale; translucent slabs are the landmark's `Encased` (intentional) | 1796825023448-fkk8td |
| V02 | pine.house:door | OK | noren, scroll, tatami, low table | 1796825031812-s58x28 |
| V03 | pine.house:side | OK | gable, veranda, wood stack | 1796825034895-ghz2j7 |
| V04 | pine.house:in | OK | irori, cushions, step chest | 1796825042363-jr0f59 |
| V05 | pine.house:in2 | OK | kettle over the irori (measured) | 1796825051177-r149xc |
| V06 | pine.house:joints | MINOR | deck edge board raised; steps against sill | 1796825082644-hschhu |
| V07 | pine.gate:eye | MINOR | Slab4 fills the approach; brick-textured timber gate | 1796825089877-l65zzo |
| V08 | polar.bridge:foot | OK | stair, rails, deck | 1796825114208-fjtjtg |
| V09 | polar.bridge:deck | OK | eyepiece, desk, chart | 1796825117292-okhtaq |
| V10 | polar.bridge:chair | OK | dark framing | 1796825121508-kugd68 |
| V11 | polar.igloo#1:eye | MINOR | U-shaped dark door fill | 1796825128975-jbratu |
| V12 | hub.court:eye | MINOR | paving seams and steps | 1796825135127-r6dr3b |
| V13 | hub.crater:floor | MINOR | rim slab corner overlaps | 1796825142050-v5h0s6 |
| V14 | hub.tower:core | OK | stepped core | 1796825147060-nf0qoz |
| V15 | hub.warm:high | OK | stepped green field | 1796825150422-eewf8w |
| V16 | pine.patch:eye | MINOR | blocked by a plain-box bush | 1796825154409-l9i37l |
| V17 | pine.pond:eye | OK | stepped frozen pond, reeds | 1796825160808-sxydv8 |
| V18 | pine.bend:eye | OK | clean mitre | 1796825165441-6nyo7e |
| V19 | coral.pond:eye | OK | | 1796825168558-aspzdw |
| V20 | coral.patch:eye | MINOR | sand slab seam band | 1796825173508-xh996z |
| V21 | forge.pond:eye | MINOR | charred tree reads as brick | 1796825179108-u54j0i |
| V22 | forge.bend:eye | OK | clean joint | 1796825184390-djtolu |
| V23 | forge.sheave:eye | OK | octagonal sheave sits on the beam | 1796825188990-4jw0ol |
| V24 | forge.cart:eye | MINOR | closed cart; block clips end stop | 1796825194040-7wif20 |
| V25 | amber.wheelbarrow:eye | OK | | 1796825200057-ie11f7 |
| V26 | birch.lake:high | MINOR | round fence ring | 1796825204991-cvte7z |
| V27 | coral.pool:eye | OK | stepped rock pool, starfish | 1796825209675-kp7anl |
| V28 | grotto.spring:eye | MINOR | flat Neon "liquid", round spots, ring discs | 1796825214022-yefq2n |
| V29 | polar.obs:floor | OK | framing too tight (planks only) | 1796825220154-t1mtjf |
| V30 | polar.obs:globe | OK | cube globe fits the blocky style | 1796825224739-qmhjqd |
| V31 | pine.barrier:eye | MINOR | doubled sheet, lintel gap, grass lintel | 1796825230122-rs3930 |
| V32 | polar.barrier:eye | MINOR | sheet seam line | 1796825238473-4wdlnr |
| V33 | amber.flight2:foot | MINOR | treads overlap at foot, one stringer | 1796825243505-v5oqka |
| V34 | pine.crag:back | MINOR | half hidden by Slab2 | 1796825251620-3f5vm3 |
| V35 | grotto.crag:back | MINOR | flat near-black silhouette | 1796825258238-56krn3 |
| V36 | sec.owlHollow:eye | OK | crag mouth, mossy log | 1796825264653-ks96uy |
| V37 | sec.echoCave:eye | MINOR | symmetric mushroom pair at the mouth | 1796825269853-eho6a2 |
| V38 | heartwood scar_entry | FAIL | beam and debris cross the crown (crater mirrored to x -31) | 1796825274938-js4t50 |
| V39 | heartwood_gate | OK | tree reads well; crown greyed by haze | 1796825305719-a0gwjt |
| V40 | heartwood court | MINOR | trunk box seams, messy crown underside | 1796825310384-13gpva |
| V41 | heartwood polar_far_end | MINOR | camera inside an ice block; V41b (raised): crown not visible through haze | 1796825315267-dr64ag, 1796825320102-yrwqbd |
| V42 | forge lava nook front | FAIL | reads as an orange glass cabinet, floating dark squares | 1796825328518-i5lyc3 |
| V43 | forge lava nook inside | MINOR | very dark; kettle reads as watering can | 1796825333982-0d9zug |
| V44 | forge east icicles | MINOR | matte flesh-pink, not orange ice | 1796825338434-oolh5c |
| V45 | forge overview | MINOR | abstract flat zig-zag slabs | 1796825342534-9v0vdz |
| V46 | amber overview | OK | organic clumps, quarry reads | 1796825349134-p2thyb |

## Images for the owner

- Pine house: V01 `1796825023448-fkk8td`.
- Heartwood from the Scar entry: V38 `1796825274938-js4t50`, which shows the FAIL.

## Next step

- Fix the Scar crater's side (or place the tree relative to it), then capture V38 and V41 again.
- Rework the lava fall's look (V42).
- Triage the medium MINORs: 4–8 in the ranking above.
