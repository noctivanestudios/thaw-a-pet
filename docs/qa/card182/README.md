# Bestiary, Princess Boris and Radiant Scar

Roblox Studio, 2026-12-12 | local mock profiles | GPT-6.3 Astra | no publication

## Final state

[Shieldhorn](p6-phone-shield.jpg) | [Princess Boris](p6-phone-briar.jpg) | [Trade](p6-trade.jpg) | [Picker](p6-trade-picker.jpg)

At 666 × 374 the two entries show the unlocked groups and swatches together. The grey line has a single space on each side of the bar. P6 fit and wish captures show Close, Back, six look buttons and no wishlist. Trade uses a local mock session view. The first row now contains the player's pets. Evolution stars and Starfall remain. The server no longer defines SetWishlist, sends lists, or generates new ones. Old profile keys are ignored. Trade 13/13, TradeHooks 1/1, TradeLayout 4/4, Wishlist retirement 2/2 and Album 21/21 in Play. This fixture does not prove a two-player exchange.

## Layout and regression checks

P4 predates the removal and spacing change. Retained to document the larger layout matrix. P2 and P3b are earlier functional tests. The current in-game name is Princess Boris and the stable internal key is sir_briar.

- [Landscape](p4-phone-shield.jpg), [portrait](p4-port-shield.jpg), [tablet](p4-pad-shield.jpg), [desktop](p4-desk-shield.jpg) and the same four displays for #155. All eight fit. Minimum text 18 px on phones, 22.5 on desktop and 28.4 on tablet. Phone touch targets at least 48 px. All six physical preview taps worked in both orientations. Readability 4/5 for dense notes, hierarchy 4/5 for gaps in portrait, controls 5/5. Very short synthetic viewports can still trigger scaling below those sizes. These were Studio emulations.
- [Unknown entry](p4-phone-locked.jpg) and [list header](p4-desk-header.jpg). After a rapid close and reopen the selection and Back still worked. See p4-port-now-reopen-input.json. A previously delayed hide could remove Back, so the panel now follows open/close callbacks.
- Archived p3b-PurchasesEngine.spec.json checks the in-memory boost increment during the receipt grant separately from a concurrent achievement. The mock does not certify production persistence or unlock the inventory rollout.

## Princess Boris

[Three quarters](q34f.png) | [Side](left.png) | [Face in Studio](p4-boris-beard.jpg) | [Poses](table-briar.md)

- Both moustache pieces and beard use #472939 on the base model and the same palette treatment on every variant. Studio PetFairyArt 2/2, 17 poses and rig pass. 96 frames of motion with a 38° wing swing. Contact samples in p3b-nsie.txt. Artist rated face and dress 5/5 and wings 4/5 because one wing sits behind the body at three quarters.
- #155 Legendary, Obsidian Forge. Catalog 8/8 and gate Need=106. [Closed gate](p3c-closed-gate.jpg). P4 catch used QA assistance to position the character, not a natural wait-time measurement. FairyEconomy 4/4, PetMeta 21/21 and PetMetaEngine 6/6. The 19,000,020 coins on first catch came from forge.epic and birch.medium, per p4-rewards.json. Repeat capture and passive income gave zero. Aura and huddle checks in p3b-aura.json.
- The offline ice silhouette check now shares paired opaque gold details on three species. 1,249.33 parts per sample of 36 ordinary blocks on average against the 1,250 budget. Crystal has separate geometry. Frozen readability is still tracked in CNT-02.

## Hazard retest

[Bank](p6-bank.jpg) | [Pool](p6-pool.jpg)

P5 exposed early damage because the first check included time before entry. P6 starts the clock on the first positive sample. The bank took hearts at 0.766, 3.066 and 5.417 seconds after arrival. The pool took them at 0.616, 2.917 and 5.267. Both respawned at the hub with three hearts. See the P6 heart, cue and respawn captures. The raised rim stayed safe for 5.58 seconds in P5. Hazard 6/6 and Hearts 4/4 in Play. SCAR-07 also requires independent world and analytics checks.
