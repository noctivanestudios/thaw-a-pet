# Release checks | 12 December 2026

Rojo builds of 74180317 (initial play) and ad15f294 (phone trade retest and model sweep) ran in isolated Studio mock sessions, PlaceId 0. QA fixtures were temporary. The repository includes selected frames and state samples. Local full frames and run notes are in C:/Noctivane/Sandbox/thaw-a-pet/qa184. No purchases, cloud data writes or live deployment.

## HDL-02 | Synergies

1. Reset in Studio. With three follower slots, grant Pinch Crab, Puddlehop and Lilynewt. Dismiss Pond Pals. In Birch use catchNear with assisted positioning for Tidestar. [Tide Pool at two](hdl-middle-tide-scroll-small.jpg) has a single anonymous slot and no action. No completion played.
2. Put a five-star S+ Sunpatch Lynx in slot four. Catch Shell Hermit. [Events](hdl-events.json) show the first [completion](hdl-base-card-small.jpg) 0.250602 s after the reveal closed. Rotating the simulator remounted the same presentation twice within 1 ms each. It did not replay the reward.
3. Press Put on base on phone. Compare [before](hdl-before.json) and [after](hdl-base.json). Only slot three changed from Lilynewt to Shell Hermit. See the [base](hdl-base-photo-small.jpg) and the lynx's +10% catch speed [before](hdl-lynx-before-small.jpg) and [after](hdl-lynx-after-small.jpg).
4. Tap Follow them for Pond Pals. [Server state](hdl-follow.json) and [followers](hdl-pond-followers-small.jpg) show both. Compare [phone base](hdl-phone-tide-active-small.jpg), [phone follow](hdl-phone-pond-active-small.jpg) and [desktop](hdl-desktop-active-small.jpg). Huddles.spec passed 11/11. Simultaneous completions, chase and focus deferral and frame matrix rely on automated coverage. The live run exercised sequential catches and both actions.

## EVO-01 | Appearance and strength

The [Studio model sweep](ad15-rig.json) used PetDisplay.model and PetLook.describe for 155 species, six coats and five star stages. 4,650 builds, 660 rigged. All 930 finals changed geometry. Peak 40 parts, no changed part colors, no missing pivots, no added collisions, touches or queries. Scale held at 1. Offline comparison in evo01-art-dec12/evidence.txt counted 155 distinct final size signatures. [Shared effects](evo-stages-live-small.jpg) on a normal Fawn have rates 0, 2, 3, 4, 5. Compare stages one and five with particles off for [Fawn](evo-no-fx-fawn-small.jpg), [Solar Phoenix](evo-no-fx-phoenix-small.jpg) and [Cloud Courier](evo-no-fx-courier-small.jpg). Numeric differences cannot guarantee equal visual salience across species. No physical low-end device benchmark.

[16 pairs](evo-verified.json) used stars 1/5 crossed with Spark F/S+, reset and grant per case, 1.08 s between pairs to respect PetFollowAccept. Server attributes and client StateSync agreed. Cloud Courier, Aurora Princess, Princess Boris and Pond Pals retained their skill and synergy values. The separate exhibited lynx yielded 450/s throughout. Each of the three tested fairies alone yielded zero at five stars S+. PetMeta passed 21/21 and PetMetaEngine 6/6. These were paired grants, not an evolution crafting test.

## CNT-02 | Variant presentation

- Compare [Golden ice fixture](cnt-gold-ice-clear-small.jpg), [Starfall comet](cnt-phone-star-small.jpg), [Pets](cnt-panel-small.jpg), [preview](cnt-card-starfall-small.jpg), [exhibit](cnt-exhibit-small.jpg) and [swatch](cnt-desktop-book-star-small.jpg).
- At 667×375 the old trading badges covered the middle of a 59×59 preview. Fix 15850c43 was verified with simulated TradeSync offers on ad15f294. The [model](trade-ad15-phone.jpg) now ends at y145 where the grade line begins, with [bounds](trade-ad15-bounds.json) and [desktop](trade-ad15-desktop-small.jpg). This test checks rendering only.
- [Matched income](cnt-equal.json) was equal for all five variants in the fixture. [Exhibit](cnt-size-near-small.jpg) shows Moss Bun and Antler Moose at 0.8, 1.4 and 2.6 with readable tags. ExhibitSize passed 4/4. Offline suites cover serialized Starfall reload, variant sources, rarity and income rules.

