# R365 · Exhibit animation and pen swaps

2026-12-13. Solo unpublished Studio scratch, 0/0 dev Mock. 691/691 startup source and editor hashes matched the serving tree after the 6df8f553 sync. [Detailed observations and tested module hashes](results.json). [The four real exhibit slots](r365slots.jpg).

| Check | Result | Evidence |
| --- | --- | --- |
| Startup and assignments | Pass | ExhibitController built base 1, four slots open. QA grantPet and exhibit place accepted six grade 9 pets, replacing the first two occupants. Wiggle Grub, Honey Queen, Eclipse Owlbear and Lookout Meerkat remained. |
| Near, far and turned away | Pass | Near tier 2, 24–25 plinth turns and 64 relative pose changes each on repeat. At 72 studs tier 1 posed 10–11 times without plinth yaw. Looking away tier 0 had neither pose nor yaw changes. |
| Real slots under load | Pass | With 24 additional local nearby models the real four fell to tier 1 within turning distance. 10, 11, 10 and 10 yaw updates in 1.051 s, each paired with a relative pose change on that frame and zero unpaired changes. |
| Low effects | Pass for rendering, UI activation unverified | All four Glint emitters were off at the first rendered Low frame. All four came back at the first rendered normal frame. A separate Heartbeat listener observed the old 4 on the state-change callback and zero on the following callback 15.5 ms later. No plinth rotated in Low. Creature poses continued. |
| Six pen swaps | Pass in a synthetic fixture | 16 local attribute providers, 14 grade 9 pets per pen. Six disjoint swaps between two groups of six. Every transition released all old models before building the new 84. Peak 84 and zero children after cleanup. No multiplayer proof. |

## Procedure and limitations

Use QA runTests on a single idle player. 93 passed, 0 failed, 2 skipped. ExhibitSize 4, FollowFormation 11, Exhibit 24, Qlt02 13, Spark 9, CrowdBudget 4 and PetAnim 28. Exhibit EXH-01-AC1 still needs an actual leave and replacement join. AC3 needs the ten-minute offline rejoin without a QA backup.

For the motion probe, aim a temporary camera toward (-160, 2, -111) from offsets (24, 8, 0) and (72, 8, 0), then turn it away. Sample the model pivot and its parts relative to the pivot on RenderStepped for 1.05 s. The first near sample used a 0.0001 pose threshold and observed one yaw-only Owlbear frame. The repeat and the contention test used 0.00002. The repeat observed none. For contention, draw 24 temporary Dusty Mole models closer to the camera and move the offset to (30, 8, 0).

The virtual Settings pointer and Return attempts did not activate the Low effects toggle. The glint check used the standard client SettingSet request in Mock. The shown state and both GlintController.count and enabled Glint emitters were recorded without overriding the controller. The original setting was restored.

The pen test used a temporary client copy exposing the same selection, clearBase and syncBase loop, with observation after each operation. Camera positions alternated between (-110,8,90) and (110,8,90). Local folders supplied BaseIndex, ExhibitSlots, ExhibitBought and Exhibit for the real streamed pedestals. The stage was separate from Workspace.Exhibits. Swap row fields are operation, built pens, model count, staged model count and pen indices. No other player or live profile was created.

No Studio MessageError or game sound sources. The local ConfigService, asset 203785492 type mismatch and Studio camera restoration warnings appear in results. All fixtures were removed. Camera returned to Custom, both windows ended in Edit. FollowFormation changed on disk during the run. The other 690 sources were unchanged and all 691 matched refreshed Rojo and editor buffers. These tests cover the startup version.
