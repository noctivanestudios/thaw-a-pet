# Owner input 2026-12-08: expand the Sanctum, giant tree, what makes the last zone special

## Verbatim

> Ми можемо розширити Sanctum? Зробити його з двох зон? Або не знаю як краще.
> Я хочу як декорацію гіганстьке дерево - ближче до Minor Erdtree з Elden Ring. Але зараз в зону воно не влізе.
> З іншого боку - чим має бути особлива Sanctum щоб вона аж на стільки виділялась і була сильно більшою ніж усі
> попередні зони. Маєш пораду по цьому? Аби не обісратись з погляду геймдизайну і того, що далі гра
> розширюватись у інші напрямки(типу печери, пекло, небо і тд. Sanctum буде кінцевою зоною цього першого напрямку)

## Facts

Every zone is 240 x 440 studs in one chain towards -Z; the Sanctum is the last link, so it can grow in -Z
(and wider) without moving any other zone. Zone multipliers chain birch 1 ... sanctum 10 (rev 136 economy).

## Coordinator recommendation (sent to the owner, awaiting decisions)

One Sanctum zone (one unlock, one price, economy chain unchanged) in two parts:
1. Outer Reach (current 240 x 440 content, rev 137 round 2): infected woodland with surviving pockets.
2. Inner Grove (new, about 360 x 400 behind it): the giant tree, gated by in-zone progress, not coins.
Giant tree: ORIGINAL design (Minor Erdtree only as a scale/mood reference): "the First Thaw tree", the
source of the warmth that turned the land; seen from far (pillar of light / glow), climbable roots, the
endgame social event at its roots (a huge shared heart block, co-thaw). The tree is the nexus for later
branches: roots lead down (caves, underworld), crown leads up (sky) - one sealed hook each, no more.

## Owner decisions (2026-12-08, verbatim)

> Core Ice лишити, але поправити.
> Зробити другу частину зони Sanctum зробити, але вона відкривається тільки якщо ти 75% петів з Overworld зловив
> Має бути одне велике дерево.
> Та, зробити там біля дерева Велику брилу льоду яка випадковим чином появляться(але подумати як зробити так, аби
> не робили server hopping заради неї)
> Монумент у першій частині зони прибрати. На місці нього - кратер від вчогось, що почало поширення божественості у
> цій землі. Осколки землі і цього чогось які висять в небі - лишити. Дерево - вже наслідок
> Переназвати цю зону загалом. Sanctuary of the first thaw не підходе. Біля дерева не робити ніяки натяки на
> майтбутні зони.
> На стіну перед входом у sanctum оці св'яті плями треба натикати. Ніби воно помало поширюється, але поки це ще ок
> [img/2026-12-08-sanctum-gate-wall.png]

Earlier in the same talk the owner agreed Core Ice feels like an ordinary block ("Я ніби не відчув різниці зі
звичайною брилою") and liked the heart-block event (scale with players, phases, contribution reward, unique
drop, an announced rare moment) — "круто".

Summary:
1. Core Ice stays, reworked (scale with players, phases, contribution share, announce, a reason to join).
2. Sanctum part 2 opens only after catching 75 % of the Overworld species (the Bestiary).
3. Exactly ONE giant tree (in part 2); the part 1 heart tree goes.
4. A huge ice block near the tree appears at random; design it so server hopping does not pay.
5. Part 1: the sun-gate monument goes; a crater from whatever started the divine spread takes its place; the
   floating earth shards and shards of that thing stay; the tree is a consequence.
6. Rename the zone (not "Sanctuary of the First Thaw"). No hints of future zones at the tree.
7. Polar side wall at the Sanctum gate: holy patches creeping onto it (slow spread, still fine for now).

## Owner answers to the rev 147 questions (2026-12-08, relayed by the coordinator)

No verbatim text in this branch; the coordinator relayed these in the SCAR-04 brief.

- The 75 % counts every Overworld species outside the inner area: the 8 chain zones' species minus every
  species with `area = "inner"` (rev 148's 4) and any event-only species. Today 91 of 121 (Glimmeye
  merged), 111 of 148 with rev 148.
- Traded pets count: found is the Bestiary's own flag (`album[sp].d`), whatever the source (own catch,
  trade, Ember, Core Ice, comet). An inner-only species never counts, even when traded.
- Built in SCAR-04 (`Logic/HeartwoodLogic`; docs/notes/RADIANT-SCAR-147.md "SCAR-04 as built").

## Owner answers to the rev 147 questions (2026-12-08)

- Traded pets count toward the 75 %: **yes** (inner-only species never count).
- Great Ice reward: a Legendary+ pet with the Radiant look, **up to 2 per day**: yes.
- Radiant Sentinel: **an inner species**, not a Great Ice exclusive (the Radiant look is the exclusive).
- Core Ice reason to join besides the contribution Coins: **both** Core Warmth (thaw x1.2 for 5 min) and a
  cosmetic counter toward a title.
- 75 % stays (owner's number). Names Heartwood, Great Ice, Starkeeper, Radiant: kept (not objected).

> [img/2026-12-08-amber-adit-bigger.png] давай більшим це зробимо
(the Amber adit on top of the hill: make it bigger; passed to the rev 146 Amber quarry agent)