On 8d1e1833 the level-four [Starfall source](cnt8d-L4-comets-small.jpg) reads Comets. Matched size 2.2, three-star Spark C Fawns [following together](cnt8d-followers-clear-small.jpg) are visible clear of the exhibit sign. The local content run on be47b343 passed 139 checks with nine skips across Cnt02, ExhibitSize, Huddles, EvolutionArt, Soc02, BestiaryResearch, Economy, PetSort, Spark, Album, Data, PetMeta and Trade.

## Items | Partial acceptance

Studio be47b343, [desktop](inv-desktop-small.jpg) and [phone](inv-list-small.jpg). Cancel preserved both origins. [Boost confirm](inv-boost-confirm-small.jpg) used earned then paid, adding 1,800 seconds each. [Exhibit](inv-exhibit.json) went from four to seven slots, [duplicate refused](inv-duplicate-small.jpg). [Policy](inv-policy-small.jpg) blocked Wide Beam. [Coin Pouch](inv-coins-confirm-small.jpg) gave [exactly 400](inv-coins-after.json). On 8d1e1833 the [Studio rerun](8d1-tests.json) passed 97 tests, one filesystem-only skip. This includes 4/4 VouchersEngine, 4/4 ShopEngine and 7/7 PurchasesEngine. Earlier failures expected automatic festival activation and looked for a VIP pass in the product registry. The tests now assert explicit use and exercise trial lookup with an isolated legacy pass.

Keep deployment closed. No live IDs were supplied. Drain all earlier trade servers before enabling a new ledger schema. Mock receipts and QA grants do not certify live purchases or production stores.

## Direct selection, rest and Items | supersedes the earlier UI captures

Local Rojo builds in Studio with mock profiles. No live transaction.

* At 6046649a, two Fawns show [sleep letters above their tags](sleep604-phone-room-small.jpg) with 1.245 studs of clearance. [Jumping](sleep604-afterjump.json) clears the cue on [wake](sleep604-awake-small.jpg). Reduced motion and Low FX use two still letters.
* Bestiary keeps the picker visible on [desktop](b604-desktop-long-small.jpg) and [667×375](b604-phone-long-small.jpg). Switch from Golden to Starfall, Moss Bun, Reedling and Elderbark Bear directly. [Moss Bun](b604-phone-moss-small.jpg) uses the same page. With ffff2afe the 320×567 targets are 60×48 with 12 px gaps. [Full records](bffff-320-star-small.jpg) at 249/250 and [long entry](bffff-320-long-small.jpg) fit without a detail scroll. Minimum body size 12 on the long entry, 13 on the full record. [Layout](bffff-320-star-font.json) | [Tests](ffff-tests.json)
* Items at b26c0fb0 keeps All, Boosts, Unlocks and Coins fixed while scrolling the list on [desktop](v26-desktop-vip-small.jpg), [667×375](v26-667-vip-small.jpg) and [320×567](v26-320-bound-small.jpg). Smallest filter target 49×48. Checked [empty](v26-320-empty-small.jpg), [earned toast](inv604-toast320-small.jpg), [confirmation](v26-667-use-small.jpg) and [synergy deferral](v26-320-deferral-small.jpg) until [close](v26-320-deferred-small.jpg). [Cancel](v26-cancel.json) preserves [both stacks and expiry](v26-before.json). [Use](v26-used.json) consumes one earned unit and adds 900 seconds without spending paid stock. [Tests](b26-tests.json)
* At dac09884 two clients and server ran [87/87 checks](mpdac-tests.json). TradeEngine 14 and TradeJournal 28 include private availability updates when using an unreserved copy, policy changes, transaction replay and player departure. Unknown historic grants stay intact. Recognized outstanding voucher grants block settlement.

## Trade on short phones

At dac09884 the quantity controls extended outside the row and the summary covered the count. With 90f4afc1 and two Studio clients at 667×375, the [picker](mp90-picker.png) kept the first and [last controls](mp90-end.png) fully inside y136–233 while scrolling. The 60 px rows preserve 48 px buttons. [Selected](mp90-picked.png) shows the 2 / 6 counter beside Done. Both [Heat Rush](mp90-heat-text.json) and [Coin Vault](mp90-coins-text.json) fit. [Recipient](mp90-readyreceiver.png) shows the warning and quote. [Control geometry](mp90-top.json) | [Recipient text](mp90-readyreceiver-text.json)

## Weather

[Two-client engine run](wth90-engine.json) at 90f4afc1. [HUD timer](wth90-hud-confirmed.json) in milliseconds. Clear Skies [on join](wth90-join-small.jpg) was silent. Switching to Blizzard for 634 ms had no visible effect. Snowfall settled in 1500 ms with 3265 ms left and [no toast](wth90-short-small.jpg). Warm Front settled after 1535 ms with 58432 ms left and [one toast](wth90-steady-small.jpg).

