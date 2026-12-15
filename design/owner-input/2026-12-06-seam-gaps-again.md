# Owner input 2026-12-06: pre-melted segments at the start again; seams not smooth

## Verbatim

> інколи все ще при початку розморозки ще деякі тріщини мають розморожені сегменти, так було в одній з
> попередніх. І бач, лінії тріщин не гладкі, і видно стики

Screenshot `img/2026-12-06-seams-joints-gaps.png` (main 5f5b83f in Studio, rev 121 INSTANT_WARMUP present in
the running client): a zigzag seam drawn as segments with visible joints; one earlier thaw started with some
segments already melted.

## Coordinator notes

- Seam smoothness and joints: the rev 115 seams branch (not merged yet) rebuilds the drawing (one continuous
  outline, mitred/rounded joints). Verify with this screenshot's block shape after Integration 6.
- Pre-melted segments with rev 121 live: a remaining cause. Candidates to check in the thaw feel work
  (rev 125): a re-entry restoring the server's earlier melt of the same block (by design, but must read as
  the player's own progress, not as gaps); the entry click/drag melting through the new focus camera on
  non-instant layers once WARMUP is lowered (rev 125 must ignore the press that entered focus until it is
  released); Thermal Recovery keep after an overheat. Server log around it: a `CatchRefrozen far` event, no
  overheat.
