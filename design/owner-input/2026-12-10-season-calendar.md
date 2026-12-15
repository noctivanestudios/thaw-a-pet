# Owner input 2026-12-10: monthly season calendar (replaces the removed daily reward)

Verbatim (Ukrainian):

> Daily нагороди це фігня. АБО
> Можна повернути, але розтягнути їх на місяць, без скидання прогресу. І аби кожного тижня в кінці давайся унікальний спеціальний пет. І крім грошей ще бустери давались, і тд.
>
> Типу сезону. У некст великому оновленні прогрес скинеться, і будуть нові нагороди.
>
> Для реалізації цього використай щойно прибрану систему Daily Reward, але зміни її вигляд. зроби віконце більшим. І аби можна було листати горизонтально. Кожен день у вигляді карточки.

Summary: bring daily rewards back as a month-long season calendar; missing a day never resets progress; the
last day of each week gives a unique special pet; rewards include boosters etc., not only Coins; the season
resets at the next big update with new rewards. Reuse the removed Daily Reward system (spec rev 168 removal,
commit 9bb8cad) with a new look: a bigger window, horizontal scrolling, one card per day.

Context: the coordinator had flagged the D7 risk of removing the daily hook.

## Owner confirmation (same day)

The coordinator proposed three defaults; owner: "та та, правильно мене розумієш" (yes, you understand me right):
1. Season pets are account-bound and cannot be traded (no alt-account farming, keeps them exclusive).
2. Season pets are 4 new species with their own models (full model checks), not recoloured existing pets.
3. At most one calendar day per real day; missed days are never claimed in bulk.
Also proposed and not objected to: a 28-day season (4 weeks; days 7, 14, 21, 28 give the season pets, day 28 the
rarest); day rewards are Coins, boosts that go to the item inventory as earned (bound) items, and other small items.