The free model ran 200 trials with `node tools/sim/economy_sim.mjs --check`. All mandatory gates passed, median 7.51 h to zone 8. The separate all-Core-Ice-rewards scenario reached zone 8 in 6.91 h and missed the pacing windows for zones 6, 7 and 8. These are modeled results. The model's unit tests passed 46/46.
[Studio suite](qa5f-engine.json) at 5f7f49b9 passed 29/29 with zero skips. Wth02 passed all seven cases, including the live night prize through dawn and completed thaw traces. Mock purchase stress includes expected failed saves and analytics throttling. No live delivery is inferred.

## Animation baseline

[Seven families](an90-verify.txt) | [Client A](an90-final1.json) | [Client B](an90-final2.json) | [A gait](an90-gait1-contact.jpg) | [B gait](an90-gait2-contact.jpg). Sitting began at 10.27–13.92 s. Sleep began at 31.47–41.93 s. Movement woke the pets. The two-client FPS comparison lacks a focus trace.

[Frame windows](stress5f-windows.json) and [foreground PID matches](focus5f.csv) at 5f7f49b9 in a local Studio test. Three complete focused windows of 300 frames each measured 59.99–60.00 FPS. Animation cost was 0.912–0.954 ms median and 2.331–2.667 ms P95. Temporary stand-ins simulated 15 other owners, 16 runners and 84 exhibits. This exceeds the 2 ms target on the upper tail. The owner's overlay showed 360 FPS in a separate lobby frame. The required 16-client low-end run is outstanding.

[Before rail bounds](rail5f-desktop.json). [Recovered item on startup](mp90-recover1.png) and [after refresh](mp90-recover3.png) used simulated controller snapshots. Actual rejoin verification remains open.

## Fresh profile and motion retest

[WTH-02 fresh run](fb-wth-c298aedb.json) 8/8 with no skips. The earlier 7/7 used an existing profile. A new player has 10 Heat and could not thaw the old 15 Heat medium fixture. Studio loaded just the c298aedb test into fb6b9a52, used a starter Hootlet and restored the source after the run. [Other engine checks](fb-engine.json).

[Before](fairy-5f7f49b9-motion-contact.jpg) | [baseline samples](fairy-5f7f49b9-motion.json) | [flight after](fairy-fb-travel-contact.jpg) | [angles](fairy-fb-travel.json) | [boot spacing](fairy-fb-spacing.json) | [low motion](fairy-fb-low.json).
All four had moving wings but at most 0.04° of relative hand and boot motion. In 180 hover and 258 travel frames the new rig measured 14.9–18° hands, 13.3–30.6° boots and 21.5–38.8° wings. The Low override held them still. The OS reduced-motion switch was off. Cloud Courier's boot centers moved from 0.94 to 0.76 studs apart. Other fairies retain 0.68.
[Courier](fairy-fb-cloud_courier-0-small.jpg) | [Boris](fairy-fb-sir_briar-0-small.jpg) | [Maid](fairy-fb-moon_maid-0-small.jpg) | [Princess](fairy-fb-aurora_princess-0-small.jpg).

[Desktop](railfb-desktop-small.jpg) [bounds](railfb-desktop.json) | [native](railfb-native-small.jpg) [bounds](railfb-native.json) | [phone](railfb-phone-small.jpg) [bounds](railfb-phone.json).
At 1967×1124 the rail moved up 66.25 px and all labels fit. Desktop chat height scale is 0.75 from 720 px. Studio reported zero live chat size, so the 16.94 px clearance is calculated. The 667×375 phone retains its 2×3 grid.

After those captures, 744592be distributes distant animation updates by absolute phase. PetCadence.spec simulated 36 rigs recovering from a 350 ms stall. Peak writes were 13/7/4/2 per frame at 30/60/120/360 Hz. Full client profiling is still open.

## Night spawns and research

ZON-04 follows the revision 148 roster of six night, two Aurora and four inner Scar entries. Catalog, Conditions, BestiaryResearch, World, Wth02 and WeatherHud passed 88 local tests with four engine skips. Conditions samples 10,000 per class. No odds changed.

See zon-e2-full-front2.jpg and zon-e2-low-front2.jpg for a midnight Masked Raccoon chase at Pine Gorge. Full showed 28/28 glowing eyes and one light after initialisation, Low 29/29 and no lights. A rear camera can hide the eyes behind the avatar. Bestiary checks for #046 and #099 covered levels 0–4 including previously found entries. Unfound L1 hides timing. L2 shows Night only or Aurora Night only with TextFits true.

## Hub baseline

