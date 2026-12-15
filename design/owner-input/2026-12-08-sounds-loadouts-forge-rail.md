# Owner input 2026-12-08: pet sounds, pet loadouts, Forge railway

## Verbatim

> І апдейт - звуки петів крім дефолтних того аби ти включаєш фолов або ставиш його на базу - прибрати. Це
> забагато мороки робити окремі звуки дшя петів
>
> Крім цього у меню петів треба буде зробити можливість робити швидкі білди для тих петів які мають за тобою
> слідувати і які будуть стояти на базі. Тобто готові набори, аби тобі самому не треба було листати інвертар
> кожного разу і вибирати.
> Також в інвентарі треба добавити опцію показати зверху інвентаря тих петів що слідують за тобою, і які
> стоять на базі
>
> Ще зміна - прибрати залізну дорогу в amber(ну там де піраміда), а добавити її у Forge. Вести вона має до
> закинутої і заваленої шахти, великої. Це заготовка на майбутні зони в оновлення.
> Аби виглядало органічно
>
> Плавильну і кузню у forge зробити красивіше. Може біля залізниці ще її поставити, а не на горі.
> Тобто аби залізниця вела до плавильні і кузні

## Reading (coordinator)

1. Spec rev 132, pet sounds: remove every per-pet voice (reveal, tap, idle chirp, runner bolt, species and
   size variants, Legendary+ unique clips). Keep only one default sound when a pet is set to Follow and one
   when it is put on Base (the same for every pet). Reason: per-pet sounds are too much work.
2. Spec rev 133, Pets panel: saved quick builds (loadouts) for the follow set and the base set, applied in
   one tap; and an inventory option that pins the following and on-base pets to the top of the list.
3. Spec rev 134, world: remove the railway from Amber Quarry (zone 2, the stepped "pyramid" mound). In the
   Obsidian Forge, move the smelter and smithy off the high ledges down beside a new railway and make them
   prettier; the railway runs through the smelter/smithy yard to a large abandoned, collapsed mine entrance
   (a hook for future update zones). Organic look (AGENTS.md decor rules, PlacementLint).

## Follow-ups the same day

> Менше уваги поки звертай тестуванню на телефоні. Це менш пріоритетно ніж завершення запланованих фіч і
> їх полірування. Але це теж треба буде зробити

Reading: desktop first; phone checks go to a deferred list, still to be done later.

> І зроби красивішу обсерваторію. Аби це була реальна повноціна будівля, у норм маштабі, і з інтерв'єром
> всередині

Reading: spec rev 135, Polar Observatory (zone 7 landmark, world/Landmarks.luau section 7) becomes a real,
full building at player scale with an enterable interior (telescope room, furniture). Queued after rev 134
(same file, same Studio slot).

> Sanctum біом трохи переробити. Давай ніби це мав бути біом похожий на першу зону(звичайно з іншими
> декораціями), але він заражений божественістю. Ніби hollow і corruption в Terraria. і показати, ніби де
> не де там ще є шматки нормального біому

Reading: spec rev 137, Sanctuary of the First Thaw (zone 9) rework. Base biome reads like zone 1 (snowy
birch woodland, but its own decor set), overtaken by a spreading "divine" infection (genre idea: a
spreading biome like Terraria's Hallow/Corruption; original look, nothing copied): gold/white crystal growth,
glowing ground, transformed trees and props, light motes. Here and there, patches of the untouched normal
biome remain, with organic, ragged borders between the two. Queued after rev 134 and rev 135 (same world
files and Studio slot).
