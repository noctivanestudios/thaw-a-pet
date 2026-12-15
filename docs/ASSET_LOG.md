# Asset log

## 2026-12-15 | Five-star forms imported from Blender

[Five-star forms](../assets/models/FiveStarForms.luau.meta.json): the owner-approved FiveStar scenes from
`C:/Noctivane/Sandbox/thaw-a-pet/giant-review/Blender/FiveStar/` (2026-12-14 entry below), with 23
reworked forms from `C:/Noctivane/Sandbox/thaw-a-pet/fivestar-fix/` (`tools/fivestar/overrides.txt`; 5 of
them as budget copies in `C:/Noctivane/Sandbox/thaw-a-pet/fivestar-budget/`, report `REPORT.md` there), now
drive the five-star look of 120 species in game. The other 49 have 41 to 56 meshes, over the forty-part
budget without a change the budget pass could make invisibly, and keep the procedural five-star form
(list in `docs/PETBUILDER.md`, "Five-star forms").

- Source and rights | Noctivane originals, studio-made Blender block scenes on the game's own base forms.
  No new external asset, mesh, texture, upload or purchase. Each data module header lists every
  species' scene file and its SHA-256 prefix.
- Pipeline | `tools/fivestar/build.py` reads the scenes with Blender in background mode, fits every mesh
  as a native Block or Wedge and writes `src/shared/PetParts/FiveStarData/` (generated). Base scenes:
  168 of 169 equal the live base; Howl Wolf's differs only by a uniform 0.0023-stud shift.
- Review | Scene and in-game renders side by side: `C:/Noctivane/Sandbox/thaw-a-pet/fivestar-import/`
  (`index.md`, `sheets/`, `pages/`), linked to the archive final renders. Studio visual check pending.
- Budget copies | Aurora Leviathan, Axolotl King, Coal Piglet, Ripple Otter, Sunpatch Lynx: hidden boxes
  removed, hidden-join merges, minimal detail; before/after renders and pixel differences in
  `C:/Noctivane/Sandbox/thaw-a-pet/fivestar-budget/renders/<id>/`. The source scenes are unchanged.

## 2026-12-14 | Public pet collection | Separate Blender studies

