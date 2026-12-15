# FEEL notes (AUD-01 music and sound, PSND-01 pet sounds, action juice)

Spec rev 132 (2026-12-08): the pet voices are removed (owner: only the default Follow and Base sounds stay).
The voice files, steps and evidence lines below were taken out; "Studio results 2026-12-05" keeps them as
history. Pet sounds now: `docs/notes/PET-SOUNDS-132.md`.

Owner, 2026-12-04 (`design/owner-input/2026-12-04-build-all.md`): "Треба звуки майже до всіх дій добавити.
Також більше всяких спецефектів для різних дій, аби вони не відчувались пласко" (sounds for almost every
action, and more effects for actions so they do not feel flat). The thaw minigame's sounds and effects are
the P0 agent's (BeamController, IceBreak, `thaw_*`/`ice_*` roles); everything else is here. Built offline on
branch `worktree-agent-aedb02e1b961475b0`; no Studio run yet. Feature status unchanged (the coordinator runs
`done`).

## What exists

| File | What |
| --- | --- |
| `src/shared/Config/FeedbackBank.luau` | Data: 43 actions -> sound role, group (UI/SFX), cooldown, VFX list, escalation; reveal bands; music tracks per area; footstep roles |
| `src/shared/Logic/FeedbackLogic.luau` | Pure: cooldown gate, escalation, Low effects counts, reveal plan per tier, music choice, equal-power crossfade, surface/stride/step, ring ticks, coin merge, one follow cue per follower change (rev 132) |
| `src/shared/Config/SoundBank.luau` | Feel block (generated, 51 roles, between `BEGIN feel block` / `END feel block`); thaw entries untouched |
| `src/client/Effects/FeedbackAudio.luau` | Pooled Sounds (3 per role), 3D spots under Terrain, groups UI / SFX / Music; plays only `verified` entries |
| `src/client/Effects/FeedbackFx.luau` | Pooled, text-free effects: world rigs (sparkle, puff, shards), Neon rings and pillars; screen ring and flying dots to a HUD element |
| `src/client/Controllers/FeedbackController.luau` | Listens to Notify, BlockCracked, WorldFx, runner attributes, Weather, AwayAt, HUD open/close, PlayerGui buttons and toasts, profile diffs; `fire(name, opts)` and `log()` |
| `src/client/Controllers/FeedbackMusicController.luau` | Area music: track per hub/biome, settle 1.5 s, crossfade 2.5 s, `duck(seconds)`, pauses at Music 0 |
| `src/client/Controllers/FeedbackStepsController.luau` | Footsteps on snow/ice/wood/stone for self and the nearest 3 others within 30 studs |
| `art/audio/build_feel_candidates.py` | Toolbox search (throttled, cached, IP blocklist) -> `feel_sfx_candidates.json` (51 roles) |
| `art/audio/apply_feel_bank.py` | Writes the SoundBank feel block: `candidates` (unproven) or `manifest FEEL [--feel-loudness FILE]` (proven) |
| `art/audio/feel_probe/` | `probe.lua` + `report.lua` (roblox-sfx two-call probe) |
| `art/audio/feel_tour.lua` | Listening tour (every verified feel role) |
| `tests/Feedback.spec.luau`, `tests/PetSounds.spec.luau` | Pure specs (Lune) |

No other agent's file changed. Every sound entry is `verified = false` until the Studio probe, so the game is
exactly as silent as before this branch until the checklist below runs.

## Action inventory

Before this branch only the thaw had sound (`thaw_sizzle`, `ice_crackle`, `ice_shatter`). "Before" lists the
visual that already existed. Sound = SoundBank role; VFX = FeedbackFx kinds (screen = 2D UI ring/dots).