At e2ffe705, wld-e2-walk.json recorded 63/63 destinations in 122.51 s across 16 pens, promenade, crater and gate. PlacementLint had zero failures. NSIE found six C7 log/rock overlaps (0.27–1.38 studs). C15 obscured the first pet. The sign was readable at 178 studs before the pet at 244 studs, only 1.48 px on phone. Compare wld-e2-fresh.jpg, wld-e2-eye.jpg and wld-e2-phone.jpg. Version 82 in 37ecd185 changes dressing and adds a preview of the actual FTUE target. Its phone silhouette was still difficult to identify. WLD-01 stays open.

## Shop and items

a77a5654 withdrew the three coin packs from sale, price requests and prompts. ShopLogic omits the empty heading. Legacy entitlements and receipt lookup remain. 51855f67 checks all registered IDs for collisions, isolates test sessions and resets the QA prompt budget after the VIP case.

shop518-tests-complete.json records 25 eligible Studio checks passed (9 vouchers, 7 purchases including a 151-receipt sequence, 4 shop and 5 achievements). One multiplayer check skipped. At 1967×1124 and 667×375 the last row is Thaw Festival with no Coins header, cards or empty space. See shop518-bottom.jpg and shop518-bottom-phone.jpg. The local shop184d batch passed 128 with 74 skips. Nine active IDs remain placeholders. No live changes.

275c2119 requires explicit approved participants for multiplayer suites, e.g. game.ServerStorage.QA:Invoke("runTests", -1, "TradeEngine", -2) with the actual connected allowlisted test IDs. Run the five new trade cases with two clients before signing off. A solo pass does not cover these cases.

## Hub, sky and two storm strengths | 12 December

Tests used a local PlaceId 0 mock. wldd4-tests.json and wld33-tests.json each record 71/71 passes across Lighting, Sky, Thunder, Ragdoll, Stun, Weather, WeatherHud, Ui, RailIcons and HubSightline. Both console error filters were empty. The independent review found compact warning overlap. 961c5d9e handles the jump and toast boundaries, including five very short layouts. The server uses Movement.stun following an accepted heart hit.

- stormd4-rod-cadence.json measures 13 strikes per mode at the rod (0, 70, 18). Mean interval was 3.190 s light and 1.628 s severe. The player retained three hearts in the Hub. See stormd4-hit-CL.json for the timed trace.
- In Birch, the direct strike landed 2.065 s after warning. One heart was lost per accepted strike. Movement and jumping were disabled and restored after 1.501 s. See stormd4-hit-SV.json and stormd4-hit-CL.json. A second run at 33df6f25 recorded regeneration to three before the hit, then three to two and a 1.515 s stun (storm33-hit-SV.json and storm33-hit-CL.json).
- In low FX, moving 12.27 studs away avoided the strike. Changing to Clear 0.079 s after warning cancelled the other impact for over 10 s of observation. See stormd4-cancel-after-CL.json and stormd4-cancel-after-SV.json.
- skyd4-light.jpg and skyd4-heavy.jpg show 41 and 46 visible dark clouds respectively from a pool of 68. Density and haze were 0.69/4.5 and 0.735/5.1. Both hid the sun. sky33-end.json records clear density 0.32, haze 1.65, brightness 2.2, restored sun and moon, and zero precipitation. sky7a-off-clear.jpg and sky7a-off-storm.jpg cover reduced effects.
- sky33-compact.jpg and its JSON show both lines fitting at 667 × 375 in x495–655 and y5–53. sky33-rod.jpg, sky33-rod-wide.jpg and storm33-hit-impact.jpg show the branching discharge and single flare. The Studio reviewer scored palette, lighting, readability, composition and mood 4/4/4/4/5. Fog muted the tower and path arrows competed with the warning. 9695d044 extended tower-only full FX to 0.82/0.92 s, overlapped joints and raised beam brightness. Warning markers changed to orange. Field strikes and reduced FX retained the previous brightness.
- cleard4-hub.jpg shows the distant Heartwood silhouette from (12, 24, -14), roughly 4,076 studs away. The gate can occlude it. zoom7a-max.json gives a 60-stud maximum and 69.93 px character at 1967 × 1124.
- Compare hud518-clean-desktop.jpg with wld84-desktop.jpg and the phone equivalents. Button dimensions stay at 90 px on desktop and 48 px at 667 × 375. The rail rises by about 66 px at the desktop reference resolution by scaling chat height to 75% on non-touch, non-TV displays at least 720 px tall. wld215-near.jpg shows the coloured pet inside the frozen guide icon.
- 37ecd185 cleared the obstructed target and log/rock intersection. wld83-walk.json covers 63/63 checkpoints in 123.6 s, including 16 bases, gate and crater. At v85 PlacementLint was clean and 179 dressing items passed the dressing audit (43% empty, peak 9). wld7a-nsie.txt notes a 395-stud incidental alignment. WLD-01 still needs the repeat walk and classification of whole-Hub flags including structural elements (13 floating, 6 sunk, 150 clips, 12 scale, 3 rows, 5 mirrors). See wld7a-audit.json.

