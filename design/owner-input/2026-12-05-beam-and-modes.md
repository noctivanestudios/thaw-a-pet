# Owner input 2026-12-05 (night): playing in Studio (main f654756 era build; overheat meter rev 114 not synced yet)

## Verbatim

> ще деякі тріщини появляються з пропусками(ніби лазер вже про ним пройшовся), і у мене лазер мигає при коли
> затискаю мишку.
>
> я не зовсім розумію чому коли лазер не на тріщині, то такий малий промінь? Він завжди має бути однаковий
> крім випадків коли я міняю режим лазера
>
> вибір сили має бути по центру екрана знизу. Іконки більші. без цих 1 та 2, виглядає дивно.
>
> І чому у мене не працює overheat? вже мав би, я пройшов 1 зону

Screenshots: `img/2026-12-05-seam-gaps-close.png`, `img/2026-12-05-seam-gaps-beam.png` (a Medium block:
seams drawn with gaps in the middle of a line before the beam touched them), `img/2026-12-05-mode-buttons.png`
(power-mode buttons bottom-right, small, with "1" and "2" number tags).

## Reading

1. Some seams spawn with gaps, as if already thawed in places. Defect: a fresh seam is drawn whole; only
   real thaw progress removes/marks parts.
2. The beam flickers while the mouse button is held. Defect.
3. The beam is thinner when it is off a seam. Rule: beam width/look is constant while thawing; only the power
   mode changes it.
4. Power-mode selector: bottom centre of the screen, bigger icons, no "1"/"2" number tags.
5. Overheat: not in the Studio build yet (rev 114 is in Integration 4, not on main). Owner rule stays:
   overheat from zone 2.
