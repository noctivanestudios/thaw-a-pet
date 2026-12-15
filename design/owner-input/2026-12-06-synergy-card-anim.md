# Owner input 2026-12-06: synergy card appear animation, no white tiles

## Verbatim

> Треба анімацію появи цього вікна якусь зробити. І чому позначати петів білим - не треба

Screenshot `img/2026-12-06-synergy-card-white-tile.png` (main 5f5b83f, before the rev 115 Synergy naming):
"Huddle complete!" card for Armour Club, one member tile dark, the other white.

## Reading

1. The card appears with an animation (a short pop/scale-in with a slight overshoot and fade, as the reveal
   card; Reduced Motion: fade only), and leaves with a short fade/scale-out.
2. Member tiles are never white: `HuddlesLayout.tileColor` picks the snow tile for dark-bodied pets for
   contrast; use one dark tile for every member (keep the model readable with its own lighting/rim).
Done by the coordinator after Integration 6 (rev 115 rewrote this card).