## Chat and title prefixes | 12 December

At 33df6f25 the QA place was still built from a project without an explicit chat version. Both server and client reported LegacyChatService, no default text channels and live legacy scripts. See chat33-Server.json and chat33-Client.json. The title callback and rail were already written for modern chat. 6b65bd70 selects TextChatService with default commands and channels in the game Rojo project, preserving other configuration children. chat6b65-binary.ndjson compares the old binary and the rebuilt one. The engine regression in Titles.spec checks RBXGeneral and the absence of legacy runner and remotes. An existing Play session retains the services with which it was started.

Local checks at 6b65bd70 passed formatting, lint, types, compile (575 files) and Rojo. The focused Lune run passed 116, failed 0 and skipped 11 engine cases across the weather, HUD, damage, titles and follow suites.

The fresh 6b65bd70 Studio client and server both reported TextChatService, RBXGeneral and RBXSystem, with no legacy chat scripts. The input target was RBXGeneral. Titles passed 11/11 including the regression, PetFollow 2/2, QuickFollow 6/6 and Thunder 6/6. No chat messages were sent. See chat6b-Client.json, chat6b-Server.json, chat6b-desktop.jpg and chat6b-tests.json. FOL-05 still needs live interaction and gamepad evidence. The old AC2 text describes the previous corner. GAME_SPEC §8 rev 152 and QuickFollow.spec place the toggle at the top right.

The same fresh Studio load failed one of six Lighting checks. The binary reported PrioritizeLightingQuality true before opening it, but Studio resolved false. The previous 71-case runs were in an already configured editor.

chat6b-open.json records the open chat input ending at 256.875 px, followed by the rail at 275 px on the 1967 × 1124 client. sky6b-core.jpg shows the brighter joined bolt striking the rod at full strength after 9695d044. See sky6b-hub-CL.json and sky6b-hub-SV.json for the Hub trace.

## Fresh-place comparison and comets | 12 December

The isolated Unified + Soft experiment reproduced the lighting discrepancy. Both binary builds stored PrioritizeLightingQuality true (lighting6b.ndjson). Both opened with it false. The server had Soft, GlobalShadows true and the expected atmosphere and bloom. The severe client had density 0.735 and haze 5.1. See unified6b-Server.json and unified6b-Client.json. The legacy names in those files are CoreGui ModuleScripts. The legacy chat runner in ServerScriptService and remotes in ReplicatedStorage stayed absent.

unified6b-tests.json records Titles 11/11, PetFollow 2/2, QuickFollow 6/6, Thunder 6/6, Soc02 14/14 and Lighting 5/6. The local Soc02 run had 11 passes and three engine skips. SOC-02 still needs two-client timing, reservations, effects and audio verification.

Kept the original Lighting project settings. Explicit Unified did not fix the issue. The separate ShadowMap candidate was only inspected offline. No private migration attributes or game-script writes were added. Next verify on a disposable build in Edit, comparing first load with world/Lighting.luau applyPlace() and a saved reopen. Preserve the original failing assertion. The last temporary qa6b65unified.rbxl remained open after detected user input. The preview restored the camera position but Studio MCP retained Scriptable in that Play session.

## Fresh-build lighting recovery and Bestiary | 12 December

850d9877 sets the Rojo migration input to ShadowMap and keeps Soft and PrioritizeLightingQuality. The previous Unified experiment above is superseded. QA loaded a disposable local place from 162f970f with the migration flag, Soft and quality true. [Engine results](bst162f-tests.json) show 6 Lighting, 22 Album, 11 BestiaryResearch, 8 Catalog, 8 Conditions and 15 Cnt02 passes. One source-only check was skipped in Studio. See [startup](bst162f-loaded.json) and the [earlier control](bstac50-state.json) with the same lighting inputs.

### Heartwood boundary

[Locked](bstac50-locked.json) and [open](bstac50-open.json) cover the live slot split and seeded server rolls at ac5049ab with the candidate lighting inputs. Across both samples 20,000 outer and 12,000 comet draws produced zero inner-only species. The 20,000 inner draws included all four. QA reopened rare rests for the distribution check. These are server draws, not a count of objects rendered or natural encounter rates. SCAR-05 supplies the area to RareRest.roll. The current player-facing label is "Heartwood only" per R46. The temporary empty-area restriction and placeholder label in the older BST-00 wording are superseded.

