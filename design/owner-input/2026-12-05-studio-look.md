# Owner input 2026-12-05 (late): watching Studio on main f654756 (Cracks rev 105 live)

## Verbatim

> це якийсь жах. Лінії занадто широкі і не пропорційні. Що з головою персонажа. Чому зверху миганє якесь
> віконце про blizard. Появляється і моментально пропадає
>
> І що за ?
>
> Я ще не розумію що таке huddle

Screenshots: `img/2026-12-05-wide-lines.png` (a small block in Thaw focus during a Blizzard: seams drawn as
fat white bars with dark rims, chunky and out of scale with the block; the player's head looks wrong),
`img/2026-12-05-huddle-card.png` ("Huddle complete!" card for Pond Pals showing one pet icon and a "?"
member, "Catch speed +15%", Close).

## Reading

1. Rev 105 overshot: the drawn seams are too wide and not in proportion to the block. They must be thinner
   and scale with the block/face, while hits stay easy (the corridor may stay generous).
2. The character's head looks broken in Thaw focus (likely the focus fade hides the head but not its
   accessories, so glasses/hair float) — find and fix.
3. A Blizzard window/chip at the top flashes on and off at once — find and fix.
4. A "complete" huddle card shows a "?" member, a contradiction; and the owner does not understand what a
   huddle is: the card must say what it is and what to do in plain words.

Note: a Studio QA agent was driving Play at the time (test suites change weather and grant pets), so the
flash and the card may be test-triggered; they are still defects if a player can see them.

## Follow-up (verbatim; screenshot: a zigzag seam drawn as separate rectangles that overlap at each bend)

> давай зробимо так, що якщо лінії тріщин повертають, то вони ніяк не пересікались чи наїзжали на інші

Reading: where a seam turns, its pieces join cleanly (one continuous outline, mitred or rounded joints, no
stacked rectangles), a seam never crosses or touches itself, and seams on the same face never cross or
overlap each other (the layout keeps a clear gap scaled with the drawn width).

## Follow-up 2 (verbatim, night)

> і не забув що я казав про ширину тріщин і те як вони йдуть?
>
> Перевагу ще надавай довжим тріщинам, ніж коротшим але з їх більшою кількістю

Reading: the seam layout prefers fewer, longer seams over many short ones (same face/layer budget spent on
longer continuous lines), still with thin proportional width, clean bends, no crossings or overlaps.

## Follow-up 3 (2026-12-06, verbatim)

> тріщини нормально не з'єднується

Screenshot `img/2026-12-06-seam-joints.png`: a seam with a sharp bend whose pieces do not join, and a tight
zigzag whose turns touch each other. Same rev 115 task (clean joints, a seam never touches itself).