| Action | Signal | Sound | VFX | Before |
| --- | --- | --- | --- | --- |
| Button tap | any PlayerGui GuiButton `Activated` (not RevealCard) | ui_tap | none (Kit.press squash exists) | squash, no sound |
| Panel open / close | `HudController.onOpen` / `onClose` (+ any `Close` button) | ui_open / ui_close | none | panel slide |
| Rejected action | Notify `reject` | ui_reject | none | toast |
| Toast | frame added under Hud `Toasts` | ui_toast, only if nothing sounded in 0.35 s | none | toast slide |
| Coins rose (no other cue) | profile coins diff | coin_collect (quiet, high) | screen ring on Coins | none |
| Collector collect | Notify `collected` | coin_collect, escalates with amount | dots fly to Coins | toast |
| Purchase | Notify `purchase` | purchase_ok | sparkle + ring at feet + screen ring | toast |
| Upgrade | Notify `upgrade` | upgrade_buy, pitch and size grow with level | heat ring + sparkle | card update |
| Daily claim | Notify `daily` | daily_claim, grows with day | sparkle + ring + dots to Coins | card |
| Title unlock | Notify `title` | title_unlock | ring + sparkle + gold pillar (heavy) | toast |
| Title equip | profile `titles.equipped` diff | glint | sparkle | tag |
| Bestiary milestone | Notify `milestone` | milestone | sparkle + screen ring | toast |
| Field Note done | Notify `note` | milestone (own cooldown) | sparkle + screen ring | toast |
| VIP daily claim | Notify `vipDaily` | daily_claim (own cooldown) | sparkle + ring + dots to Coins | card |
| Trade invite received | TradeSync `invite` | glint | none | invite card |
| Trade completed | TradeSync `done` | reward_jingle | sparkle + ring at feet | trade card |
| Ember block | Notify `emberBlock` | glint (3D) | heat sparkle at the block | block |
| Zone unlock | Notify `zone` | zone_unlock | screen ring | barrier fade (ZonesController) |
| Barrier melts | 0.2 s after `zone`, FrostBarrier of that zone | barrier_melt (3D) | puff + shards + sparkle + frost pillar | fade |
| Bounced from a locked zone | Notify `zoneReturn` | zone_bounce | snow puff | toast |
| Follow | profile followers diff (new uid; one per change, `FeedbackLogic.followCue`) | pet_follow | puff + sparkle at the follower | model appears |
| Store (to Base) | profile followers diff (removed uid; one per change) | pet_store (muted if the change started a follow or a place sound just played) | puff at the follower's last spot | model gone |
| Show on pedestal | Notify `exhibit` place / auto / set (Put on base, rev 132) | pet_show | ring + sparkle at `ExhibitPet{slot}` (place) | model appears |
| Remove from pedestal | Notify `exhibit` remove | pet_store (soft) | none | model gone |
| Evolve | Notify `petEvolve` | pet_evolve, grows with stars | screen ring + dots | card |
| Release | Notify `petRelease` | pet_release, grows with count | frost dots | list update |
| Rename | Notify `petRename` | pet_rename | none | name |
| Lock / unlock | profile pets `lk` diff | pet_lock | none | icon |
| Net swing | no input exists (catch is proximity) | net_swing (ready) | none | n/a |
| Chase starts | Notify `catch` running | chase_start | none | runner |
| Runner bolts | runner part added (own, or within 90 studs) | runner_escape (3D) | snow puff | runner |
| In catch range | own runner `InRange` true | glint | none | ring |
| Ring quarter | own runner `Ring` passes 25/50/75 % | catch_pop, rising pitch | none | ring |
| Runner tired | `State` tired | soft puff sound (3D) | puff | anim |
| Runner escapes | `State` vanished | runner_vanish (3D) | frost puff + sparkle | fade |
| Re-freeze | `State` freezing | refreeze (3D) | shards + puff at FreezeCFrame | ice grows (CatchController) |
| Catch success | own runner removed + BlockCracked within 1 s | catch_pop | sparkle + green ring where caught | reveal card |
| Reveal build | card charge beat, Rare+ | reveal_build | (card's own) | card charge |
| Reveal burst | card burst beat | reveal_t1..t4 by tier band; music ducks from Legendary | (card's own) | flash, rays, stamp |
| NEW species | card show beat, `isNew` | reveal_new | (card's own) | NEW stamp |
| World reaction | catch success, Uncommon+ | none | rarity sparkle + ring; pillar Legendary+ (heavy) | none |
| Rare find / chase (others) | WorldFx `rareFind` / `rareChase` | rare_banner | (banner exists) | banner |
| Festival | WorldFx `festival` | festival, music ducks 2.5 s | sparkle + dots | toast |
| Weather turns | Workspace `Weather` change | weather_gust | (sky blend exists) | sky blend |
| Away earnings | `AwayAt` with AwayStored > 0 | reward_jingle | dots to Coins | Away card |
| Footsteps | own + nearest 3 others, FloorMaterial | step_snow / ice / wood / stone | none | default running sound |
| Music | `ZoneLookController.area()` | music_hub + 8 biomes | none | none |

Level-ups in this game are upgrade levels, evolve stars and bestiary research (all above); there is no player level.

## Fun cards (effects longer than a tick)

```
Effect / trigger : reveal_world / own catch success
Rewards          : luck (rarity)
Escalates by     : tier -> count and size x(1 + 0.18 (tier-1)), cap 2.4; ring from Uncommon, pillar from Legendary
Seen by          : self (local; others see the card owner's banner for Mythic+ via RareFind)
Payoff           : the pet, bestiary entry
Clip test        : y (pillar in rarity colour where the pet came out)
Cost             : 1 rig + 1 ring + 1 pillar, pooled; pillar off with Low effects
Fair             : free catch; no near-miss; card skip still plays the burst sound once
```
```
Effect / trigger : barrier_melt / zone unlocked at its barrier
Rewards          : progress (zone purchase)
Escalates by     : none (rare, one per zone)
Seen by          : self (the barrier melts only for its owner)
Payoff           : a new zone
Clip test        : y
Cost             : 1 rig (24 puff, 18 shards, 20 sparkle; halved Low) + pillar (off Low)
Fair             : n/a
```
```
Effect / trigger : title_unlock / Notify title
Rewards          : milestone
Escalates by     : none
Seen by          : self
Payoff           : the title tag
Clip test        : y
Cost             : 1 rig + ring + pillar (off Low)
Fair             : n/a
```
```
Effect / trigger : daily / Notify daily
Rewards          : streak
Escalates by     : day -> x(1 + 0.12 (day-1)), cap 1.75, pitch +1.5 % a day
Seen by          : self
Payoff           : coins (dots fly to the Coins pill)
Clip test        : n (small)
Cost             : 1 rig + ring + up to 10 dots
Fair             : n/a
```

## Budgets

- Sound: one cooldown per action (0.06 s tap .. 20 s weather, one key per weather), `FeedbackLogic.pass`;
  pools of 3 Sounds per role (oldest restarts; built silent, every play sets its level); 10 3D spots; roll-off
  60 studs. Toast sound only when nothing else sounded in 0.35 s. Coin ticks merge (0.25 s).
  Reveal: one band sound per card; a tap before the burst plays it at once, never twice. Pets (rev 132): one
  follow sound per follower change and one base sound per placement action.

## Loudness band (Fixes R4, 2026-12-05)

A role's level is its raw `PlaybackLoudness` peak (Studio probe; it ignores `Sound.Volume`) times its bank
volume: the Sound's level at action volume 1. The reference is the catch pop, 222.3 x 0.55 = 122.

| Class | Roles | Band (x the catch pop) |
| --- | --- | --- |
| UI | `ui_*` | 0.25-0.7 (a panel opening is not a catch) |
| One-shot SFX | every other non-music role | 0.25-1.0 (the catch pop is the loudest everyday cue) |
| Footsteps | `step_*` | 0.05-0.5 |
| Music | `music_*` | not banded (own group, crossfade, duck) |

The reveal bands are set by design so they rise with the tier: `reveal_t2` 0.75, `reveal_t3` 0.85,
`reveal_t4` 1.0 (with `FeedbackBank.reveal.volume` 0.8-1.0 per tier). Action volumes below 1 (merged coin
ticks, ring ticks, the tired puff) are deliberate accents under a role's level. Numbers: `FeedbackBank.loudness`
(specs) and `art/audio/apply_feel_bank.py` `BAND` / `SHARE` (bank volumes, from `feel_probe/loudness.txt`,
which the generator reads by default; each entry records its `peak`). A clip is lifted to Volume 1.5 at most.

Moved in Fixes R4 (level before -> after, x 122): loud `reveal_t4` 337 -> 122, `refreeze` 287 -> 122,
`reveal_t3` 226 -> 104, `barrier_melt` 191 -> 122, `runner_vanish` 188 -> 122, `rare_banner` 171 -> 122,
`title_unlock` 164 -> 122, `zone_unlock` 158 -> 122, `weather_gust` 137 -> 122, `reveal_build` 130 -> 122,
`reveal_new` 128 -> 122, `ui_open` 114 -> 85; quiet `pet_lock` 10 -> 31, `pet_release` 11 -> 31, `glint`
13 -> 31, `milestone` 18 -> 31, `ui_close` 19 -> 31, `festival` 26 -> 31, `reward_jingle` 29 -> 31,
`pet_show` 30 -> 31; `reveal_t2` 66 -> 92 (rise). Studio round 4 read `reveal_t3` at 328, which matches the
probe's `reveal_t4` (337), not `reveal_t3` (226); both are in the band now. The owner's listening tour
(step 9) still decides taste.
- VFX: 6 world rigs, 4 rings, 2 pillars, 32 screen dots, 4 screen rings, all made once and reused; counts
  halved and heavy effects (pillars) off with Low effects; screen dots off with reduced motion; counts capped
  at 60 per burst; effects 0.4-1.2 s. No text in any effect. No per-frame allocation (steps reuse their list;
  music steps only while fading or ducked).
- Others: runner effects only within 90 studs of the camera; footsteps of the nearest 3 within 30 studs at
  half volume; pets of others x0.6 and only the nearest 3 within 40 studs.

## Music

Calm, cold ambient loops from the licensed DistrokidOfficial library (usable in any experience): `music_hub`
and one per biome (`music_birch` .. `music_sanctum`). The area comes from `ZoneLookController.area()`; a new
area must hold 1.5 s before the switch; equal-power crossfade over 2.5 s; each area's Sound keeps its place
when paused. Settings Music scales the Music SoundGroup; at 0 the track pauses within 2 s. A biome track not
proven falls back to the hub's. Ducked to 35 % for Legendary+ reveals (card length) and festivals (2.5 s).

## Pet sounds (rev 132)

Rules in GAME_SPEC §4 Pet sounds. The pets have no voices: Follow plays `pet_follow` and Base `pet_show` (both
2D, SFX), the same for every pet, once per action (Follow them, a quick-follow swap, Show best and Put on base
included). The rev 61 voice layer (families, unique clips, limits, `PetVoices` SoundGroup) is gone.

## Candidates (offline, unproven)

Search 2026-12-04 through the unauthenticated toolbox endpoint with `audioTypes`, relevance on names, an
IP/meme/game-name blocklist, licensed libraries (Roblox, ProSoundEffects, APMOfficial, DistrokidOfficial)
scored up, sets disjoint across roles.

- Feel: 51 roles, 289 candidates (`art/audio/feel_sfx_candidates.json`); top pick from a licensed library in 24.
  Thin: `zone_unlock` 2 candidates. Names that look off and need an ear: `milestone` (page turn), `pet_rename`
  (writing), `pet_show` (drip plop), `reveal_t3` (whistle), `runner_tired` reuses `pet_store` at 0.85 pitch.
- Music: 9 roles, 4-5 candidates each, all DistrokidOfficial ambient (listed 117-383 s).
- Voices (removed in rev 132): 62 roles, 283 candidates; the candidate file is deleted (git history).
- Listed lengths are claims; nothing is chosen until the probe measures it.

## Studio checklist (coordinator; in order)

Prereq: this branch merged; `rojo serve` connected to the thaw-a-pet test place; `docs/ASSET_LOG.md` open.

1. Edit mode. `execute_luau` `art/audio/feel_probe/probe.lua` -> "created 289 sounds across 51 roles".
2. Wait about 10 s. `execute_luau` `art/audio/feel_probe/report.lua`; if any `loaded=false`, run it once more.
   Save the return value verbatim to `art/audio/feel_probe/report.txt`.
3. (Removed in rev 132: the voice probe.)
4. `python ~/.claude/skills/roblox-sfx/scripts/pick.py art/audio/feel_sfx_candidates.json art/audio/feel_probe/report.txt --out art/audio/feel_manifest.json`.
   Unfilled roles: re-query in `build_feel_candidates.py` (ACTIONS), rerun from step 1 for those roles, or
   leave the role silent and log it.
5. `python art/audio/apply_feel_bank.py manifest art/audio/feel_manifest.json` (the feel loudness file
   `art/audio/feel_probe/loudness.txt` sets the band volumes); `node tools/rbx-check.mjs`;
   `lune run tools/sim/run_specs.luau Feedback.spec PetSounds.spec`; Rojo syncs.
6. (Removed in rev 132: the voice loudness probe.)
7. (Removed in rev 132.)
8. Fill `docs/ASSET_LOG.md` "Feel sounds and pet voices": role, id, name, creator, listed, measured.
9. Owner listening: `feel_tour.lua` (every verified feel role). Replace what is harsh, loud or not cute; log
   replacements with the reason.
10. Play tour (desktop and a phone profile, Low effects on and off): tap buttons, open/close panels, buy, upgrade,
    claim daily, unlock a zone at its barrier, walk on snow/ice/wood, follow/store/show/evolve/release/rename/
    lock, catch Common and a forced Legendary+, let a runner escape and re-freeze, change weather. Check:
    no doubled sounds (thaw untouched), music crossfades between hub and biomes, Music 0 pauses, SFX 0 mutes
    the pet sounds, FPS stable, no effect stuck on screen, nothing overlaps HUD reserved zones.
    `require(game.Players.LocalPlayer.PlayerScripts.Client.Controllers.FeedbackController).log()` lists cues.
11. PSND-01-AC3 (rev 132): `docs/notes/PET-SOUNDS-132.md`.

## Studio results 2026-12-05 (steps 1-8 and 10; branch worktree-agent-a12a9600bde627045)

- Probes: feel 289/289 and voices 283/283 loaded; one re-query round (32 more, all loaded). `pick.py`: feel 51/51,
  voices 57/62. Silent: `voice_yip_1` (family falls through), unique `obsidian_drake`, `beluga`, `ice_wyvern`,
  `lanternwhale` (every candidate 2.0-8.8 s). ASSET_LOG "Feel sounds and pet voices" has every pick.
- Loudness: `PlaybackLoudness` ignores `Sound.Volume`; gains now keep a voice at <= 0.8 x the pop's raw peak x 0.55.
  Very quiet raw clips even at gain 1: `voice_trill_2` (5.5), `voice_u_spore_dragon` (9) against a cap of 98.
- Feel levels (raw peak x bank volume; catch pop 122). Loud for their role: `reveal_t4` 337, `refreeze` 287,
  `reveal_t3` 226, `barrier_melt` 191, `runner_vanish` 188, `rare_banner` 171, `title_unlock` 164, `zone_unlock`
  158, `weather_gust` 137, `ui_open` 114 (a panel opening as loud as the catch pop). Near silent: `pet_lock` 10,
  `step_snow` 10, `pet_release` 11, `glint` 13, `milestone` 18, `ui_close` 19. The owner's ear decides (step 9).
- Step 10 tour (Play; the proven bank written into the live client tables, because Studio runs main): desktop
  and iPhone 7 667x375 touch. Heard (IsPlaying edge): ui_open/close/toast/tap, upgrade_buy, pet_follow/store/
  lock/evolve/release, title_unlock, milestone, weather_gust, step_snow/stone/wood, chase_start, runner_escape,
  glint, catch_pop, reveal_build/new/t1/t2/t3, refreeze, voices (place, idle, bolt, reveal, unique elderbark_bear).
  Music hub <-> birch crossfade; Music 0 pauses both tracks; SFX 0 sets SFX to 0 with PetVoices under it. No
  doubled start within 0.05 s in 691 plays; no screen effect left visible. Not fired: `net_swing` (no caller),
  `runner_vanish`, `rare_banner`, `festival`, `daily_claim`, `purchase_ok`, `coin_collect`, `zone_unlock`,
  `barrier_melt`, `zone_bounce`, `pet_rename`, `pet_show`, `reveal_t4`, `step_ice` (not reached by this tour).
  `chase_start`/`runner_bolt` did not fire on the fled birch_fawn and the elderbark_bear releases. FPS: Studio
  unfocused (15 FPS idle), not a device figure.
- Step 11 AC4 (10 clients) not run: the tools here drive one client.

## Evidence lines (ready to paste after the Studio steps; fill the bracketed values)

```
--evidence "AUD-01-AC1=feel_probe report saved (art/audio/feel_probe/report.txt); pick.py: [n]/51 feel roles loaded with TimeLength in band; ids, measured lengths and sources in docs/ASSET_LOG.md (the AC's docs/assets.md is this file)"
--evidence "AUD-01-AC2=[P0 BeamController: own beam loop + 3 others at 25 %, Studio date]"
(PSND-01 evidence lines, rev 132: `docs/notes/PET-SOUNDS-132.md`.)
```

## Hooks into other agents' files

None needed: everything listens. Optional, one line each:

- `src/client/Effects/Sfx.luau` (P0): `Sfx.template` plays entries without checking `verified`; adding
  `if not entry or not entry.verified then return nil end` keeps unproven thaw ids silent too.
- A future net or catch input: `FeedbackController.fire("net_swing", { at = point })`.
- Runners agent (rev 73): if escape styles (vault, zigzag, teleport) get attributes, name them and
  `watchRunner` gains one branch each; today only `State` running/tired/vanished/freezing, `InRange`, `Ring`.