Repeated on 162f970f with the committed settings ([locked](bst162f-locked.json), [open](bst162f-open.json)). All nine tiers occurred outside. The two live field snapshots of 30 outer and 16 inner slots did not include an inner exclusive. Natural refill remains unverified for BST-08.

### Single-page Bestiary

The local Studio mock at 162f970f passed [10 Arc01 tests](bst162f-arc01.json), bringing this run to 80 passes, zero failures. [Offline Cnt02](bst162f-cnt02-offline.txt) covered the source-only skip. On the offline runner, 2aa6ce8d defers the engine-only imports until a QA player exists. Arc01, Conditions and Catalog then passed 27 checks with one Play-only skip. Separate Catalog and PetAnim run at 611235c3 passed all 30.

The 20 bst162f-*-matrix.json files record 104 detail inspections. The desktop viewport measured 1967×1124. The iPhone 7 landscape simulator measured 666×374 logical, requested 667×375. This was a mock progression fixture, not a physical touch test. All eight origins followed the dex in the same style with no label on discovery. None appeared before discovery, even at research level 4. Two controls had no lore. No clipping or TextFits warnings. For four inner-only species, all 64 combinations of levels 0–3, discovery states and screens showed the location only when discovered or at least level 2.

- [Shieldhorn](bst162f-p-f4-148.jpg) and [before discovery](bst162f-p-u4-148.jpg)
- [Lumenbark Bear on phone](bst162f-p-f4-150.jpg) and [desktop](bst162f-d-f4-150-small.jpg)
- [Found on phone](bst162f-p-f4-matrix.json) and [unfound on phone](bst162f-p-u4-matrix.json)

Astra scored readability 4, fit 5 and styling 5 on phone. Shieldhorn and Lumenbark Bear are the densest pages. Desktop scored 5 on all three. The temporary test window was closed.

### Offline model audit

[First pass and references](gallery/verdicts.md) at 162f970f. 8ee44d8f brings future offline card and motion camera framing in line with PetDisplay.frame. Tested 30 boxes in three directions each. At the exact fit at least one projected corner reached the edge in every case. With the 1.08 margin all eight lay inside.

### Small cards and final forms

[Before and after](gallery/accepted/framed/before-after.png) | [Revised 64 px cards](gallery/accepted/framed/cards.png) | [Angles](gallery/accepted/framed/angles.png) | [Motion samples](gallery/accepted/table-final.md)

Glintfox shows the crystal brush above its fur. Prismquill has a visible fan on each flank. The short muzzle experiment introduced a jump at 10 Hz and was discarded. Glowlure Angler's lure clears both eyes. Lantern Watchcat's lamp clears the ears in three-quarter view. Astra checked 17 states for the four models. The old Glintfox celebrateWalk eye highlight jump of 0.076 at 10 Hz remains. No flags at 30 or 60 Hz. An independent Astra review of the changed pairs gave clarity, silhouette, brief and feature scores of 4/4/4/4 for the woodland pair and 4/5/5/4 for Angler and Watchcat. The recorded batch scores include unchanged pets and retain the first reviewer's caution on Prismquill's muzzle. See the six BESTIARY-148 appendices for all 30 judgments.

The first full anatomy run reproduced three geometry problems across two revisions. The original failures were deterministic in the offline DOM harness. The regular Lune harness rounds centreline positions differently and uses a thicker glass fin.

- [Bubble Jelly before](jelly-before-dom.png) and [after](jelly-after.png). A tiny negative X paired with zero selected opposite pivots on a rear tentacle. Shared rim growth closed a 0.30 stud gap in the five-star form.
- [Pale Cavefish before](cavefish-before.png) and [after](cavefish-after.png). Separation between opaque tail and glass fin faces rose from 0.0076 to 0.0342 studs, above the 0.02 tolerance. A 0.2% overlap between matching glass fins remains.
- Prismquill's new fan initially had two coincident face pairs at five stars. edf8622f offsets adjacent facet angles. Nine targeted geometry checks and the revised 17-state pass were clean.

### Repeatable checks

- Economy and Bestiary simulations passed at 155 species. The 200-seed economy check reported 7.45 hours to zone 8 for the baseline model. This is a simulation, not player telemetry.
- Offline DOM suites Catalog, Album, BestiaryResearch, Conditions, Achievements, Arc01, IceSilhouette and Titles passed 88 with eight Play-only skips. The Studio checks above cover Album and Arc01. 0dfc3e5e now fails missing suite names even alongside a valid suite. A deliberately invalid selection returned exit 1. Default Catch passed 40/40.
- Offline at e84e99b4, PetBuilder and EvolutionArt passed 31/31, PetAnim 20/20 and PetAnimAudit 8/8 including 1,395 motion runs. Parts range from 14 to 40 with median 27. The highest low point was 1.14 studs. AchievementsUi and Titles passed 14 with three engine skips after the grouped toast fix. rbx-check compiled 575 files, linted, checked types and built successfully.

