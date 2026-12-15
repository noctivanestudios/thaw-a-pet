# Owner input 2026-12-05: Heat counter size, Notes count badge, Bestiary header separator

## Verbatim requests (with screenshots)

1. Screenshot: the Coins pill "215K" beside a smaller Heat counter "315".
   "шрифт вогників має бути як шрифт монеток по розміру. І розмір поля загалом такий ще."
   (The flames' font must be the same size as the coins' font. And the field's size overall like that too.)
2. Screenshot: the Notes rail button with a red "1" count badge.
   "У мене кнопка Notes поломана. Прибери це показування кількості чи то активних квестів червоним"
   (My Notes button is broken. Remove that red display of the count of active quests.)
3. Screenshot: the Bestiary header bonus line "+2% income  Heat +5%".
   "тут розділення через |"
   (Here, separate with |.)

## Reading (spec revision 107)

1. The Heat counter (flame + number, rev 91) takes the Coins pill's height, number size and icon size on
   every layout (`HudLayout.statSize`). The placement rules stay: beside the Coins pill with a 12 px gap
   where both fit at their widest, under it where the column is too narrow, hidden where it cannot fit.
2. The Notes rail button shows no count badge and no badge pulse. Nothing else used the count badge, so
   `HudController.setCount`/`count`/`pulseCount`, `HudLayout.countBadge`/`badgedIcon` and
   `NoteLogic.openCount` are removed; the clipboard icon keeps the rail's normal box. The button still
   opens the Field Notes panel.
3. `AlbumLogic.headerBonus` joins its parts with " | " ("+2% income | Heat +5%").

Details: `design/DECISIONS.md` "spec revision 107", `docs/notes/HUD-HEAT-NOTES.md`.