The owner rejected both the old five-star silhouette recipes and the first faceted studies. The replacement artwork is stored locally under `C:/Noctivane/Sandbox/thaw-a-pet/giant-review/Blender/`. Open [the comparison gallery](file:///C:/Noctivane/Sandbox/thaw-a-pet/giant-review/Blender/index.html) for paired editable files and matching views. The binaries are outside Git and Rojo. Their local relative preview paths depend on the sibling Archive tree.

- Source and rights | Noctivane originals. Normal-colour base snapshots from `Archive/2026-12-14/Art/gallery212/scarab-final/Older.json`. The 169 public species exclude the private Heartwood avatar and the shelved Mimic Crate.
- Authoring | Individually authored static block placements and transforms in local USD or scene data, assembled and saved as editable meshes in Blender. Automation transfers scene data, renders the comparisons and checks geometry. There is no runtime generation of these replacements, no new external asset, upload, purchase or public game change.
- Review | Inspect the actual silhouette and expression at card size. Give each change a visible purpose tied to the species. Reject arbitrary head props, rods spliced onto wings or tails, obscured eyes, broken contacts and details that read as other body parts. Preserve the original files under Base. Changes to the FiveStar file invalidate the visual decision until rechecked. Per-file review evidence lives in `Archive/2026-12-14/Art/evo213/final-validation/`. The historical assets below remain the previous runtime implementation.

## Avatar of Heartwood | 2026-12-14 | Solar halo

[Private companion](../assets/models/HeartwoodAvatar.luau.meta.json). Replaced four intersecting head panels with a solid Neon sphere and two golden rims. The moving model uses one locked additive emitter with the bundled Roblox sprite `rbxasset://textures/glow.png`. No import, new asset ID, global lighting change or upload. [Checks and visual limitations](qa/2026-12-14-heartwood-halo.md).

## Five-star silhouettes and flight (2026-12-14)

The final star combines the original species recipe with silhouette changes before bounds, variant colour and exhibit fit. Native geometry and motion are Noctivane originals. No imports, new uploads or paid dependencies. The offline inspection gallery contains separate stills of both forms. Surface engravings, live particles and engine lighting require a Studio pass.

- [104 Common through Epic](../assets/models/AscendedWild.luau.meta.json)
- [18 Legendary](../assets/models/AscendedLegend.luau.meta.json)
- [14 Mythic](../assets/models/AscendedMyth.luau.meta.json)
- [14 Celestial](../assets/models/AscendedCelestial.luau.meta.json)
- [19 Divine and Transcendent](../assets/models/AscendedApex.luau.meta.json) and [seven pairs of extended wings](../assets/models/ApexWings.luau.meta.json)
- [Private follower](../assets/models/HeartwoodAvatar.luau.meta.json) with articulated leaf fans, wrists, arms, torso and flared skirt. The owner preview uses the static sculpture. Only the summoned assembly has joints.

## Giant guardians and Avatar of Heartwood (2026-12-14)

[Divine](../assets/models/PlansDivine.luau.meta.json) and [Transcendent](../assets/models/PlansAscendant.luau.meta.json) are nine original native designs using 39 or 40 primitives each. [Avatar of Heartwood](../assets/models/HeartwoodAvatar.luau.meta.json) is a private server-built sculpture with three pairs of gold wings, wood tones and a radiant crown. All geometry and materials are authored for Noctivane. Owner reference used for direction only. No imported game assets, paid uploads, external textures or third-party geometry. Blender used for inspection. The final avatar uses the Heartwood bark and foliage palette, a fully obscured face and relaxed arms.

- [Star Mammoth and Solar Phoenix](../assets/models/PlansCelestial.luau.meta.json)
- [Star Koi Dragon](../assets/models/PlansKoi.luau.meta.json)
- [Caldera Titan, Thorn Regent, Abyss Lantern and Astrolabe Crane](../assets/models/PlansElder.luau.meta.json)
- [Ember Cerberus, Moonveil Ray, Thunder Ibex and Sundial Mantis](../assets/models/PlansFirmament.luau.meta.json)
- [Pale Crown Wyrm, Aurora Jelly, Auric Scarab and Chime Hare](../assets/models/PlansTempest.luau.meta.json)
- [Eye of NØ//13](../assets/models/PlansVeil.luau.meta.json)
- [Details for 18 existing Legendary pets](../assets/models/LegendaryDetails.luau.meta.json)
- [Details for 14 existing Mythic pets](../assets/models/MythicDetails.luau.meta.json)
- [Details for the other eight Celestial pets](../assets/models/CelestialDetails.luau.meta.json)
- [Five-star inlays for 65 Legendary and above](../assets/models/FinalInsignia.luau.meta.json)

## Kilncoil and pet silhouettes (2026-12-13)

[Kilncoil](../assets/models/Kilncoil.luau.meta.json) uses a six-link furnace body, copper spindles and a rudder. Its native rig combines the flyer hover with a travelling wave. The related catalogue pass adjusts silhouettes on existing Noctivane recipes. All geometry, motion and finishes are original. No external asset IDs, textures or paid services. The Blender renders are inspection images only. The source of the in-game models is PetBuilder.

## Store capture candidates (2026-12-13)

Noctivane in-game screenshots from a local Birch playtest at b6f98f10. The [manifest](../art/marketing/candidates/manifest.json) records the files and SHA-256 digests under `C:/Noctivane/Assets/Generated/thaw-a-pet/marketing/2026-12-13`. Raw captures, crop and grading notes, and both visual reviews remain there. No paid generation, third-party art imports, uploads or new asset IDs. The avatar in Trace requires commercial rights confirmation or replacement before use. All three images await owner selection.

## Event ice and fracture profiles (2026-12-13)

Original Noctivane geometry and effects. The client builds a 13-part heat reactor and a 16-part radiant blossom from native parts. See [asset metadata](../assets/models/EventIceContents.luau.meta.json). The four cut profiles and new outlines (including the original parasol) use procedural coordinates from FractureCuts and SeamShapes. Existing species use their existing models. No third-party files, uploads or new IDs.

## Princess Boris (2026-12-12)

Original Noctivane model and palette, built from 40 native Roblox parts in
`src/shared/PetParts/PlansHeroine.luau` (`briar`). No external downloads, textures,
scripts or paid assets. Internal provenance at
`C:/Noctivane/Assets/Generated/thaw-a-pet/models/sir-briar-v1/sir-briar.json.meta.json`.

## Aurora textures (2026-12-03)

Source: original procedural, Noctivane (`tools/gen_aurora_textures.py`, pure Python, no AI generator, no downloads).
Local files: `art/textures/aurora/aurora_ribbon.png` (pleated ribbon, 128x512, image x across the beam, y along it),
`art/textures/aurora/aurora_glow.png` (smooth glow layer). RGB is premultiplied by alpha (the beam is additive).

Used by `src/client/Effects/Aurora.luau`, ids in `src/shared/Config/AuroraData.luau` since the 2026-12-04 rework (final, uploaded to the studio group 71348443 via Open Cloud, assetType Image):

| File | Asset id | Notes |
| --- | --- | --- |
| aurora_ribbon.png (v5, round 2) | 81749715748773 | original procedural, Noctivane; final (soft lower edge, broad rays, violet veil) |
| aurora_glow.png (v5, round 2) | 83047235856337 | original procedural, Noctivane; final |
| aurora_ribbon.png (v4) | 106695761582407 | superseded by v5 |
| aurora_glow.png (v4) | 111877982095155 | superseded by v5 |

Earlier iterations, uploaded while finding the beam texture axes and blend, no longer used (kept for the record; delete in the Creator Dashboard if wanted):

| Asset id | What |
| --- | --- |
| 125630947251571, 136422299279408 | v1 pair, uploaded to the user account with the Studio upload tool; the experience (group-owned) has no permission to use them |
| 115799644706296 | v1 ribbon uploaded as assetType Decal (wrong type for Beam.Texture) |
| 109659839954634, 92434159313891 | v1 pair as Image on the group, texture axes transposed |
| 71291061241706, 135268771782184 | v2 pair, premultiplied, axes still transposed |
| 91740972251597, 126515442296653 | v3 pair, correct axes, narrower colour range |

Why the group upload: assets uploaded by `upload_image` belong to the user and the experience cannot load them
("The experience doesn't have access permission to use asset id ..."); `asset-permissions:write` is not granted to the MCP.
EditableImage was tried first (runtime-generated texture) but needs the experience Security setting "Allow Editable Images",
which is off. Files were staged in `C:/Noctivane/Sandbox/thaw-aurora-upload/` (approved upload directory) for the Open Cloud upload.

## MAT-01 pilot: Studio Material Generator (2026-12-03), unused

One `generate_material` call ("TapSnow", base Snow, organic) made 4 candidate MaterialVariants with 4 maps each, uploaded by Studio to the **user account**. The group-owned experience cannot load them ("User is not authorized to access Asset"; in Edit too they render flat), so they were removed from MaterialService and are not used. Ids (colour / normal / roughness / metalness):

| Variant | Maps |
| --- | --- |
| TapSnow | 137085717403098, 87441153285619, 101009060749549, 70679569469657 |
| TapSnow1 | 137672392950738, 73531452001300, 84969645397629, 97097996093488 |
| TapSnow2 | 123002465589258, 134978224910619, 72300589909595, 71505073501801 |
| TapSnow3 | 106300082138446, 129618080941291, 93230150042607, 113531410239795 |

## MAT-01 texture palette (2026-12-03), in use

Source: free Creator Store model **"Stylized Handpainted Materials"**, asset 13591987222, creator NicCrimson,
https://create.roblox.com/store/asset/13591987222 ("A set of handpainted stylized PBR materials containing 16 generic
textures"). Licence: free Creator Store asset, used under the Roblox Terms of Use for Creator Store assets in Roblox
experiences; no other licence stated. No scripts in the model (checked in quarantine `ServerStorage.NV_Quarantine`).
Owner decision 2026-12-03: take ready-made commercially usable textures instead of making our own.
Loads in this group-owned experience in Play: no "not authorized" errors (sourcing agent and MAT-01 runs).
Map pixel sizes were not readable: EditableImage is refused for another creator's asset and the asset delivery
API needs the `legacy-asset:manage` scope, which is not granted (MAT-01 debt).

MAT-01 licence check (2026-12-04, owner asked "check there are no licence restrictions"):
- Asset metadata (MarketplaceService:GetProductInfo, Studio, 2026-12-04): "Stylized Handpainted Materials",
  creator NicCrimson (individual user, not verified), IsPublicDomain true (free, distributed on the Creator Store),
  created 2023-05-29, updated 2023-08-15. Description: "A set of handpainted stylized PBR materials containing 16
  generic textures that can be used for any building scenario." No licence, credit or restriction text.
- Roblox Creator Docs, Asset privacy (fetched 2026-12-04): an Open Use asset "Any creator or game can use"; the
  maps load in this group-owned experience without a permission grant, so they are Open Use.
- Not confirmed: the Roblox Terms of Use text itself (en.help.roblox.com refuses automated reads, HTTP 403); read it
  in a browser at roblox.com/info/terms (Creator Terms) if exact wording is needed.
- Limits we follow: use the maps only inside Roblox experiences; do not export them for off-platform art (ads,
  store renders made outside Roblox); in-game screenshots and gameplay video are fine.
- Residual risk: the uploader is not verified and the original authorship of the images cannot be proven. If the
  assets are moderated or taken down, the maps stop loading (what Roblox then draws for the variant is not tested). Replacement would be another vetted pack or CC0 textures uploaded by the studio group.

Eight variants (`materials/*.model.json`, synced into `MaterialService.Palette`); metalness maps dropped.

| Variant | Base | Pack variant | Colour / normal / roughness | StudsPerTile (round 2: smaller tiles, owner: brick on the pens looked blurry) |
| --- | --- | --- | --- | --- |
| TP_Snow | Snow | Snow | 13570949219 / 13570866153 / 13570906951 | 10 |
| TP_Grass | Grass | Grass | 13521506749 / 13521505756 / 13569545271 | 4 |
| TP_Glacier | Glacier | Ice | 13569650744 / 13547950083 / 13547973344 | 12 |
| TP_Rock | Rock | Stone (round 3; Iron before) | 13571522261 / 13571523485 / 13573295243 | 6 |
| TP_Sandstone | Sandstone | Concrete | 13584435753 / 13584398994 / 13590893883 | 6 |
| TP_Brick | Brick | Stone Bricks | 13590132669 / 13590133274 / 13590133725 | 1 |
| TP_Cobble | Cobblestone | Cobblestone | 13520497745 / 13520574529 / 13520470567 | 1.5 |
| TP_Wood | Wood | Planks | 13590415218 / 13590416219 / 13590423899 | 3 |

Aurora candidates from the same sourcing pass (none in use yet; quarantined, scripts removed):
4556126742 "Aurora Borealis / Northern Lights" (TheRisingTides, beams, author note "use however you want"),
7996499217 "Aurora Sky / Nothern Lights" (NawBludTrippin, skybox), 134743810580896 "Aurora Sky" (DeathBy_SnSNu, skybox).

## Thaw sounds (2026-12-04, spec rev 66, TRC-01): verified in Studio

Free Creator Store audio used by id (zero-paid policy: no upload, no Open Cloud quota), found with the roblox-sfx
skill's unauthenticated toolbox search (`art/audio/thaw_sfx_spec.json` -> `art/audio/thaw_sfx_candidates.json`).
Studio probe 2026-12-04 (`art/audio/probe.lua`, then `art/audio/report.lua`, Edit mode of the test place): all 15
candidates loaded (`IsLoaded` true). Gates: loaded, `TimeLength` > 0 and inside the role's band in the spec file
(sizzle 0.8–8 s, crackle 0.1–1.2 s, shatter 0.3–2.5 s). The first picks, chosen by their listed lengths, measured
outside their bands (13.899 s, 1.738 s and 3.023 s) and were replaced by in-band candidates. Licence: free Creator
Store audio, used by id inside Roblox.

| Role | Asset id | Name | Creator | Listed length | Measured (TimeLength) | Use |
| --- | --- | --- | --- | --- | --- | --- |
| thaw_sizzle | 9065756741 | sizzle sfx | darkenweb (verified creator) | 6 s | 6.072 s | looped, eased with the heat (volume 0.22) |
| ice_crackle | 76785701534748 | ice crystals cracking into a heavy frozen shockwav | SuperUtochka (verified creator) | 1 s | 1.022 s | one-shot, pitch ±12 %, at most one per 0.22 s (volume 0.3 × 0.6–1.0) |
| ice_shatter | 122218831341898 | Ice Break Sound Effect | jacquenzotonin (verified creator) | 1 s | 1.045 s | one-shot on the crack (volume 0.55) |

Other measured candidates (all loaded): sizzle 4772620521 "Steam Hiss" 5.224 s (in band, the fallback), 9114858178
13.899 s, 9114858364 13.195 s, 9114542867 39.776 s; crackle 1571353871 1.738 s, 140692325552736 1.437 s, 9114858583
4.047 s, 112737750172501 2.847 s; shatter 104849421436739 1.437 s and 109709695663318 0.649 s (both in band),
9125610574 3.023 s, 9118763343 4.288 s. Nobody has listened to them yet: the owner's ear check is open.

Play-mode envelope 2026-12-04 (`PlaybackLoudness` every 0.05 s, client of the test place; max per eighth of the
file): sizzle 76,69,66,62,53,54,67,48 (an even bed, loops without a gap in level); crackle 84,199,147,18,1,0,0,0
(a short crack, done in about 0.5 s); shatter 0,294,367,344,227,65,43,27 (loud, quiet for its first ~0.12 s). The
shatter now starts at 0.1 s (`SoundBank.start`): audible 0.03–0.05 s after `Play` instead of 0.12–0.135 s.
Fallback "Steam Hiss" 4772620521: 84,55,35,29,15,8,5,2 (fades out, a worse loop than the pick).

## Feel sounds and pet voices (AUD-01, PSND-01): verified in Studio 2026-12-05

**Spec rev 132 (2026-12-08): the 57 `voice_*` rows below (and the 5 unfilled roles) are no longer in the game** (owner: no per-pet sounds;
`Config/PetVoices` and the voice tooling `art/audio/voice_*`, `requery_voices.py`, `loudness_probe.lua` were deleted;
they are in git history up to main d7c4398). The rows stay as the record of what was probed. The feel rows are
unchanged; `pet_follow` and `pet_show` are now the only pet sounds (Follow and Base).

Free Creator Store audio used by id (zero-paid policy: no upload, no purchase, no Open Cloud quota), found with
the roblox-sfx skill's unauthenticated toolbox search (`art/audio/build_feel_candidates.py`, IP/meme/game-name
blocklist, licensed libraries scored up). Licence: free Creator Store audio, used by id inside Roblox.

Studio probe 2026-12-05 (Edit mode, test place 91425961797923): feel 289/289 candidates loaded
(`art/audio/feel_probe/report.txt`), voices 283/283 loaded (`art/audio/voice_probe/report.txt`). One bounded
re-query round for the 11 voice roles whose candidates all measured outside the band (`art/audio/requery_voices.py`,
45 found, 13 dropped by name as not an animal call or naming another game, 32 probed, all loaded:
`voice_probe/requery_report.txt`; merged `voice_probe/report_all.txt`). `pick.py` gates (loaded, TimeLength > 0, in
band): feel 51/51 roles, voices 57/62. Unfilled, kept silent (`verified = false`): `voice_yip_1` (the yip family
falls to its next proven clip), unique `obsidian_drake`, `beluga`, `ice_wyvern`, `lanternwhale` (a unique voice
never borrows). Every candidate of those measured too long (2.0-8.8 s against 0.15-1.2 / 0.3-2.0 s).

Loudness (Play client, 2026-12-05): `PlaybackLoudness` ignores `Sound.Volume` (the catch pop read 222 at Volume 1,
0.3 and 0.05), so the peaks below are raw levels. Voices: `voice_probe/loudness.csv`; each clip's gain keeps
raw peak x gain x 0.9 (huge size level) at 0.8 x the catch pop's raw peak x its bank volume 0.55 (= 98).
Feel: `feel_probe/loudness.txt` (music sampled 3 s from 20 s in). Nobody has listened yet: owner listening tour open
(PSND-01-AC5, `docs/notes/FEEL.md` step 9). Fixes R4 (2026-12-05): 21 feel volumes moved onto the loudness band
(`docs/notes/FEEL.md` "Loudness band"; same ids); the "x volume" column is raw peak x the new volume.

| Role | Asset id | Name | Creator | Listed | Measured (TimeLength) | Peak (PlaybackLoudness) | Use |
| --- | --- | --- | --- | --- | --- | --- | --- |
| ui_tap | 15675059323 | Roblox_UI_Bright_Click | Roblox | 0 s | 0.371 s | 211.9 raw, 85 x volume | volume 0.4 |
| ui_open | 86461552679031 | sfx_ui_pop_open | 18520214141 | 0 s | 0.220 s | 325.9 raw, 85 x volume | volume 0.262 |
| ui_close | 131923350029101 | Ui close sfx | Ayanami_Aik0 | 0 s | 0.235 s | 63.1 raw, 31 x volume | volume 0.485 |
| ui_reject | 133524165818565 | UI error | WillShockwave | 1 s | 0.570 s | 250.7 raw, 75 x volume | volume 0.3 |
| ui_toast | 106553517979212 | UI Notification | CoreCraft Studio | 1 s | 0.970 s | 259.0 raw, 78 x volume | volume 0.3 |
| coin_collect | 135483737426662 | Coin Collect | G00byBBQSauce | 1 s | 0.874 s | 78.7 raw, 35 x volume | volume 0.45 |
| purchase_ok | 9113728049 | Cash Register 2 (SFX) | ProSoundEffects | 2 s | 1.717 s | 121.7 raw, 61 x volume | volume 0.5 |
| upgrade_buy | 130205410039745 | upgrade | mincarf1412 | 1 s | 1.067 s | 127.9 raw, 64 x volume | volume 0.5 |
| daily_claim | 85293451280295 | Treasure chest opening 2 | EpixTrollofEpicness | 1 s | 1.200 s | 216.2 raw, 108 x volume | volume 0.5 |
| title_unlock | 113307491257691 | achievement-unlocked | DevMakerN30 | 3 s | 2.938 s | 328.9 raw, 122 x volume | volume 0.371 |
| milestone | 95995953662374 | Book Page Turn 12 | baba_kakat | 1 s | 0.679 s | 39.2 raw, 31 x volume | volume 0.78 |
| zone_unlock | 138190748214493 | gold magic | Duckzrulz55 | 2 s | 2.136 s | 286.6 raw, 122 x volume | volume 0.426 |
| barrier_melt | 122276495774142 | cinematic-whoosh-wind-sound-effects_8N4S9ADA | WatameEnjoyer | 2 s | 2.300 s | 423.9 raw, 122 x volume | volume 0.288 |
| zone_bounce | 131916027000817 | Boing | PS_11122 | 1 s | 0.533 s | 106.9 raw, 43 x volume | volume 0.4 |
| pet_follow | 127044427614984 | cute-pop-jue-ding-botanwoya-su-45 (1) | zwezyx | 1 s | 1.008 s | 182.3 raw, 73 x volume | volume 0.4 |
| pet_store | 9117019114 | Mouth Poof Blowing A Burst Of Air 7 (SFX) | ProSoundEffects | 1 s | 0.707 s | 89.4 raw, 36 x volume | volume 0.4 |
| pet_show | 9114175929 | Drip Plop Series Of Dribbles 5 (SFX) | ProSoundEffects | 1 s | 0.536 s | 66.4 raw, 31 x volume | volume 0.461 |
| pet_evolve | 114909571211051 | Simple Magic Transform Crystal Appear (SFX) | GleonoffG | 3 s | 3.065 s | 181.6 raw, 100 x volume | volume 0.55 |
| pet_release | 136068369137558 | Interloper Wind Chime 2 | okhandokhand | 1 s | 1.045 s | 28.0 raw, 31 x volume | volume 1.092 |
| pet_rename | 5349268369 | writing sound | MlgArcOfOz | 1 s | 0.655 s | 235.8 raw, 94 x volume | volume 0.4 |
| pet_lock | 9116175991 | Keys In Padlock 1 (SFX) | ProSoundEffects | 1 s | 0.679 s | 25.2 raw, 31 x volume | volume 1.213 |
| net_swing | 12222200 | swoosh.wav | Roblox | 0 s | 0.202 s | 109.9 raw, 49 x volume | volume 0.45 |
| catch_pop | 137273815815490 | bubble-pop-100784 | ConfigService | 1 s | 0.672 s | 222.3 raw, 122 x volume | volume 0.55 |
| reward_jingle | 85785590079852 | Part Answer Correct | Gavboy1411 | 1 s | 0.633 s | 64.5 raw, 31 x volume | volume 0.474 |
| runner_escape | 9120972321 | Wood Whoosh Slicing Air Quick Swings 4 (SFX) | ProSoundEffects | 1 s | 0.561 s | 124.4 raw, 56 x volume | volume 0.45 |
| runner_vanish | 130845581077634 | teleport | SLASH43415 | 1 s | 0.901 s | 417.1 raw, 122 x volume | volume 0.293 |
| refreeze | 9125611419 | Ice Freeze Large Piece Crackles Liquid Nitro (SFX) | ProSoundEffects | 2 s | 2.474 s | 573.6 raw, 122 x volume | volume 0.213 |
| chase_start | 9043714277 | Stepping Into Action - Sting 1 | APMOfficial | 3 s | 2.586 s | 292.4 raw, 117 x volume | volume 0.4 |
| reveal_build | 16480577565 | Audio/Roblox_Pinball_8Bit_Riser_04 | Roblox | 3 s | 2.924 s | 325.2 raw, 122 x volume | volume 0.375 |
| reveal_t1 | 9126073001 | Synth Sparkle Tone High Pitch Bell Tone Ding (SFX) | ProSoundEffects | 1 s | 1.163 s | 209.2 raw, 94 x volume | volume 0.45 |
| reveal_t2 | 9126076030 | Synth Sparkle Tone High Pitch Tone Burst Pin (SFX) | ProSoundEffects | 1 s | 0.878 s | 133.1 raw, 92 x volume | volume 0.689 |
| reveal_t3 | 119016565572502 | Monty-2026-10-24-22-16-[aggressive-triumph]-HAH!-B | Hyperl10 | 4 s | 3.918 s | 451.3 raw, 104 x volume | volume 0.23 |
| reveal_t4 | 124680240893725 | heavenly choir lomando | docBeaks | 6 s | 5.950 s | 674.0 raw, 122 x volume | volume 0.181 |
| reveal_new | 135582904594829 | ITEM_discover | AL_phaOmega | 2 s | 1.714 s | 319.9 raw, 122 x volume | volume 0.382 |
| rare_banner | 138718776377217 | Announcement Chime | Flare Studio (Flare Works) | 2 s | 2.206 s | 379.1 raw, 122 x volume | volume 0.322 |
| festival | 9117240797 | Party Horn 6 (SFX) | ProSoundEffects | 1 s | 1.341 s | 52.7 raw, 31 x volume | volume 0.581 |
| glint | 89158847916952 | Twinkle | Asterty2 | 1 s | 0.816 s | 38.3 raw, 31 x volume | volume 0.799 |
| weather_gust | 74818885604525 | Woosh - Fast - Gust - Wind - Swing - Dash | lorenzosaudiostash | 1 s | 1.159 s | 391.7 raw, 122 x volume | volume 0.312 |
| step_snow | 108480745011651 | Snow footstep sound | Jpkard | 0 s | 0.470 s | 32.5 raw, 10 x volume | volume 0.3 |
| step_ice | 107494638156040 | Ice Footstep | Alexander366352wewq | 0 s | 0.496 s | 70.2 raw, 21 x volume | volume 0.3 |
| step_wood | 92705710431057 | footstep wood 3 | Robloxmastermanyay | 0 s | 0.394 s | 126.3 raw, 38 x volume | volume 0.3 |
| step_stone | 140594308250996 | Stone Footstep 5 (SFX) | YuvoNet | 0 s | 0.495 s | 146.7 raw, 44 x volume | volume 0.3 |
| music_hub | 110213752893002 | Quiet Winter Hours | DistrokidOfficial | 139 s | 139.160 s | 383.7 raw, 115 x volume | volume 0.3, looped |
| music_birch | 132498302943240 | Forest Calm | DistrokidOfficial | 205 s | 204.640 s | 192.8 raw, 58 x volume | volume 0.3, looped |
| music_amber | 130407695803040 | Zero Gravity Warm Synth Ambient Music | DistrokidOfficial | 163 s | 163.086 s | 431.3 raw, 129 x volume | volume 0.3, looped |
| music_coral | 129764398369997 | Dreamy Underwater Reading Ambient Texture | DistrokidOfficial | 154 s | 153.966 s | 355.2 raw, 107 x volume | volume 0.3, looped |
| music_pine | 103489076857340 | Snowy Pine Forest | DistrokidOfficial | 383 s | 383.418 s | 233.1 raw, 70 x volume | volume 0.3, looped |
| music_forge | 122506201887255 | Ambient Pads & Deep Sub Bass Calm | DistrokidOfficial | 117 s | 116.574 s | 452.1 raw, 136 x volume | volume 0.3, looped |
| music_grotto | 100204426017026 | Cave Resonance (Ambient Sleep) | DistrokidOfficial | 205 s | 204.800 s | 246.0 raw, 74 x volume | volume 0.3, looped |
| music_polar | 89189476598875 | The Road Narrows (Arctic Ambient) | DistrokidOfficial | 275 s | 274.840 s | 217.3 raw, 65 x volume | volume 0.3, looped |
| music_sanctum | 120171168442323 | Ethereal Ambient Arpeggios & Soft Piano | DistrokidOfficial | 119 s | 118.815 s | 416.1 raw, 125 x volume | volume 0.3, looped |
| voice_peep_1 | 136598865488265 | Bird_chirp_sound2 | xX5tanLeexX | 1 s | 0.576 s | 147.0 raw, 98 x gain x 0.9 (pop 122) | gain 0.739 |
| voice_peep_2 | 14540343295 | chick call | azzikx | 1 s | 0.849 s | 113.7 raw, 98 x gain x 0.9 (pop 122) | gain 0.956 |
| voice_peep_3 | 134589698786090 | tweet | Arfecsik | 1 s | 0.882 s | 144.6 raw, 98 x gain x 0.9 (pop 122) | gain 0.752 |
| voice_squeak_1 | 111105644516217 | Mouse squeak | GRady2806 | 1 s | 1.007 s | 226.0 raw, 98 x gain x 0.9 (pop 122) | gain 0.481 |
| voice_squeak_2 | 93001172507600 | Mouse Squeak | brokenscript1337 | 0 s | 0.253 s | 675.9 raw, 98 x gain x 0.9 (pop 122) | gain 0.161 |
| voice_squeak_3 | 9125994570 | Squeeze Toy Squeaky Rubber With Noisemaker H (SFX) | ProSoundEffects | 1 s | 0.510 s | 295.2 raw, 98 x gain x 0.9 (pop 122) | gain 0.368 |
| voice_yip_2 | 94677980597297 | sad dog whimpers sfx | m4nct | 1 s | 0.786 s | 326.6 raw, 98 x gain x 0.9 (pop 122) | gain 0.333 |
| voice_yip_3 | 9118865876 | Seahorse Whine 5 (SFX) | ProSoundEffects | 1 s | 1.117 s | 159.8 raw, 98 x gain x 0.9 (pop 122) | gain 0.68 |
| voice_low_1 | 95254344137867 | cow---sound-3-made-with-Voicemod | IIJAWSZEROII | 1 s | 0.940 s | 382.2 raw, 98 x gain x 0.9 (pop 122) | gain 0.284 |
| voice_low_2 | 338655104 | Elephant long trumpet | LudicrousCunningFox | 1 s | 1.176 s | 324.8 raw, 98 x gain x 0.9 (pop 122) | gain 0.335 |
| voice_low_3 | 106573922556824 | Buffalo Grunt | BatteryCurtis | 1 s | 0.524 s | 258.4 raw, 98 x gain x 0.9 (pop 122) | gain 0.421 |
| voice_croak_1 | 73626983091367 | Frog Croak 1 Sound Made by Zelgraz | Zelgraz | 1 s | 1.097 s | 180.2 raw, 98 x gain x 0.9 (pop 122) | gain 0.603 |
| voice_croak_2 | 9120086635 | Toad Tongue 6 (SFX) | ProSoundEffects | 1 s | 0.695 s | 367.4 raw, 98 x gain x 0.9 (pop 122) | gain 0.296 |
| voice_croak_3 | 9113857727 | Comic Frog Croaks Ribbit 5 (SFX) | ProSoundEffects | 1 s | 0.841 s | 284.9 raw, 98 x gain x 0.9 (pop 122) | gain 0.381 |
| voice_blub_1 | 17208204604 | Roblox GUI - Bubble | Roblox | 1 s | 0.549 s | 106.1 raw, 95 x gain x 0.9 (pop 122) | gain 1.0 |
| voice_blub_2 | 9120310416 | Underwater Bubbles Deeper Med Short Bursts 6 (SFX) | ProSoundEffects | 1 s | 0.567 s | 181.9 raw, 98 x gain x 0.9 (pop 122) | gain 0.597 |
| voice_blub_3 | 9112751536 | Bubble Bloop High Pitched Cute 1 (SFX) | ProSoundEffects | 1 s | 0.874 s | 51.4 raw, 46 x gain x 0.9 (pop 122) | gain 1.0 |
| voice_trill_1 | 100176107891700 | Raccoon Cricket | Robloy867 | 1 s | 1.034 s | 213.0 raw, 98 x gain x 0.9 (pop 122) | gain 0.51 |
| voice_trill_2 | 9113977316 | Creature Mix Big Flying Insects 4 (SFX) | ProSoundEffects | 1 s | 0.650 s | 5.5 raw, 5 x gain x 0.9 (pop 122) | gain 1.0 |
| voice_trill_3 | 135990395887544 | warbler_loop_fixed | twxknn | 1 s | 0.844 s | 111.7 raw, 98 x gain x 0.9 (pop 122) | gain 0.973 |
| voice_u_elderbark_bear | 72412705492327 | teddy-bear-squeek | IPT-Group.xyz | 1 s | 1.010 s | 301.1 raw, 98 x gain x 0.9 (pop 122) | gain 0.361 |
| voice_u_drillhorn | 137770436855103 | Rhino - Sound Effect | imanoob09199 | 1 s | 1.384 s | 334.5 raw, 98 x gain x 0.9 (pop 122) | gain 0.325 |
| voice_u_amberheart_wyrm | 91318922171885 | baby_dragon_chirp_s1288361276_v1 | GladGhost6 | 2 s | 1.500 s | 215.0 raw, 98 x gain x 0.9 (pop 122) | gain 0.505 |
| voice_u_tusk_narwhal | 4819490709 | NARWHALS | mrlemflem | 1 s | 1.045 s | 402.2 raw, 98 x gain x 0.9 (pop 122) | gain 0.27 |
| voice_u_highfin_orca | 9114124375 | Dolphin Vocal Child- Like Pulsing 2 (SFX) | ProSoundEffects | 1 s | 0.987 s | 117.1 raw, 98 x gain x 0.9 (pop 122) | gain 0.928 |
| voice_u_pearl_leviathan | 74343995413031 | Sea creature | Angel126859 | 1 s | 1.438 s | 192.9 raw, 98 x gain x 0.9 (pop 122) | gain 0.563 |
| voice_u_antler_moose | 6091759397 | Moose Sound | MR_H0PPE | 1 s | 0.650 s | 969.5 raw, 98 x gain x 0.9 (pop 122) | gain 0.112 |
| voice_u_starback_boar | 82686142684077 | pig oink | Aarvinen | 0 s | 0.418 s | 78.4 raw, 71 x gain x 0.9 (pop 122) | gain 1.0 |
| voice_u_nightveil_kitsune | 104788894539859 | Red Fox | French Trolley Group | 1 s | 0.888 s | 95.9 raw, 86 x gain x 0.9 (pop 122) | gain 1.0 |
| voice_u_ember_ram | 9119066998 | Sheep Blats 20 (SFX) | ProSoundEffects | 2 s | 1.488 s | 59.3 raw, 53 x gain x 0.9 (pop 122) | gain 1.0 |
| voice_u_cinder_griffin | 135665691200281 | hawk | prd928 | 2 s | 1.855 s | 265.4 raw, 98 x gain x 0.9 (pop 122) | gain 0.409 |
| voice_u_anvil_bull | 9113634952 | Bull Goblin Snorts 7 (SFX) | ProSoundEffects | 1 s | 1.268 s | 55.6 raw, 50 x gain x 0.9 (pop 122) | gain 1.0 |
| voice_u_solar_phoenix | 9117238514 | Parrot Constant 4 (SFX) | ProSoundEffects | 2 s | 1.877 s | 55.1 raw, 50 x gain x 0.9 (pop 122) | gain 1.0 |
| voice_u_hypno_chameleon | 137977539966899 | Gecko sound | justgreggg | 1 s | 0.912 s | 301.1 raw, 98 x gain x 0.9 (pop 122) | gain 0.361 |
| voice_u_gilled_hellbender | 130038469335419 | ff_salamander | PancakesThePancakes | 2 s | 1.643 s | 160.2 raw, 98 x gain x 0.9 (pop 122) | gain 0.678 |
| voice_u_myco_basilisk | 18613451236 | Power-Up Mushroom Sound | pinearoll | 1 s | 1.009 s | 130.3 raw, 98 x gain x 0.9 (pop 122) | gain 0.834 |
| voice_u_spore_dragon | 88479646370739 | avali chirp again | DARKCLAW1203 | 1 s | 0.999 s | 9.0 raw, 8 x gain x 0.9 (pop 122) | gain 1.0 |
| voice_u_axolotl_king | 77730326353772 | Axolotl criess | Hailstone90 | 1 s | 0.682 s | 151.7 raw, 98 x gain x 0.9 (pop 122) | gain 0.716 |
| voice_u_grotto_hydra | 136428968752844 | serpent part1 | Em breve... | 2 s | 1.698 s | 89.8 raw, 81 x gain x 0.9 (pop 122) | gain 1.0 |
| voice_u_polar_cub | 9117733732 | Polar Bear 1 (SFX) | ProSoundEffects | 2 s | 1.679 s | 396.6 raw, 98 x gain x 0.9 (pop 122) | gain 0.274 |
| voice_u_musk_ox | 103502413941400 | BISON 3 | edugo | 0 s | 0.461 s | 471.7 raw, 98 x gain x 0.9 (pop 122) | gain 0.23 |
| voice_u_aurora_reindeer | 137767599968606 | ReinDeer | BlackSnake566 | 1 s | 1.041 s | 637.0 raw, 98 x gain x 0.9 (pop 122) | gain 0.171 |
| voice_u_comet_seal | 106320552431316 | Sea Lion Yelpage 2 | xSurvivor9x | 2 s | 1.897 s | 272.1 raw, 98 x gain x 0.9 (pop 122) | gain 0.399 |
| voice_u_star_mammoth | 338654994 | Elephant Short Trumpet 2 | LudicrousCunningFox | 1 s | 1.176 s | 395.1 raw, 98 x gain x 0.9 (pop 122) | gain 0.275 |
| voice_u_starlight_moth | 8807795651 | Fairy dust magic sound effect | Vamonoz | 2 s | 1.698 s | 122.7 raw, 98 x gain x 0.9 (pop 122) | gain 0.886 |
| voice_u_aurora_leviathan | 79299191889149 | Whale noise | Harmounios | 2 s | 1.741 s | 75.5 raw, 68 x gain x 0.9 (pop 122) | gain 1.0 |
| voice_u_eclipse_owlbear | 127343039234635 | Hoot B | NotHelloPlayz | 1 s | 1.000 s | 710.8 raw, 98 x gain x 0.9 (pop 122) | gain 0.153 |
| voice_u_cloud_crane | 134235552168300 | Seagull in distant | super646728 | 2 s | 1.791 s | 449.0 raw, 98 x gain x 0.9 (pop 122) | gain 0.242 |
| voice_u_dream_tapir | 110704374863860 | Snore | drained_adhd | 2 s | 1.902 s | 197.9 raw, 98 x gain x 0.9 (pop 122) | gain 0.549 |
| voice_u_golden_monkey | 9119557011 | Squirrel Monkey 17 (SFX) | ProSoundEffects | 1 s | 0.574 s | 92.1 raw, 83 x gain x 0.9 (pop 122) | gain 1.0 |
| voice_u_halo_unicorn | 609578817 | horse_exterior_whinny_05 | HeyOverHere | 1 s | 1.353 s | 177.2 raw, 98 x gain x 0.9 (pop 122) | gain 0.613 |
| voice_u_moon_rabbit | 72455553427276 | sea bunny | Arachvx | 1 s | 1.020 s | 135.2 raw, 98 x gain x 0.9 (pop 122) | gain 0.804 |
| voice_u_star_koi_dragon | 126105529228330 | water splash | greatrussianofficer | 1 s | 0.917 s | 114.1 raw, 98 x gain x 0.9 (pop 122) | gain 0.952 |
| voice_u_sphinx_cat | 134699420140804 | cat-meow short | xIittlekitx | 1 s | 0.862 s | 116.9 raw, 98 x gain x 0.9 (pop 122) | gain 0.93 |
| voice_u_seraph_owl | 135092357462405 | hoot 4 | rainbowking45 | 1 s | 1.439 s | 496.4 raw, 98 x gain x 0.9 (pop 122) | gain 0.219 |
| voice_u_templeback | 9120220652 | Toy Plastic Turtle Wind Up 3 (SFX) | ProSoundEffects | 1 s | 1.067 s | 73.2 raw, 66 x gain x 0.9 (pop 122) | gain 1.0 |
| voice_u_dawnmane_qilin | 85390195275858 | Horse Snort 3 | EffortlesslyRare | 1 s | 0.927 s | 149.6 raw, 98 x gain x 0.9 (pop 122) | gain 0.726 |

## Comet sounds (SOC-02, spec rev 110): candidates, NOT verified

Free Creator Store audio used by id (zero-paid policy: no upload, no Open Cloud quota), found with the roblox-sfx
skill's unauthenticated toolbox search on 2026-12-05 (offline round, no Studio). No verified `SoundBank` or
`FeedbackBank` entry was a boom or a fall, so these are candidates: `verified = false` keeps them silent. The next
Studio batch proves them (IsLoaded, a measured TimeLength inside the band, a listen at the hub and at the impact),
sets the first that passes and records it here. Steps: `docs/notes/COMET-PRIZE.md`. Licence: free Creator Store
audio, used by id inside Roblox.

| Role | Asset id | Name | Creator | Listed length | Measured (TimeLength) | Status |
| --- | --- | --- | --- | --- | --- | --- |
| comet_impact (band 1–5 s) | 9113551995 | Boom Thump Rumble Deep Resonant Impact 1 (SFX) | ProSoundEffects | 5 s | 4.56 s, IsLoaded true (Studio 2026-12-09, PreloadAsync 0.4 s) | in band; loads; not listened to (no audio in the QA run); `verified` still false in SoundBank until a human listens and flips it |
| comet_impact | 9117876319 | Power Explosions Big Heavy Searing Boom 1 (SFX) | ProSoundEffects | – | 5.13 s, IsLoaded true | above the 5 s band, rejected |
| comet_impact | 9125404320 | Boom Impact Deep Distant Thumping Hits Boomi (SFX) | ProSoundEffects | – | 2.96 s, IsLoaded true | in band; fallback |
| comet_whoosh (band 1.5–3.5 s) | 9114428748 | Fireball Burning Whoosh By 2 (SFX) | ProSoundEffects | 5 s | 5.44 s, IsLoaded true | above the band, rejected |
| comet_whoosh | 9114428742 | Fireball Burning Whoosh By 1 (SFX) | ProSoundEffects | – | 5.79 s, IsLoaded true | above the band, rejected |
| comet_whoosh | 137984723690096 | Small meteor falling - Sound Effect | MagmaBombe | – | 5.17 s, IsLoaded true | above the band, rejected; no whoosh candidate fits 1.5-3.5 s, a new candidate is needed |

## Power mode icons (spec rev 157, 2026-12-09): store searched, none used

Owner rule: ready-made, commercially licensed icons first (Creator Store icon packs, CC0). The Thaw focus mode
buttons need three icons in one style, told apart by shape: a small calm flame (Low), a flame (Normal) and a hot
flame with a lightning bolt (Overdrive). Searched read-only on 2026-12-09 (no insert, no upload; Studio was driven
by the QA agent):

- **Icon packs (Models).** Creator Store "icon pack", sorted by votes: Simulator Icon Pack 99176447965360 and
  72859083217455, Ultimate Game UI Icon Pack 83854264270261, Simulator Essentials Icon Pack 122187881636470,
  Stylized UI Icons Pack 90136680744587, Essential Icon Pack 105385344519495 and others. Their icon image ids can
  be read only by inserting the pack into Studio (asset delivery refuses an anonymous download: HTTP 403), which
  this round could not do, and their descriptions list no small flame / flame / flame-with-bolt family.
- **Single images (Decals).** "flame icon", "fire icon", "lightning fire icon" (20 thumbnails compared on one
  sheet, `C:/Noctivane/Sandbox/thaw-a-pet/power157/store_sheet.png`): no two share a style, most are by unknown
  authors, several are re-uploaded stock art ("Adesivo" uploads, e.g. 16667123051 "Fire-flame-and-flash-lightning-
  thunder-bolt", 84641459477993), one has a baked checkerboard (1038158751) and the closest flat flames
  (10656056859 "Cartoon fire icon", 14502433634 "Fire Icon" by NyamusChan, made in Studio) have no matching small
  flame or bolt. None was used.
- **Builder Icons** (Roblox's own icon font, used by the player list) is not a documented creator API (an
  `rbxasset://LuaPackages/...` path, no licence for creators), so it was not used.
- **CC0 / Apache web icons** (e.g. Material Symbols) would need an Open Cloud image upload (a cloud write that
  needs the owner's approval), so they were not used.

**Used:** original icons drawn from UI primitives, like every other HUD icon (`UI/Kit.icons`): rounded boxes
from `Config/PowerIcons` (Noctivane, no external asset, nothing to license). Preview renders (offline,
System.Drawing, the game's colours): review rounds 1 and 2 in `C:/Noctivane/Sandbox/thaw-a-pet/power157/r1/`,
`r2/`, the round-2 set `final/` (failed an independent review). Fix rounds 3 and 4 (2026-12-09, still original
primitives, nothing licensed): `r3/` and the current set `r4/` (sheet, sheet_greyscale with silhouettes,
667 x 375 phone, 1280 x 720 desktop, and the locked look on both, a mock: the game does not draw a locked mode);
render scripts `power157/work/render3.ps1` + `lib.ps1`, parts dumped by `power157/dump.luau`. Verdicts in
`design/DECISIONS.md` "Spec revision 157". If the owner wants a store family instead, the next
Studio batch can insert a voted pack into a quarantine folder and list its image ids (roblox-store-art-pack §4).

## AUD-01 probe in Play, Studio batch B3 (2026-12-09)

Method: Play (solo), one `Sound` per id under `SoundService` (Volume 0), `ContentProvider:PreloadAsync`, then
`IsLoaded` and `TimeLength` read (QA agent). Nothing inserted into the place, nothing uploaded. `SoundBank` untouched.

All 62 SoundBank roles load. The 54 roles with `verified = true` match their bank length (tolerance max 0.06 s or 2 %),
0 mismatches. The 8 roles still `verified = false`:

| Role (band) | Asset id | Measured (TimeLength) | In band |
| --- | --- | --- | --- |
| seam_tick (0.03-0.8 s) | 118800406096048 | 0.169 s | yes (primary); the alt 9114619050 is 3.008 s, no |
| seam_click (0.05-1.5 s) | 9114619224 | 2.837 s | NO; alt 9114619221 is 2.731 s, also no: a new candidate is needed |
| beam_strain (1-10 s) | 9114246115 | 3.168 s | yes; alts 126321934365548 (3.646 s) and 120250063764346 (6.898 s) also yes |
| overheat_warn (0.2-2.5 s) | 16903690359 | 0.515 s | yes; alt 17761221095 is 0.267 s, yes |
| overheat_burst (0.3-4 s) | 108173766941619 | 1.680 s | yes; alt 116116966966331 is 1.579 s, yes |
| music_event (30-420 s) | 139594764904423 | 123.994 s | yes; the other four candidates also load: 96948132613384 (240.000 s), 103057022856638 (137.920 s), 124049290393715 (215.480 s), 140646710700593 (324.960 s) |
| comet_whoosh (1.5-3.5 s) | 9114428748 | 5.440 s | NO (see the table above: every candidate is above the band) |
| comet_impact (1-5 s) | 9113551995 | 4.562 s | yes |

Also measured: pet_follow 127044427614984 = 1.008 s, pet_show 9114175929 = 0.536 s, pet_store 9117019114 = 0.707 s (all
loaded, inside the 0.15-1.2 s band). Roles failing their band: comet_whoosh and seam_click, so AUD-01-AC1 ("every role
loaded with TimeLength in range") is not met yet. Nothing was listened to (no audio output in the QA run).
