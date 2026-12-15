# Owner input 2026-12-08: Forge "Behind the Lava Fall" secret

> [img/2026-12-08-forge-lava-nook.png] а це що

Identified: the Forge secret `sec.lavaFall` (world/Secrets.luau `Secrets.lavaNook`): a basalt box (back, sides,
ledge) with a "frozen lava fall" of three Glacier-material strips, an anvil and a tin kettle inside.

Problems: the Glacier texture on orange reads as a green-brown striped panel; the whole reads as a dark
box (a lone block of unclear identity); since the rev 134/140 Forge moves it stands in the open next to the
rails/yard, so it is neither hidden nor readable.

Fix (queued after SCAR-02, which owns world/Secrets.luau right now): a niche cut into a rock outcrop or the
cliff behind a ledge, a readable frozen lava fall (orange translucent ice with a glowing core and a dark
crust, no Glacier stripes), the anvil and kettle as readable small props (texture shading allowed: small
decor), placement re-checked so it is hidden from the path but findable.
