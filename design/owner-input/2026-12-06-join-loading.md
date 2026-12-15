# Owner input 2026-12-06: the HUD shows over an empty world while joining

## Verbatim

> при заході в гру таке. Виглядає некрасиво і треба поправиити. Це буквально пару секунд, коли нічого ще
> не прогрузилось

Screenshot `img/2026-12-06-join-hud-before-load.png`: blank sky, Coins "0", the rail buttons with the
Home / Settings / Gift buttons overlapping the rail (layout before the real frame size is known), a dark
badge square on Pets, Bestiary label cut.

## Decision (coordinator default)

A loading cover from ReplicatedFirst (game's frost palette, title, a small animated snowflake/ice spinner, no
tips text) stays until the profile snapshot has arrived, the character has spawned and the area around the
spawn has streamed in (or a timeout), then fades out over ~0.4 s; the HUD builds/lays out under the cover,
so the first visible frame is the finished HUD over the world. Never a Coins "0" before the real number.

## Follow-up (verbatim)

Coordinator asked whether the cover should stay at least 1 s (it has no minimum, so a fast join may flash
it). Owner:

> та

Decision: the cover stays at least 1 s from its first frame before it may fade (coordinator applies it
after Integration 8 merges rev 131).
