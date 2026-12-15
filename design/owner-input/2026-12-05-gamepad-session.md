# Owner gamepad session 2026-12-05 (late), physical controller, main 4dbf675

## Owner, verbatim

> чого курсор не по центрі, а девесь зверху екрана. Як переходити в меню?
> Готово, я розморозив

## Logged (client input logger + BeamQA state every 0.25 s)

- R2 near a Birch Common Small block enters Thaw focus and sets heating; B exits focus (controls back to
  the default path). Short R2 taps (0.2-0.5 s) gave no progress; the owner thawed the block with A held
  plus the left stick: progress 0 -> 0.96 in about 27 s, then the crack ended focus.
- Left stick moved the cursor (progress only while the stick tracked the line).
- The owner never pressed Y; tried D-pad, R1, L1 looking for the menu: the Menu action (Y moves selection
  onto the HUD rail) is not discoverable.
- The gamepad cursor is not at the screen centre on entering focus but "somewhere at the top of the screen"
  (code sets `cursor = ViewportSize / 2` on enter, `BeamController.luau:1808`; the drawn cursor sits at
  `cursor.Y - 36`).
- Two `ButtonR2` InputEnded events without a matching InputBegan (analog trigger).

## Follow-up

Gamepad fix agent after integration pass 2 merges (Overdrive also binds ButtonY): cursor start on the trace
face, gamepad glyph hints (Y on the rail, B on Exit, R2/A to thaw) only while the gamepad is the last input,
R2 hold heating continuously, the Y clash. Then a second short owner session for PAD-01-AC1 with R2.
