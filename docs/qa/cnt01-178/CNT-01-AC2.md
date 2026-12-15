# CNT-01-AC2 | Independent visual recheck | 2026-12-12

**PASS for the 154 active species at 64 px on cc725d2.** All three previously indistinguishable pairs now have structural differences visible in the card and another angle. No remaining pair read as twins on the phone sheets. This is a GPT-6.3 Astra offline visual assessment. It does not measure live Studio lighting, animation or physical phone performance.

## What changed

The original review on d345651 failed three pairs. A fresh integration-10 export at cc725d223af6e0d845ea9233d385eafc2c87614d matches the entire decoded artist export at 79844c8. The catalog is unchanged. Excluding global part-order counters, the only changed models are Spore Dragon, Arctic Kit and Lilynewt. The 154 combinations of body plan, ears, tail and feature description are unique.

I scored each pair from 1 to 5. Clarity covers the outline of the defining feature, distinctness covers separation from its closest lookalike, and readability covers the whole color card at native size. A 5 reads immediately, a 4 has a minor small-detail limitation, a 3 needs closer inspection, a 2 is ambiguous and a 1 is indistinguishable. Scores describe visual judgment. Silhouette intersection over union (IoU) helps locate likely twins and is not a pass threshold.

| Pair and final blind numbers | Card IoU before to after | Four-view mean before to after | Clarity / distinctness / readability | Judgment |
| --- | --- | --- | --- | --- |
| Obsidian Drake 058 / Spore Dragon 004 | 97.0% to 70.4% | 96.0% to 63.0% | 5 / 5 / 4 | Spore Dragon's broad raised caps and short stalks separate from the pointed horns and bat wings of the drake. The cap spots are tiny, but the arch carries the shape. |
| Striped Skunk 098 / Arctic Kit 086 | 93.9% to 66.4% | 92.5% to 58.9% | 4 / 5 / 4 | The kit has a low, squared brush and broad cheek outline instead of a diagonal plume. The brush is clearest in profile. White fur loses contrast on the pale card. |
| Ember Salamander 028 / Lilynewt 114 | 81.9% to 61.8% | 80.6% to 48.8% | 5 / 5 / 4 | The raised flower breaks the flat head line. A broad green brim and pink petals stay visible even though both pets retain orange bodies. The face below the brim is small. |

## Strongest remaining matches

| Pair | Reason for inspection | Clarity / distinctness / readability | Judgment |
| --- | --- | --- | --- |
| Walrus Pup 061 / Tide Seal 129 | Highest mean IoU, 90.5% | 4 / 4 / 4 | Similar frontal contours. The walrus has a long downward tusk projection in card and side silhouettes, with two ivory tusks clear in color. The seal's whiskers extend sideways. |
| Tidepool Slime 016 / Gilded Slime 025 | Highest card IoU, 92.4% | 4 / 4 / 4 | A branching fan with open gaps versus a compact cluster of pointed crystals. The distinction is strongest from the front. Both retain their respective crests in the card. |
| Puddlehop 054 / Cap Toad 144 | Highest masked card color-vector similarity, 0.908 | 4 / 4 / 4 | Separate raised eyes versus a flatter bridged brow with a cap overhang. The mushroom projects behind the head in profile. |

The revised kit's closest mean silhouette is Cheeky Gopher at 61.1%, and Lilynewt's is Comet Seal at 64.4%. Neither inherits the old confusion. Spore Dragon remains closest to Obsidian Drake at 63.0%. Other close families remain distinguishable by the snow hare's long feet versus the moon rabbit's mortar, the puffin's deep projecting beak versus the penguin's short bill, and the crabs' differing claw spans and shell heights. The plant and heroine groups share some fx lists but have distinct intrinsic shapes.

## Evidence and reproduction

Local folder `C:/Noctivane/Sandbox/thaw-a-pet/cnt01-178-final/`. The earlier comparison set remains in the sibling `cnt01-178/` directory.

- `before-after.png` pairs the three prior failures with their corrected renders. `families.png` compares close groups and `nearest.png` checks the revised pets against their two closest matches by mean IoU, card IoU and masked color similarity.
- `black-q34f.png` and `color-q34f.png` show all 154 normal pets at native 64 x 64 pixels. Front, right and back sheets use the same randomized order. Inspect at 100%.
- `blind0.png`, `blind1.png` and `blind2.png` cover 65 distinct high-risk pairs. Each row shows the two card masks, two front masks, two right masks and two color cards. I reviewed these and the complete phone sheets using reshuffled numbers before matching the new key. The three prior failures were known from the earlier review.
- `scores.csv` covers all 11,781 unordered pairs. `key.csv` associates blind numbers with species. From the full ranking I selected the top 40 by mean IoU, 24 each by card IoU and RGB-vector cosine similarity, and 12 per orthographic view, removing duplicates. The four-view mean uses the card, front, right and back masks. Front and back are correlated mirrored projections. Color uses the foreground RGB vectors after background subtraction.
- `node tools/pet-audit/run.mjs --steps export` produced 924 models with zero failures. The SHA-256 of `dump.json` is `D158A104D3BD068100AEFC2756FD7DC278867C6F8522DFFF4ED87765B9388C71`. The sandbox copy `cnt_render.py` uses the repository Blender renderer's geometry, cameras and shading and enables the object-index pass for selected views. Render options were `--mode render --res 64 --views front,right,q34f,back`. All non-background indices contribute to the solid black masks. `judge.py` uses shuffle seed 17812. `changes.py` creates the before/after sheet.
