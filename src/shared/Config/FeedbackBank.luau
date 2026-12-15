--!strict
-- FeedbackBank (AUD-01 + owner 2026-12-04 "sounds for almost every action, more effects so they do not
-- feel flat"): what every player action and game event sounds and looks like outside the thaw
-- minigame (the thaw's own feel is Config/SoundBank's thaw block, BeamController and Effects/IceBreak).
-- Data only: Controllers/FeedbackController plays it, Logic/FeedbackLogic holds the pure rules
-- (cooldowns, escalation, Low effects), docs/notes/FEEL.md is the action inventory and fun cards.
--
-- Sounds are Config/SoundBank roles. A role whose bank entry is not `verified` (proven in Studio:
-- IsLoaded, measured TimeLength in its band) plays nothing, so an unproven id is always silent.
-- Effects are text-free and pooled (Effects/FeedbackFx); Low effects halves their counts and drops the
-- heavy ones. Every number is judgment until the Studio listening and phone pass (FEEL.md checklist).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Theme"))

local FeedbackBank = {}

-- World effects: sparkle (star burst), puff (soft frost smoke), ring (ground ring), pillar (light
-- column, heavy), shards (frost chips). Screen effects: uiRing (ring pulse on a GUI object or the
-- screen centre), uiDots (round dots bursting out, or flying to a GUI target such as the Coins chip).
export type VfxKind = "sparkle" | "puff" | "ring" | "pillar" | "shards" | "uiRing" | "uiDots"

export type Vfx = {
	kind: VfxKind,
	color: Color3?, -- nil: the caller's colour (the rarity colour for reveal_world)
	count: number?, -- particles or dots before escalation (halved with Low effects)
	size: number?, -- studs (world) or px (screen) before escalation
	heavy: boolean?, -- off with Low effects
	to: string?, -- uiDots: fly to this HUD element (Hud ScreenGui descendant name), else burst out
}

-- Escalation (roblox-fun-effects §2: bigger for rarer or more effort, about 1.5x per big step and
-- never 10x): mult = min(1 + step * (n - 1), max) on counts, sqrt(mult) on sizes, pitch + pitchStep.
export type Escalate = {
	by: "level" | "day" | "stars" | "tier" | "amount" | "count",
	step: number,
	max: number,
	pitchStep: number?,
}

export type Action = {
	sound: string?, -- Config/SoundBank role
	group: "UI" | "SFX", -- SoundService group (the player's UI or Sound effects volume)
	volume: number?, -- scale on the bank volume (default 1)
	pitch: number?, -- base PlaybackSpeed (default 1)
	pitchVary: number?, -- +- half range per play
	cooldown: number, -- seconds between two plays of this action (sound and effect)
	at: "self" | "target" | "screen", -- where the effect draws: the local character, a world target, the HUD
	spatial: boolean?, -- the sound plays 3D at the target (else 2D)
	vfx: { Vfx }?,
	escalate: Escalate?,
}

local GOLD = Theme.palette.coins
local GOLD_GLOW = Theme.GLOW.coinsGlow
local FROST = Theme.palette.frost
local SNOW = Theme.world.frost
local GOOD = Theme.palette.good
local HEAT = Theme.palette.heat

-- One effect: kind, colour, count (particles or dots), size; `heavy` drops it with Low effects; `to`
-- names the HUD element uiDots fly to.
local function fx(kind: VfxKind, color: Color3?, count: number?, size: number?, heavy: boolean?, to: string?): Vfx
	return { kind = kind, color = color, count = count, size = size, heavy = heavy, to = to }
end

local function esc(by: any, step: number, max: number, pitchStep: number?): Escalate
	return { by = by, step = step, max = max, pitchStep = pitchStep }
end

local function a(t: Action): Action
	return t
end

FeedbackBank.actions = {
	-- UI ------------------------------------------------------------------------------------------
	ui_tap = a({ sound = "ui_tap", group = "UI", cooldown = 0.06, pitchVary = 0.04, at = "screen" }),
	ui_open = a({ sound = "ui_open", group = "UI", cooldown = 0.15, at = "screen" }),
	ui_close = a({ sound = "ui_close", group = "UI", cooldown = 0.15, at = "screen" }),
	ui_reject = a({ sound = "ui_reject", group = "UI", cooldown = 0.4, at = "screen" }),
	ui_toast = a({ sound = "ui_toast", group = "UI", cooldown = 0.5, volume = 0.8, at = "screen" }),

	-- economy and progress ---------------------------------------------------------------------------
	-- coins that rose without another cue (merged: one tick per 0.25 s at most)
	coins_gain = a({
		sound = "coin_collect",
		group = "SFX",
		volume = 0.45,
		pitch = 1.1,
		pitchVary = 0.05,
		cooldown = 0.25,
		at = "screen",
		vfx = { fx("uiRing", GOLD, nil, 56, nil, "Coins") },
	}),
	-- the exhibit collector
	coin_collect = a({
		sound = "coin_collect",
		group = "SFX",
		cooldown = 0.3,
		pitchVary = 0.04,
		at = "screen",
		vfx = { fx("uiDots", GOLD, 8, 14, nil, "Coins") },
		escalate = esc("amount", 0.25, 2),
	}),
	purchase = a({
		sound = "purchase_ok",
		group = "SFX",
		cooldown = 0.5,
		at = "self",
		vfx = { fx("sparkle", GOLD_GLOW, 18, 0.7), fx("ring", GOLD, nil, 7), fx("uiRing", GOLD, nil, 120) },
	}),
	upgrade = a({
		sound = "upgrade_buy",
		group = "SFX",
		cooldown = 0.3,
		at = "self",
		vfx = { fx("ring", HEAT, nil, 6), fx("sparkle", GOLD_GLOW, 12, 0.6) },
		escalate = esc("level", 0.06, 1.8, 0.01),
	}),
	daily = a({
		sound = "daily_claim",
		group = "SFX",
		cooldown = 1,
		at = "self",
		vfx = { fx("sparkle", GOLD_GLOW, 16, 0.7), fx("ring", GOLD, nil, 7), fx("uiDots", GOLD, 10, 14, nil, "Coins") },
		escalate = esc("day", 0.12, 1.75, 0.015),
	}),
	title_unlock = a({
		sound = "title_unlock",
		group = "SFX",
		cooldown = 1,
		at = "self",
		vfx = { fx("ring", GOLD, nil, 8), fx("sparkle", GOLD_GLOW, 20, 0.8), fx("pillar", GOLD_GLOW, nil, 10, true) },
	}),
	title_equip = a({
		sound = "glint",
		group = "SFX",
		cooldown = 0.5,
		at = "self",
		vfx = { fx("sparkle", GOLD_GLOW, 8, 0.5) },
	}),
	milestone = a({
		sound = "milestone",
		group = "SFX",
		cooldown = 1,
		at = "self",
		vfx = { fx("sparkle", SNOW, 14, 0.6), fx("uiRing", FROST, nil, 110) },
		escalate = esc("count", 0.3, 2),
	}),
	zone_unlock = a({
		sound = "zone_unlock",
		group = "SFX",
		cooldown = 2,
		at = "screen",
		vfx = { fx("uiRing", FROST, nil, 160) },
	}),
	-- the barrier of a zone just unlocked (3D at the barrier while its ice melts, ZonesController)
	barrier_melt = a({
		sound = "barrier_melt",
		group = "SFX",
		cooldown = 2,
		at = "target",
		spatial = true,
		vfx = {
			fx("puff", SNOW, 24, 4),
			fx("shards", FROST, 18, 0.8),
			fx("sparkle", SNOW, 20, 1),
			fx("pillar", FROST, nil, 18, true),
		},
	}),
	zone_return = a({
		sound = "zone_bounce",
		group = "SFX",
		cooldown = 1,
		at = "self",
		vfx = { fx("puff", SNOW, 10, 2) },
	}),

	-- pets ------------------------------------------------------------------------------------------
	pet_follow = a({
		sound = "pet_follow",
		group = "SFX",
		cooldown = 0.2,
		pitchVary = 0.05,
		at = "target",
		vfx = { fx("puff", SNOW, 8, 1.5), fx("sparkle", GOLD_GLOW, 8, 0.5) },
	}),
	pet_store = a({
		sound = "pet_store",
		group = "SFX",
		cooldown = 0.2,
		pitchVary = 0.05,
		at = "target",
		vfx = { fx("puff", SNOW, 10, 1.6) },
	}),
	pet_show = a({
		sound = "pet_show",
		group = "SFX",
		cooldown = 0.2,
		at = "target",
		vfx = { fx("ring", GOLD, nil, 4), fx("sparkle", GOLD_GLOW, 10, 0.5) },
	}),
	pet_unshow = a({ sound = "pet_store", group = "SFX", cooldown = 0.2, volume = 0.8, at = "screen" }),
	pet_evolve = a({
		sound = "pet_evolve",
		group = "SFX",
		cooldown = 1,
		at = "screen",
		vfx = { fx("uiRing", GOLD, nil, 180), fx("uiDots", GOLD_GLOW, 14, 12) },
		escalate = esc("stars", 0.25, 2, 0.03),
	}),
	pet_release = a({
		sound = "pet_release",
		group = "SFX",
		cooldown = 0.6,
		at = "screen",
		vfx = { fx("uiDots", FROST, 10, 12) },
		escalate = esc("count", 0.05, 2),
	}),
	pet_rename = a({ sound = "pet_rename", group = "SFX", cooldown = 0.6, at = "screen" }),
	pet_lock = a({ sound = "pet_lock", group = "UI", cooldown = 0.2, volume = 0.8, at = "screen" }),
	-- trading (TradeSync, TRD-01): an invite arrives; a trade completes
	trade_invite = a({ sound = "glint", group = "UI", cooldown = 1, volume = 0.9, at = "screen" }),
	trade_done = a({
		sound = "reward_jingle",
		group = "SFX",
		cooldown = 2,
		at = "self",
		vfx = { fx("sparkle", GOLD_GLOW, 14, 0.6), fx("ring", GOLD, nil, 6) },
	}),
	-- no net input exists yet (catching is proximity); a future catch input calls
	-- FeedbackController.fire("net_swing", { at = ... }) (one line, FEEL.md)
	net_swing = a({ sound = "net_swing", group = "SFX", cooldown = 0.15, pitchVary = 0.06, at = "screen" }),

	-- catch (the runner chase; catching is proximity: the ring fills while in range) ------------------
	chase_start = a({ sound = "chase_start", group = "SFX", cooldown = 3, volume = 0.8, at = "screen" }),
	rush_warn = a({
		sound = "runner_escape",
		group = "SFX",
		cooldown = 0.35,
		pitch = 0.78,
		at = "target",
		spatial = true,
	}),
	rush_hit = a({
		sound = "catch_pop",
		group = "SFX",
		cooldown = 0.25,
		pitch = 0.58,
		pitchVary = 0.05,
		at = "target",
		spatial = true,
		vfx = { fx("puff", SNOW, 14, 2.5), fx("ring", HEAT, nil, 5) },
	}),
	runner_bolt = a({
		sound = "runner_escape",
		group = "SFX",
		cooldown = 0.5,
		at = "target",
		spatial = true,
		vfx = { fx("puff", SNOW, 12, 2) },
	}),
	-- the local player's net comes into range (soft lock-on), then a tick per quarter of the ring
	catch_lock = a({ sound = "glint", group = "SFX", cooldown = 0.8, volume = 0.6, pitch = 1.2, at = "target" }),
	catch_tick = a({
		sound = "catch_pop",
		group = "SFX",
		cooldown = 0.12,
		volume = 0.45,
		at = "target",
		escalate = esc("count", 0, 1, 0.12),
	}),
	catch_success = a({
		sound = "catch_pop",
		group = "SFX",
		cooldown = 0.5,
		at = "target",
		vfx = { fx("sparkle", GOLD_GLOW, 16, 0.7), fx("ring", GOOD, nil, 6) },
	}),
	-- the Away card (coins the exhibit earned while the player was away, AwayController)
	away_reward = a({
		sound = "reward_jingle",
		group = "SFX",
		cooldown = 5,
		volume = 0.8,
		at = "screen",
		vfx = { fx("uiDots", GOLD, 10, 14, nil, "Coins") },
	}),
	runner_tired = a({
		sound = "pet_store",
		group = "SFX",
		cooldown = 2,
		volume = 0.5,
		pitch = 0.85,
		at = "target",
		spatial = true,
		vfx = { fx("puff", SNOW, 6, 1.2) },
	}),
	runner_vanish = a({
		sound = "runner_vanish",
		group = "SFX",
		cooldown = 0.3,
		at = "target",
		spatial = true,
		vfx = { fx("puff", FROST, 12, 2), fx("sparkle", SNOW, 10, 0.6) },
	}),
	runner_refreeze = a({
		sound = "refreeze",
		group = "SFX",
		cooldown = 1,
		at = "target",
		spatial = true,
		vfx = { fx("shards", FROST, 14, 0.7), fx("puff", SNOW, 12, 2.4) },
	}),

	-- reveal (scheduled on RevealTiming's beats from BlockCracked) --------------------------------------
	reveal_build = a({ sound = "reveal_build", group = "SFX", cooldown = 0.5, volume = 0.8, at = "screen" }),
	reveal_new = a({ sound = "reveal_new", group = "SFX", cooldown = 0.5, at = "screen" }),
	-- the local catch's world reaction where the pet came out (ring from tier 2, pillar from tier 5);
	-- colour: the rarity's
	reveal_world = a({
		group = "SFX",
		cooldown = 0.5,
		at = "target",
		vfx = { fx("sparkle", nil, 10, 0.6), fx("ring", nil, nil, 5), fx("pillar", nil, nil, 14, true) },
		escalate = esc("tier", 0.18, 2.4),
	}),

	-- world and other players --------------------------------------------------------------------------
	rare_banner = a({ sound = "rare_banner", group = "SFX", cooldown = 5, volume = 0.8, at = "screen" }),
	festival = a({
		sound = "festival",
		group = "SFX",
		cooldown = 5,
		at = "self",
		vfx = { fx("sparkle", GOLD_GLOW, 24, 0.8), fx("uiDots", GOLD, 14, 12) },
	}),
	weather_change = a({ sound = "weather_gust", group = "SFX", cooldown = 20, volume = 0.8, at = "screen" }),
} :: { [string]: Action }

-- Reveal sounds by rarity tier 1..9 (Config/Rarities): four bands that grow with the tier, about one
-- step every two tiers (Common/Uncommon pop, Rare/Epic sparkle, Legendary/Mythic fanfare, Celestial+
-- choir). The build plays at the charge beat from `buildFrom`; the music ducks from `duckFrom`.
FeedbackBank.reveal = {
	bands = {
		"reveal_t1",
		"reveal_t1",
		"reveal_t2",
		"reveal_t2",
		"reveal_t3",
		"reveal_t3",
		"reveal_t4",
		"reveal_t4",
		"reveal_t4",
	} :: { string },
	volume = { 0.8, 0.85, 0.9, 0.95, 1, 1, 1, 1, 1 } :: { number },
	buildFrom = 3,
	duckFrom = 5,
	worldFrom = 2, -- the world ring from this tier
	pillarFrom = 5,
}

-- Area music (Controllers/FeedbackMusicController): calm, cold, ambient loops by area
-- (ZoneLookController.area(): "hub" or a biome id), crossfaded; an unproven track falls back to the
-- hub's, and with neither the area is silent. The Music volume in Settings scales the group.
FeedbackBank.music = {
	tracks = {
		hub = "music_hub",
		birch = "music_birch",
		amber = "music_amber",
		coral = "music_coral",
		pine = "music_pine",
		forge = "music_forge",
		grotto = "music_grotto",
		polar = "music_polar",
		sanctum = "music_sanctum",
	} :: { [string]: string },
	fallback = "hub",
	fade = 2.5, -- seconds of crossfade between two areas
	settle = 1.5, -- seconds the camera stays in an area before its track starts (no flicker on borders)
	duck = 0.35, -- music level under a big reveal or festival (of its own level)
	duckFade = 0.3,
	-- AUD-01 event theme (Hooks agent, 2026-12-05): while a server event is live the event's track
	-- replaces the area track (same crossfade), only where the event's driver says (an area id, or
	-- everywhere). Drivers call FeedbackMusicController.setEvent(kind, on, area?): COR-01 Core Ice
	-- (the hub crater) and SOC-02 comets (the zone it landed in). The first live kind in `eventOrder`
	-- whose track is proven wins; an unproven event track leaves the area music playing.
	events = {
		coreIce = "music_event",
		comet = "music_event",
	} :: { [string]: string },
	eventOrder = { "coreIce", "comet" } :: { string },
}

-- Footsteps (Controllers/FeedbackStepsController): by the floor material under the character.
FeedbackBank.steps = {
	roles = { snow = "step_snow", ice = "step_ice", wood = "step_wood", stone = "step_stone" } :: { [string]: string },
	volume = 0.9, -- own steps (scale on the bank volume)
	othersVolume = 0.5, -- other players' steps
	othersMax = 3, -- nearest other characters with steps
	othersRange = 30, -- studs
	pitchVary = 0.08,
}

-- Buttons that never tick (they have their own sound): the reveal card, panel Close (ui_close plays
-- when the panel closes).
FeedbackBank.silentButtons = { RevealCard = true, Close = true } :: { [string]: boolean }

-- A toast plays ui_toast only when no other feedback sounded in this window (a toast that comes with
-- an action already has that action's sound).
FeedbackBank.toastQuiet = 0.35

-- Loudness band (docs/notes/FEEL.md "Loudness band", Fixes R4 2026-12-05): a feel role's level is its
-- measured raw peak x its bank volume (Config/SoundBank `peak`, `volume`), as a share of the catch
-- pop's. UI roles (ui_*) sit in `ui`, footsteps (step_*) in `step`, every other one-shot in `sfx`;
-- music is not banded. art/audio/apply_feel_bank.py writes the bank volumes from the same numbers
-- (BAND, SHARE); tests/Feedback.spec checks the bank against this table.
FeedbackBank.loudness = {
	pop = "catch_pop",
	ui = { 0.25, 0.7 },
	sfx = { 0.25, 1.0 },
	step = { 0.05, 0.5 },
}

return FeedbackBank