## BST-09 | Fairy title and art

The three criteria have evidence. The plan still requires CAT-05 through CAT-04, so this stays open. The catalog now has four fairies. Numbers 152–155 are Moon Maid (Grotto), Cloud Courier (Polar), Aurora Princess (Sanctum), all Celestial, then Princess Boris (Forge, Legendary, ID sir_briar). Catalog.spec checks numbering, the zones, rarity and obtainability. IceLogic allocates rarity weight before splitting it across species.

Astra ran Studio Play on a local mock of bdab7b1b. [Escape](bst09/03-escape.json) and a direct Aurora Princess grant left the title locked. Walking and QA catchNear got [Moon Maid](bst09/05-caught1.json) in a real chase. [A second catch](bst09/07-chase2-reveal-small.jpg) gave no extra title. The [first batch](bst09/15-batch-payload.json) put the fairy unlock seventh among nine rewards. The old toast only named First Thaw. 462fdde9 keeps both names in a single toast. The updated formatter was replayed in the actual HUD with captured data at [desktop](bst09/16-pair-replay-small.jpg) and [666 × 374](bst09/17-pair-phone.jpg). Also checked [one title](bst09/18-solo-phone.jpg) and [two awards](bst09/22-isolated-phone.jpg).

[Style](bst09/12-wearing-small.jpg), [overhead](bst09/13-overhead-small.jpg) and [chat callback](bst09/19-chat-fixture.json) used the pink title (#FF93CC). The chat check replayed an RBXGeneral source without sending a message. [Server](bst09/14-rejoin.json) and [client](bst09/14-rejoin-client.json) retained ownership and selection after a mock profile reload.

Only the first three rows of the [Studio trade fixture](bst09/08-trade-fixture.json) count. Row four used the nonexistent princess_boris. 1a1cd9ad verifies all four catalog IDs through TradeJournal.apply with a test discovery callback, including sir_briar. Discovery leaves fairyCatches at zero. Offline TradeJournal and Titles passed 37 with three Play skips. Studio had passed 53 across Titles, AchievementsEngine, AchievementsUi, TradeJournal, PetFairyArt and FairyMotion before the added case. Updated AchievementsUi passed 6/6 offline.

[Phone](bst09/AC3-phone-normal.jpg), [desktop](bst09/AC3-desktop-normal.jpg), [rear](bst09/AC3-desktop-rear-normal.jpg) and [wings](bst09/AC3-wings-normal.jpg) use real viewport models, rig and animation in controlled comparison poses. Astra scored readability 4/5, expression 5/5, costume 4/5, wings 4/5. All 24 species/variant combinations used 40 parts. Hair framed the cheeks. Both wings were visible from behind. At an angle one can look edge-on and Frost and Crystal soften the satchel detail. These frames supplement the live reveal. They do not show 24 wild chases. Studio logged native texture HTTP 429 warnings.

## Pets and the HD 1080 simulator | revision 187

At 2482a136 the HD 1080 device was showing the entire game on a pannable surface. Changing the QA window from Scale to physical size to Fit to window kept a [1919 by 1079 camera](collection/post-hd-fit.json). There is no gameplay camera or published UI change for this. [Fitted view](collection/post-hd-guide-fit-small.jpg).

- [Ember Salamander](collection/post-hd-ember-small.jpg) and [Geode Tortoise](collection/post-fit-geode-small.jpg) show three columns, aligned facts and separate Species size and This pet's size. [Tidepool](collection/post-hd-tide-metrics.json), [Moon Maid](collection/post-hd-moon-metrics.json) and [Ripple Otter](collection/post-hd-otter-metrics.json) have measured rows. A long inventory still scrolls. Bestiary uses the recorded range, collapsing equal named endpoints. [Shop](collection/post-fit-shop-small.jpg) starts directly with permanent unlocks.
- Studio passed [PetsPanel](collection/post-engine-PetsPanel.json) 15, [Guide](collection/post-engine-Guide.json) 9, [Shop](collection/post-engine-Shop.json) 11 and [SleepEyes](collection/post-engine-SleepEyes.json) 1. [Fresh view](collection/post-fresh-small.jpg) delays the pen label. [Pearl](collection/post-sleep-pearl-small.jpg) shows closed eyes after the longer wait. [Offline comparisons](collection/eyes.png) cover 155 species at both scales in the corresponding spec.
- Earlier mock reload preserved [builds](collection/hd-builds-post-reload-small.jpg) and the [Loadouts pipeline](collection/engine-Loadouts.json) passed seven checks. This does not prove a production rejoin or 16-player performance.
- Follow-up fixes after the Studio build cover the [portrait truncation](collection/portrait-filter.jpg) in 7f2d48b1 and [static sleep in reduced motion](collection/eyes-reduced.png) in 98933628. The independent review caught the open eyes. The focused offline suite passed 55 with two engine cases skipped (PetsPanel, Loadouts). rbx-check passed through the 579-file compile and Rojo build. Repeat both fixes in Play.

[Current device restored](collection/post-device-restored.json) on the local QA instance. Compare [awake](collection/post-awake-all.json), [sleeping](collection/post-sleep-2.json) and [walking](collection/post-awake-walk.json) on five followers.

## WLD-01 | Final hub walk

Astra drove one local Studio client on 2482a136. In the first [walk](hub/post-walk-blocked.json) the active Core Ice occupied the exact crater center, stopping the character at the lip. The [last five checkpoints](hub/post-walk-arrived.json) were reached after it melted. A separate [uninterrupted walk](hub/post-route-arrived.json) passed 63/63 in 118.09 seconds at speed 16 during Blizzard. It ran from spawn through all 16 bases, west and east promenade, crater, north court and gate [into Birch](hub/post-route-end-small.jpg). No jumps or teleports were needed. The active block remains solid by design.

[Spawn](collection/post-fresh-small.jpg) shows the yellow trail and distant ice through the gate before the signs. The tutorial magnifies the actual first frozen pet. The physical block alone is too far away to identify the species. The test checks the block silhouette, not species recognition at this distance. The pen tag waits for a successful catch. [Sightline](hub/post-engine-HubSightline.json) 4/4, [Pens](hub/post-engine-HubPens.json) 7/7, [Ground](hub/post-engine-HubGround.json) 5/5, [PlacementLint](hub/post-engine-PlacementLint.json) 15/15. [Live lint](hub/post-lint.json) clear in all ten areas.

38417ead cleared the five remaining decoration contacts with the perimeter found by NSIE on 2,502 parts. Compare [base 1 before](hub/pre-west-base1a-small.jpg) and [after](hub/post-west-base1a-small.jpg), [base 11 before](hub/pre-west-base11-small.jpg) and [after](hub/post-west-base11-small.jpg), [drift before](hub/pre-drift1a-small.jpg) and [after](hub/post-drift1a-small.jpg).

[SpatialAudit](hub/hub-spatial-post.txt) included infrastructure in its 605 objects. No unresolved dressing contacts. The raw flags remain visible for review.

- 147 joins comprise 17 backdrop pairs, 29 bounds pairs, 74 bounds to boundary, 12 ground to boundary, one ground pair, four boundary pairs, seven bounds to gate and three gate to boundary. The outer shell and 17 distant backgrounds sit beyond the measured floor. Snowfield underlay is buried and five boundary walls extend two studs below grade.
- Scale checks point to 21 Shade, six Green, eight Frost, eight kerbs and two path ends. Two incidental short terrain patch alignments and one base row were reported. All five mirror groups are bases, court, kerbs and crossroads. Density used a grid extending over the backdrop with 91% empty cells and a peak of 13. Eight materials and 56 colour buckets across 4,663 visible parts. No tilted items.

## Portrait filters and Low FX | 7a53aac9

The 320 by 640 device shows [Common in full](collection/r7-portrait-filter-small.jpg) on its own row. Studio [PetsPanel](collection/r7-engine-PetsPanel.json) passed 16/16. The QA window [returned to Current Device](collection/r7-device-restored.json).

[Awake](collection/r7-low-front-small.jpg) and [sleeping](collection/r7-low-zzz-small.jpg) at the same close angle show the eye change on both Moon Maid and Striped Skunk. The HUD clearance check can suppress the letters at the top of this view. [At 15 to 16 studs](collection/r7-low-far-small.jpg) both pairs of letters are visible, [36 to 50 pixels](collection/r7-low-far-glyphs.json) at the original resolution. Compare [sleep](collection/r7-low-sleep.json) with [movement](collection/r7-low-wake.json). Eye parts returned to their awake sizes and the boards turned off. [SleepEyes](collection/r7-engine-SleepEyes.json) passed 2/2.

## WLD-02 and WLD-03 | Eight zones

See the [zone checks](zones/README.md) for the dressing audit, manual classification of flagged alignments and Studio evidence.
