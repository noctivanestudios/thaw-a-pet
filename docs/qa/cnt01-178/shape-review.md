# CNT-01 shape review, 79844c8

The shared builder exported 154 species in six variants (924 models, zero failures). Excluding the sequential part order field, the only differences from the earlier cnt01-178/dump.json are the three edited species. The NSIE seam check had zero findings over 154 species. The three changed species passed all 51 motion states in table-after.md. Both Selene and StyLua checks passed. In patched-builder.log PetBuilder.spec passes 28/28 with the integration branch's one-line DOM fix in 6e7aef0. The isolated base lacked that test-only PivotOffset field (final-builder.log, 27/28).

inspect.png shows three groups, each in rows of reference, old twin and revised twin. The four silhouettes on the left and four color renders on the right are 64 px each in card, front, right and back order. detail.png shows the three revised models at 224 px. The catalog recheck used all 11,781 pairs. scores.csv and families.png are the companion data.

| Changed pet | Cue | Parts | Prior card overlap | Revised card overlap | Revised mean of 4 views |
|---|---|---:|---:|---:|---:|
| Spore Dragon | Mushroom fan wings, matching head buds | 39 | 97.04% | 70.39% | 62.98% |
| Arctic Kit | Side-swept brush, flared collar | 30 | 93.94% | 66.39% | 58.85% |
| Lilynewt | Flower and raised leaf, wider head, splayed toes | 28 | 81.9% | 61.81% | 48.77% |

These are offline Blender images made from the exported Roblox primitives. A separate reviewer handles independent visual assessment and live Studio checks.
