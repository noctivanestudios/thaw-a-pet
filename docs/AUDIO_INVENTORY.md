# Audio inventory (2026-12-06, main ca93ef3; spec rev 132 2026-12-08: pet voices removed)

Every sound the game plays today. All are Roblox Creator Store assets used by id (no files in the repo). Source: `src/shared/Config/SoundBank.luau` (SFX, music). Verified = proven in Studio; unverified entries are silent.

**Spec rev 132 (owner 2026-12-08): pets have no voices any more.** The 62 pet voice clips (21 family clips for Common-Epic, 41 unique Legendary+ clips; `Config/PetVoices`) and every per-pet voice (reveal card, tap on the Pets detail or Bestiary preview, idle chirps, runner bolt squeak) are deleted. The only pet sounds left are the two defaults in "Pet actions" below, the same for every pet, 2D in the SFX group: **`pet_follow`** when a pet is set to Follow and **`pet_show`** when it is put on Base (once per action, also for Follow them, a quick-follow swap, Show best and Put on base). The other pet action sounds (unfollow, take off, evolve, release, rename, lock) are unchanged. The voice rows stay in `docs/ASSET_LOG.md` as history.

## Thaw and overheat (8)

| Role | Clip | Creator | Length s | Verified | Asset id |
|---|---|---|---|---|---|
| thaw_sizzle | sizzle sfx | darkenweb | 6.072 | yes | 9065756741 |
| ice_crackle | ice crystals cracking into a heavy frozen shockwav | SuperUtochka | 1.022 | yes | 76785701534748 |
| ice_shatter | Ice Break Sound Effect | jacquenzotonin | 1.045 | yes | 122218831341898 |
| seam_tick | Tick (SFX) | hhypeblox | 0 | **no (silent)** | 118800406096048 |
| seam_click | Glass Tinks 5 (SFX) | ProSoundEffects | 3 | **no (silent)** | 9114619224 |
| beam_strain | Electric Hum 15 (SFX) | ProSoundEffects | 3 | **no (silent)** | 9114246115 |
| overheat_warn | warning beep | DjDan_123 | 1 | **no (silent)** | 16903690359 |
| overheat_burst | steam vent release | silk2n_000 | 2 | **no (silent)** | 108173766941619 |

## UI and economy (11)

| Role | Clip | Creator | Length s | Verified | Asset id |
|---|---|---|---|---|---|
| ui_tap | Roblox_UI_Bright_Click | Roblox | 0.371 | yes | 15675059323 |
| ui_open | sfx_ui_pop_open | 18520214141 | 0.22 | yes | 86461552679031 |
| ui_close | Ui close sfx | Ayanami_Aik0 | 0.235 | yes | 131923350029101 |
| ui_reject | UI error | WillShockwave | 0.57 | yes | 133524165818565 |
| ui_toast | UI Notification | CoreCraft Studio | 0.97 | yes | 106553517979212 |
| coin_collect | Coin Collect | G00byBBQSauce | 0.874 | yes | 135483737426662 |
| purchase_ok | Cash Register 2 (SFX) | ProSoundEffects | 1.717 | yes | 9113728049 |
| upgrade_buy | upgrade | mincarf1412 | 1.067 | yes | 130205410039745 |
| daily_claim | Treasure chest opening 2 | EpixTrollofEpicness | 1.2 | yes | 85293451280295 |
| title_unlock | achievement-unlocked | DevMakerN30 | 2.938 | yes | 113307491257691 |
| milestone | Book Page Turn 12 | baba_kakat | 0.679 | yes | 95995953662374 |

## World, weather, comets (6)

| Role | Clip | Creator | Length s | Verified | Asset id |
|---|---|---|---|---|---|
| zone_unlock | gold magic | Duckzrulz55 | 2.136 | yes | 138190748214493 |
| barrier_melt | cinematic-whoosh-wind-sound-effects_8N4S9ADA | WatameEnjoyer | 2.3 | yes | 122276495774142 |
| zone_bounce | Boing | PS_11122 | 0.533 | yes | 131916027000817 |
| weather_gust | Woosh - Fast - Gust - Wind - Swing - Dash | lorenzosaudiostash | 1.159 | yes | 74818885604525 |
| comet_impact | Boom Thump Rumble Deep Resonant Impact 1 (SFX) | ProSoundEffects | 5 | **no (silent)** | 9113551995 |
| comet_whoosh | Fireball Burning Whoosh By 2 (SFX) | ProSoundEffects | 5 | **no (silent)** | 9114428748 |

## Pet actions (7)

`pet_follow` is the Follow sound and `pet_show` the Base sound (spec rev 132); the other five are action cues, the same for every pet.

