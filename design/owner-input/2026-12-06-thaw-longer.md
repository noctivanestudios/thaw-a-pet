# Owner input 2026-12-06: segments thaw 2x longer; stronger rarity multiplier

## Verbatim

> Збільш тривалість розморки усіх сегментів тріщин в 2 рази. Бо я немаю з magma cannon мати змогу
> моментально розморожувати сегменти у pine gorge. І сильніши збільши множник за рідкість

## Context (coordinator)

Main still has the R14 Heat speed-up (Magma 1000 Heat in Pine, zone heat 300: ratio 3.3 -> about x2 faster)
and the rev 105 instant rule (a layer whose dwell is under 1 s closes at once), so Pine segments pop.
Rev 124 (Heat = access only, branch not merged yet) removes the speed-up; this request doubles every
segment's thaw time on top and makes rarer blocks take noticeably longer.

## Plan (one economy pass after Integration 7, together with the rarity income rebalance and the OVH-03
## pacing, so prices are refit once)

- R14 base seconds x2 for every class and zone (Small Common 3 s -> 6 s at full-speed Heat, no boosts).
- Rarity thaw factor stronger (draft, Common..Divine): 1, 1.2, 1.45, 1.9, 2.8, 4.2, 6, 8.5, 12
  (today 1, 1, 1, 1.35, 2.3, 3.8, 5.2, 6.5, 9.2; rev 124 x0.8 on Legendary+ is superseded).
- Instant rule (dwell < 1 s) and R45 thresholds re-checked so Magma in Pine never melts segments at once.
- The owner's earlier targets (Epic about 15 s, top rarity about 45 s with a full kit) are replaced by the
  new times table, shown to the owner before merge.
