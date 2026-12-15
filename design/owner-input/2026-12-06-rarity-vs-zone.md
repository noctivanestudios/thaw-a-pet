# Owner input 2026-12-06: rarer pet of an older zone earns less than a Common of the next

## Verbatim

> І дивись, проблема. Мені з Amber епічного пета важче було розтопити(я маю на увазі більше heat треба було)
> ніж звичайного пета з некст зони, але грошей приносить він сильно менше. Як так. Троха треба перебалансити

## Coordinator check

Amber Epic (Large block, Heat need 30 x 5 = 150) earns 10 x 12 = 120/s base; Coral Common (Small, need 100)
earns 100 x 1 = 100/s; with Spark the Epic often earns less, and it also thaws and catches slower. Each zone
multiplies income by 10 while Epic is only x12 over Common. Proposal by the economy designer:
`docs/notes/RARITY-REBALANCE-PROPOSAL.md` (design only; implemented after rev 118/124 land).

## Owner answer (verbatim)

Coordinator asked: approve Epic-and-rarer income x3.75 (docs/notes/RARITY-REBALANCE-PROPOSAL.md, branch
rarity-rebalance f33edcf)? Raise Uncommon and Rare too? Owner:

> ні, для uncommon і rare не чіпай поки

Reading: Epic+ income x3.75 goes ahead (Epic 45, Legendary 150, Mythic 410, Celestial 1100, Transcendent
3400, Divine 12000); Common/Uncommon/Rare unchanged. The Starter Pack question is moot (pack removed, rev
128). Implemented in the economy pass after Integration 7 together with thaw x2 and the stronger rarity
thaw factor (2026-12-06-thaw-longer.md), one price refit.