| Role | Clip | Creator | Length s | Verified | Asset id |
|---|---|---|---|---|---|
| pet_follow | cute-pop-jue-ding-botanwoya-su-45 (1) | zwezyx | 1.008 | yes | 127044427614984 |
| pet_store | Mouth Poof Blowing A Burst Of Air 7 (SFX) | ProSoundEffects | 0.707 | yes | 9117019114 |
| pet_show | Drip Plop Series Of Dribbles 5 (SFX) | ProSoundEffects | 0.536 | yes | 9114175929 |
| pet_evolve | Simple Magic Transform Crystal Appear (SFX) | GleonoffG | 3.065 | yes | 114909571211051 |
| pet_release | Interloper Wind Chime 2 | okhandokhand | 1.045 | yes | 136068369137558 |
| pet_rename | writing sound | MlgArcOfOz | 0.655 | yes | 5349268369 |
| pet_lock | Keys In Padlock 1 (SFX) | ProSoundEffects | 0.679 | yes | 9116175991 |

## Catch and chase (7)

| Role | Clip | Creator | Length s | Verified | Asset id |
|---|---|---|---|---|---|
| net_swing | swoosh.wav | Roblox | 0.202 | yes | 12222200 |
| catch_pop | bubble-pop-100784 | ConfigService | 0.672 | yes | 137273815815490 |
| reward_jingle | Part Answer Correct | Gavboy1411 | 0.633 | yes | 85785590079852 |
| runner_escape | Wood Whoosh Slicing Air Quick Swings 4 (SFX) | ProSoundEffects | 0.561 | yes | 9120972321 |
| runner_vanish | teleport | SLASH43415 | 0.901 | yes | 130845581077634 |
| refreeze | Ice Freeze Large Piece Crackles Liquid Nitro (SF | ProSoundEffects | 2.474 | yes | 9125611419 |
| chase_start | Stepping Into Action - Sting 1 | APMOfficial | 2.586 | yes | 9043714277 |

## Reveal and celebration (9)

| Role | Clip | Creator | Length s | Verified | Asset id |
|---|---|---|---|---|---|
| reveal_build | Audio/Roblox_Pinball_8Bit_Riser_04 | Roblox | 2.924 | yes | 16480577565 |
| reveal_t1 | Synth Sparkle Tone High Pitch Bell Tone Ding (SF | ProSoundEffects | 1.163 | yes | 9126073001 |
| reveal_t2 | Synth Sparkle Tone High Pitch Tone Burst Pin (SF | ProSoundEffects | 0.878 | yes | 9126076030 |
| reveal_t3 | Monty-2026-10-24-22-16-[aggressive-triumph]-HAH! | Hyperl10 | 3.918 | yes | 119016565572502 |
| reveal_t4 | heavenly choir lomando | docBeaks | 5.95 | yes | 124680240893725 |
| reveal_new | ITEM_discover | AL_phaOmega | 1.714 | yes | 135582904594829 |
| rare_banner | Announcement Chime | Flare Studio (Flare Works) | 2.206 | yes | 138718776377217 |
| festival | Party Horn 6 (SFX) | ProSoundEffects | 1.341 | yes | 9117240797 |
| glint | Twinkle | Asterty2 | 0.816 | yes | 89158847916952 |

## Footsteps (4)

| Role | Clip | Creator | Length s | Verified | Asset id |
|---|---|---|---|---|---|
| step_snow | Snow footstep sound | Jpkard | 0.47 | yes | 108480745011651 |
| step_ice | Ice Footstep | Alexander366352wewq | 0.496 | yes | 107494638156040 |
| step_wood | footstep wood 3 | Robloxmastermanyay | 0.394 | yes | 92705710431057 |
| step_stone | Stone Footstep 5 (SFX) | YuvoNet | 0.495 | yes | 140594308250996 |

## Music (area / event) (10)

| Role | Clip | Creator | Length s | Verified | Asset id |
|---|---|---|---|---|---|
| music_hub | Quiet Winter Hours | DistrokidOfficial | 139.16 | yes | 110213752893002 |
| music_birch | Forest Calm | DistrokidOfficial | 204.64 | yes | 132498302943240 |
| music_amber | Zero Gravity Warm Synth Ambient Music | DistrokidOfficial | 163.086 | yes | 130407695803040 |
| music_coral | Dreamy Underwater Reading Ambient Texture | DistrokidOfficial | 153.966 | yes | 129764398369997 |
| music_pine | Snowy Pine Forest | DistrokidOfficial | 383.418 | yes | 103489076857340 |
| music_forge | Ambient Pads & Deep Sub Bass Calm | DistrokidOfficial | 116.574 | yes | 122506201887255 |
| music_grotto | Cave Resonance (Ambient Sleep) | DistrokidOfficial | 204.8 | yes | 100204426017026 |
| music_polar | The Road Narrows (Arctic Ambient) | DistrokidOfficial | 274.84 | yes | 89189476598875 |
| music_sanctum | Ethereal Ambient Arpeggios & Soft Piano | DistrokidOfficial | 118.815 | yes | 120171168442323 |
| music_event | starry night | DistrokidOfficial | 124 | **no (silent)** | 139594764904423 |
