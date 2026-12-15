# Studio checklist: catch and chase fixes (Codex audit 2026-12-04)

Branch `worktree-agent-ada6c8e8c5b1f758d`. Offline gates passed; nothing below has run in Studio yet. Run each check at player pace (walk and jump with the keyboard or the touch stick, never teleport mid-chase), once on desktop and once in the Device Simulator at 667 x 375 landscape. Start chases with the QA command `catchNear(userId, speciesId)` (a block of that species cracked 8 studs ahead); Vaulters: `cinder_chick` (or any rabbit/frog plan); Blinkers: `nightveil_kitsune`, `starlight_moth`.

Network throttle for items 1 and 4: Studio Settings > Network > Incoming Replication Lag 0.25 s, or the Network Simulator (skill `rbx-network-simulator`, or robloxstudio-qa `set_network_profile`) at about 250 ms latency with 5 % loss. Run each of those checks once without and once with the throttle.

| # | Item | How to reproduce | Pass |
|---|---|---|---|
| 1 | Vault overshoot ("it flew into the sky") | Chase a Vaulter towards a fence, a low wall or another block until it vaults; repeat 5 vaults with the throttle on. Watch the arc from the side. Console: `print(workspace.World.Runners:GetChildren()[1]:GetAttribute("Pose"))` shows one string `t;x;y;z;yaw;cuts`. | The pet never goes higher than the arc (about 9 studs at most) and never snaps up and back down; no `T` attribute on the runner. |
| 4 | Short blink | Chase a Blinker in a cramped spot (between blocks) so its jump is short (3-6 studs). | It vanishes and reappears on the glowing mark; no slide between the two spots, with and without the throttle. |
| 2 | Missing floor | Chase any runner to the edge of a zone ground or a raised walk with a drop beside it. | It turns along the edge; it never walks out over empty space or hangs in the air. |
| 3 | Refreeze in scenery | Thaw a large pet (Titan or Core class, e.g. `thawBlock(userId, "titan")`), let it run beside a fence, a wall or another block, then walk 60+ studs away for 3 s. | The new block stands clear of scenery and other blocks, faces you, and you can trace at least one face. If no spot fits, the pet keeps running (console `[catch] no free spot to re-freeze`) and freezes a moment later. |
| 7 | Tick error | Not reproducible by play; read the console during all chases. | No `[catch] tick failed`. If one appears, the pet re-freezes on its last floor and the owner keeps the prize. |
| 5 | Follower jump | After the first catch (follower out), jump on flat ground, then jump off a ledge or the pen wall, then stand on a raised walk. | Followers stay on their ground through the jump; after landing on a lower level they appear there at once, not drifting through the air. |
| 6 | Net disc | During a chase, jump in place and walk over steps and a slope. | The disc stays flat on the ground under you; it neither rises with the jump nor floats or sinks on steps. |
| 8 | Chase text | Fresh profile (`freshJoin`): first chase, then a second chase. | First chase: "Catch it!" over the pet until you first get in range, then only the bar's fill and colour. No "It ran off!" toast. Later chases: bar only. On a 667 x 375 phone nothing overlaps the pet or the HUD. |
| 9 | Crowded chases | Multiplayer test (robloxstudio-qa `multiplayer_playtest`, 3 clients), all start chases near each other, then walk one client 120+ studs away. | Own runner smooth at full rate; others smooth up close and slightly steppier far away; MicroProfiler shows no per-frame spike from `CatchController` with 3+ runners. |
| 10 | Arrow | Any chase; turn the camera so the runner is off screen (also behind a vault or a blink). | No arrow on the screen edge. |

Report per item: pass or fail, device, throttle on or off, and a screenshot or a short capture for 1, 4, 5 and 6 (motion: use video capture).
