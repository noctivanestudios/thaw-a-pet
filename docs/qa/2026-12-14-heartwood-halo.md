# Avatar of Heartwood | 2026-12-14

The owner reported a white point through the hair and requested light obscuring the head in play. At f9e7a94c a 30-degree panel protruded on one side. The original front outline stepped 0.49 studs at Y 15.76. The tilted panel also produced a smaller step. The fix replaces four panels with an opaque sphere, two softer rims and a depth-tested particle glow when summoned.

- Independent geometry check on bd006278, integrated as 39b3d4c6. Front ray scan at 0.01 studs found no left/right difference and no steps over 0.075 studs from Y 15 to 18 in the front and both 28-degree views. All 154 visible parts connected.
- Lune companion lifecycle at 0af69aef passed with 84 trace syncs. Covers static preview, live source, 14 motors, 140 welds, summon, removal, respawn and cleanup. Across 168 offline poses all 128 unchanged non-Neon parts matched the previous movement within 0.000004 per matrix component.
- Static check passed for 712 files, no errors or warnings. The running Rojo project on 34880 returned matching server source in ServerScriptService. No Studio was connected for an engine check.
- Local evidence under `Sandbox/thaw-a-pet/Archive/2026-12-14/Art/halo213` includes comparison.jpg, gallery.jpg, parts-sat.json and smooth.mp4. Offline images show geometry. They do not reproduce Roblox particles or exposure.

Next in a muted connected Studio session, inspect the owner preview, summon and turn in sun and shade, check light at minimum and maximum graphics quality and behind a wall, then dismiss. Verify a solid centre, soft corona, readable shoulders, no visible face, and no light after dismissal.
