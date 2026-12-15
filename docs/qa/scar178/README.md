# SCAR-01 | Radiant Scar | 2026-12-12

The found species panel previously had a rarity chip and a plain habitat line. f72fecc styles the habitat itself as a badge, with no new row or separate discovery logic. The client draws it only when the server has revealed a nonempty list of zones.

| Surface in Play | Measured text inside available size |
| --- | --- |
| [Polar barrier](scar-gate-visible.jpg) | [RADIANT SCAR](scar-gate.txt) 623 x 100 inside 809.6 x 104, with the transient QA huddle modal hidden for the image |
| [Golden Monkey #112](desktop-chip.jpg) at 1967 x 1124 | [Lives in Radiant Scar](desktop-chip.txt) 178 x 22 inside 218.75 x 35 |
| [A06 simulation](narrow-chip.jpg) at 705 x 338 | [Lives in Radiant Scar](narrow-chip.txt) 147 x 18 inside 175 x 28 |
| [Trophies, zone 8](scar-menu.jpg) | [Radiant Scar](scar-zone8.txt) 156 x 30 inside 230 x 35 |

GPT-6.3 Astra rated the desktop names 5/5 for readability, fit and consistency. No physical handset was used. [Play results](../active178/scar-core-tests.json) include 3 RadiantName, 5 Analytics, 12 Zones and 9 ZoneGate passes with no failures or skips. Use Studio for AnalyticsService, which the offline DOM does not implement. RadiantName checks display strings, Starkeeper, stable internal ids, SunRay and save reload. No analytics field, remote or profile changes. The panel rerun covered the new chip. This targeted result does not imply a full launch suite pass.
