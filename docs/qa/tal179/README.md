# Talents and synergies | Play | 2026-12-12

## TAL-01

The old G1 F-1 failure was a deferred achievement payment changing the income baseline after the grants. 2b7ffe3 takes the baseline after the deferred work and restores achievements and boosts. First PetMetaEngine run on each fresh Play passed on [desktop](desktop-tests.json), [A06](narrow-tests.json) and [desktop again](desktop3.json), 5/5, 5/5 and 6/6 respectively. The last run includes the new ExhibitAction auto test with two protected followers, a Thaw talent, a better duplicate, a lower gross but higher steady-income swap and a stored earner for each remaining slot. PetMeta passed 21/21. Exhibit passed 23, with two unrelated leave/rejoin cases skipped. The files here include the named suites only. The separate Flight readiness test failed in A06 and the third Play, tracked [separately](../2026-12-12-encounters.md).

PetMeta.spec verifies 55 talents and 18 skills, including three fairies, across 154 species. It tests each kind, star scaling, cap, duplicate priority, off-show baseline, removal effects with PetMetaEngine, and the legacy bound Lynx. The pure Show best test also rejects a swap that would lower income. Bonuses.recompute uses the server profile. ExhibitAction takes action, pet id and slot only.

[104 measured states](frames.json) from 13 HeatHud safe frames, using HudLayout.compute and cardRect with the live panel's UIScale and card dimensions in Play. These are layout simulations, with a separate native A06 emulator review. Each selected detail stayed visible. Every visible bonus fitted, at least 18 px high and at most 40 characters, with no overlap with another visible stats label. The interrupted Uncommon selection was repeated in isolation and only the clean result is included. GPT-6.3 Astra rated legibility 5, colour distinction 4, spacing 4 out of 5.

| Matrix key | Observed |
| --- | --- |
| 2 | [Active Mosscoat Badger](narrow-tal-on.jpg) Cooling +5% in #f2f7ff |
| 2-off | [Same pet removed](narrow-tal-off-same.jpg) in #aeb8c9 |
| 1 | [Second copy](narrow-tal-copy.jpg) in #aeb8c9 |
| 3 and 4 | [Dawnmane Qilin](narrow-tal-max.jpg) and Eclipse Owlbear both show (max) |
| 5, 6 and 7 | Puddlehop, Barkquill, Ripple Otter have no bonus row |

At L4 the Bestiary names [Cooling](narrow-l4-talent.jpg) and [Magnet](narrow-l4-skill.jpg) without values.

## HDL-01

Revision 179 counts the three existing fairy pairs alongside the original 21. PetMeta.spec pins every member, unit, location, reveal stage and slot limit, including protected, inactive, offered and missing copies and mixed placements. The repair fixture runs HuddleLogic.sanitize and step on malformed and historical data. The four groups appear, three complete, with the released Tunnel Ferret still named and unowned. These are the same functions called by Migrate and the quiet onLoaded before the first recompute. The fixture ran in both Studio and Lune. No real save was written.

PetMetaEngine ran the guarded commands against a temporary QA profile. The third run additionally dispatches five HuddleFollow requests in a burst. Like HuddleBase, two reached the handler and three were rate limited. Huddle cards are intercepted in the test, synced player views are compared before and after. The release and rejoin semantics use the saved profile fixture. Earlier independent evidence in [G1](../STUDIO-G1-ENGINE-2026-12-10.md) and [closure audit](../CLOSING-2026-12-10.md). No changes to remote signatures, persistent schema, grant logic or production data.
