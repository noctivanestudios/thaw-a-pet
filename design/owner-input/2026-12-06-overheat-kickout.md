# Owner input 2026-12-06: still-old mode buttons, beam not registering, kicked out of thaw

## Verbatim

> ти це не поправив як я просив
>
> виправлення промення немає. Я чітко наводжу на глибу, але воно не реєструє її.
>
> І інколи мене тупо викидує з розморозки глиби повністю, без причин

Screenshots: `img/2026-12-06-mode-buttons-still.png` (overheat bar and the 1/2 mode buttons still bottom
right: the build is main 7dda8cd, the beam and modes fix is still in its branch),
`img/2026-12-06-beam-not-registering.png` (cursor on a Small block, no beam taking).

## Coordinator diagnosis (Studio, live)

The server set the player attribute `Overheated` 49 s before the check: the "kick out" is the rev 114
overheat (Notify "overheat" ends Thaw focus; that block refuses TraceBegin for COOLDOWN 4 s, so aiming at it
"does not register"). No errors in client or server logs. The mechanic works as specified but the player
cannot read it: no clear warning while the meter fills, the meter sits in the bottom-right corner, a short
"Overheated" toast, and being thrown out of focus reads as a bug.

## Reading (default, reversible)

1. Overheat never throws the player out of Thaw focus. They stay in focus; the beam stops, the block shows a
   clear cooling state with a countdown; the beam works again when it ends.
2. The meter warns while it fills (colour ramp, pulse near the top, a hiss sound) and sits with the
   power-mode selector at the bottom centre (2026-12-05-beam-and-modes.md).
3. Aiming at a block on cooldown shows the cooling state instead of silently doing nothing.
4. Verify that "not registering" has no cause besides the cooldown (hit test on small blocks).

## Owner correction (verbatim) and revised reading

> НІННІ, ТА ПЕРЕГРІВУ НЕ БУЛО. Мене тупо в перші 10 секунд викинуло.
> Логіку перегріву лиши, я ж не прошу її прибрати

The overheat logic and its focus exit stay as specified (the "Reading (default)" above is withdrawn).
Evidence from the Studio analytics log: `ThawOverheat value=26 fields=amber,small,normal` (the server ended
an Amber Small block attempt at 26 % progress in Normal mode), while every crack before and after reported
`ThawHeat value=0` (peak meter 0 %). The owner saw no meter rise. So the server's replay counted an
excursion the client meter did not show: a false overheat (server/client corridor or moving-time
divergence, or excursion counted while the beam searched for a line the server does not draw there).
Amber capacity is 10 units = about 5.5 s of continuous moving off the corridor in one excursion.
Task (queued for the next free agent slot): reproduce with a trace replay of real samples, find why the
server meter fills while the client's stays empty, fix so the client meter always shows what the server
counts and no overheat happens without a visibly full meter.
