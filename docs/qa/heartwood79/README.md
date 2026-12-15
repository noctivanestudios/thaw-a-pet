# Heartwood crossings · 12 December 2026

The old Edit bake still contained v76 beams after the play build moved on. In v78, the new turn intersected the stepped wall and its overhanging snow. In v79, each side of the turn follows the ledge at its own height. The two short offshoots and the underside still enter snow to keep contact.

| Fixed view | What to check |
| --- | --- |
| [v76](v76.jpg) | Straight slab crossing the wall |
| [v78](v78.jpg) | Snow cuts the crest |
| [v79 Edit](edit-user.jpg) and [Play](play79-user.jpg) | Continuous raised bend |
| [1](edit-hook1over.jpg) · [4](edit-hook4over.jpg) · [5](edit-hook5over.jpg) · [6](edit-hook6over.jpg) | All four crossings from above |
| [1](play79-hook1under.jpg) · [4](play79-hook4under.jpg) · [5](play79-hook5under.jpg) · [6](play79-hook6under.jpg) | Contact from below. The camera is tight at 4, so use the geometry audit too. |

Strict Edit rebuild from 36ec4b59 and a new Play session both reported Heartwood `8c58541c:2954`, lint 0 and zero Over pieces. [Edit](edit-scene.json) and [Play](server-scene.json) exports contain the same 208 parts with identical SHA-256. See [contact audit](audit.txt) for unchanged collision settings, no disconnected pieces and 0.49–0.51 studs of seat at Wrap4. The final two segments on 5 and 6 drop off the wall toward the ground.

[NSIE](nsie-79.png) and [ridge measurements](grip79.txt) show 1.36 studs minimum exposure at the upper bends, 0.61 at the side. HeartwoodWorld 25/25 in Lune, including per-facet ridge samples against walls in both zones. PlacementLint and CoplanarLint clean. Rebuild Edit after geometry changes and compare the exact signature with a fresh Play session. A version number alone missed an intermediate bake during this check.
