# Reference shots (GAME_SPEC §7)

Every shot is captured from our own build (no outside images), at 1670x1080 in Studio unless noted,
and judged by an independent reviewer before the feature that builds it is marked done. File name =
shot id + `.jpg`. Cameras are world positions (studs); "look" is the look-at point. Zone entry z for
zone i is `-194 - (i - 1) * 464` (`Biomes.entryZ`).

| # | Shot id | Shows | Camera | Look | Captured by feature |
|---|---|---|---|---|---|
| 1 | `hub-spawn` | the lobby from a player's spawn: Heat Tower, pens, gate to zone 1 | (0, 8, 90) | (0, 6, -60) | WLD-01 |
| 2 | `thaw-focus` | Thaw focus on a block: beam, seam, heat meter (player view) | player camera in focus | the block | ICE-03 |
| 3 | `catch-chase` | a freed pet running, the catch ring closing (player view) | player camera | the pet | CAT-01 |
| 4 | `reveal` | the reveal card of a caught pet with its rarity | player camera | the reveal UI | JUI-01 |
| 5 | `zone-birch-entry` | zone 1 from its entry, UI hidden, zone nameable | (0, 10, -200) | (0, 4, -320) | WLD-02 |
| 6 | `zone-amber-entry` | zone 2 from its entry | (0, 12, -664) | (0, 4, -784) | WLD-02 |
| 7 | `zone-coral-entry` | zone 3 from its entry | (0, 12, -1128) | (0, 4, -1248) | WLD-02 |
| 8 | `zone-pine-entry` | zone 4 from its entry | (0, 12, -1592) | (0, 4, -1712) | WLD-02 |
| 9 | `zone-forge-entry` | zone 5 from its entry | (0, 12, -2056) | (0, 4, -2176) | WLD-03 |
| 10 | `zone-grotto-entry` | zone 6 from its entry | (0, 12, -2520) | (0, 4, -2640) | WLD-03 |
| 11 | `zone-polar-entry` | zone 7 from its entry | (0, 12, -2984) | (0, 4, -3104) | WLD-03 |
| 12 | `zone-sanctum-entry` | zone 8 from its entry | (0, 12, -3448) | (0, 4, -3568) | WLD-03 |
| 13 | `frost-barrier` | the zone 1 exit barrier: next zone name, price, three frozen rarity blocks | (10, 12, -585) | (0, 10, -640) | ZON-01 |
| 14 | `exhibit-full` | a base with every pedestal filled and the collector | base camera from `HubLayout.base(1)` | the pen | EXH-01 |
| 15 | `trade-window` | the trade window with two offers (player view) | player camera | trade UI | TRD-01 |
| 16 | `ui-hud-phone` | the HUD at 667x375 (Device Simulator) | player camera | HUD | CORE-08 |

Working captures and before/after review sets live in `art/review/`; they are not references.
