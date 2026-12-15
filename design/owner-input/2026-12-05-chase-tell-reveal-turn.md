# Owner input 2026-12-05 (night): chase arrows, reveal turn, Notes badge

## Verbatim

> І що це за жовті лінії стрілки коли тікає пет? Виглядає огидно і не виглядає що воно на щось впливає
> Прибери їх.
> Також коли для пета появляється картка вперше(бо я його раніше не ловив) не починай його крутити, поки він
> повністю не появиться. Тобто з невеликою затримкою
>
> і я просив цей червоний кружечок з цифрою прибрати

Screenshot: `img/2026-12-05-notes-badge-again.png` (Notes rail button with the red "3" badge).

## Reading and resolution

1. The yellow lines are the rev 73 cut tell (a gold chevron on the ground before a runner cuts sideways).
   Removed in spec rev 123; the runner's lean stays as the tell.
2. A new species' reveal card: the model stands still until 0.35 s into the show beat (after the burst),
   rev 123 (`RevealTiming.turnStart`). Known species turn from the start as before.
3. The red Notes count badge was already removed in rev 107 (HUD owner fixes, merged in Integration 4);
   the Studio build the owner played was older (main before Integration 4). Also the Notes panel is replaced
   by Achievements (rev 111, no count badge). Nothing new to build; verify in the next Studio batch.
