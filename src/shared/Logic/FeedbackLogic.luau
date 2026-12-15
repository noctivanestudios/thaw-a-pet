--!strict
-- FeedbackLogic (AUD-01, owner 2026-12-04 feel request): the pure rules behind Controllers/Feedback*
-- (Config/FeedbackBank is the data). No Instances or services, so tests/Feedback.spec pins it under
-- Lune: per-action cooldowns, escalation, Low effects, reveal bands, music choice and crossfade,
-- footstep surfaces and strides, the catch ring's quarter ticks, the coin-gain merge, which
-- collector payouts toast (not Magnet's) and the one sound per follower change (spec rev 132).

local FeedbackLogic = {}

local function finite(x: any): boolean
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

-- Cooldown gate ------------------------------------------------------------------------------------

export type Gate = { last: { [string]: number } }

function FeedbackLogic.newGate(): Gate
	return { last = {} }
end

-- True (and remembers `now`) when `key` last passed at least `cooldown` seconds ago.
function FeedbackLogic.pass(gate: Gate, key: string, now: number, cooldown: number): boolean
	local last = gate.last[key]
	if last and now - last < cooldown then
		return false
	end
	gate.last[key] = now
	return true
end

-- The change cue's cooldown key for a weather turn from `prev` to `nxt`: one key per weather, so a new
-- weather always sounds, even right after another turn (Studio round 4, 2026-12-05: Snowfall made no
-- change cue; the one shared 20 s cooldown swallowed a turn set soon after the previous one). nil when
-- it is no turn: the first value, the same weather again, or not a weather id.
function FeedbackLogic.weatherKey(prev: any, nxt: any): string?
	if type(nxt) ~= "string" or nxt == "" or prev == nil or prev == nxt then
		return nil
	end
	return "weather_change:" .. nxt
end

-- Escalation -----------------------------------------------------------------------------------------

export type Scale = { count: number, size: number, pitch: number }

-- How much bigger the `n`th step of an escalating action is (n = level, day, stars, tier, ...; 1 is
-- the base): counts x mult, sizes x sqrt(mult), pitch + pitchStep per step, all capped by `max`.
function FeedbackLogic.escalate(esc: { step: number, max: number, pitchStep: number? }?, n: any): Scale
	if not esc or not finite(n) then
		return { count = 1, size = 1, pitch = 0 }
	end
	local k = math.max(0, math.floor(n) - 1)
	local mult = math.clamp(1 + esc.step * k, 1, math.max(esc.max, 1))
	local pitch = math.clamp((esc.pitchStep or 0) * k, 0, 0.5)
	return { count = mult, size = math.sqrt(mult), pitch = pitch }
end

-- A particle or dot count after escalation and Low effects (halved, at least 1; 0 stays 0).
function FeedbackLogic.count(base: number?, mult: number, low: boolean): number
	local n = math.floor((base or 0) * mult + 0.5)
	if n <= 0 then
		return 0
	end
	if low then
		n = math.max(1, math.floor(n / 2))
	end
	return math.min(n, 60)
end

-- Whether an effect draws at all (heavy effects are off with Low effects).
function FeedbackLogic.draws(vfx: { heavy: boolean? }, low: boolean): boolean
	return not (low and vfx.heavy == true)
end

-- Coins merged into one "+N" cue: the amount of the escalation step for a coin collect (1 = small,
-- grows with the order of magnitude of the amount, so 10x more coins is one step, not 10x the dots).
function FeedbackLogic.amountStep(amount: any): number
	if not finite(amount) or amount <= 0 then
		return 1
	end
	return 1 + math.floor(math.log10(math.max(amount, 1)))
end

-- Reveal ---------------------------------------------------------------------------------------------

export type RevealPlan = {
	band: string?, -- sound role at the burst
	volume: number,
	build: boolean, -- the charge riser plays
	duck: boolean, -- the music ducks for the card
	world: boolean, -- the ground ring where the pet came out
	pillar: boolean,
}

function FeedbackLogic.reveal(
	cfg: {
		bands: { string },
		volume: { number },
		buildFrom: number,
		duckFrom: number,
		worldFrom: number,
		pillarFrom: number,
	},
	tier: any
): RevealPlan
	local t = if finite(tier) then math.clamp(math.floor(tier), 1, #cfg.bands) else 1
	return {
		band = cfg.bands[t],
		volume = cfg.volume[t] or 1,
		build = t >= cfg.buildFrom,
		duck = t >= cfg.duckFrom,
		world = t >= cfg.worldFrom,
		pillar = t >= cfg.pillarFrom,
	}
end

-- Music ----------------------------------------------------------------------------------------------

-- The track role for `area` among the `ready` roles: the area's own, else the fallback area's, else nil.
function FeedbackLogic.musicFor(
	tracks: { [string]: string },
	fallback: string,
	area: string?,
	ready: (string) -> boolean
): string?
	local own = if area then tracks[area] else nil
	if own and ready(own) then
		return own
	end
	local base = tracks[fallback]
	if base and ready(base) then
		return base
	end
	return nil
end

-- AUD-01 event theme: the track of the first kind in `order` that is live where the camera is, among
-- the `ready` roles, else nil (the area music plays). `live[kind]` is true (everywhere) or an area id
-- (only there); a kind not live is absent or false.
function FeedbackLogic.eventMusic(
	events: { [string]: string },
	order: { string },
	live: { [string]: string | boolean },
	area: string?,
	ready: (string) -> boolean
): string?
	for _, kind in order do
		local where = live[kind]
		local here = where == true or (type(where) == "string" and where == area)
		local role = events[kind]
		if here and role and ready(role) then
			return role
		end
	end
	return nil
end

-- Equal-power crossfade at `t` seconds of `duration`: (outgoing, incoming) levels, 1 -> 0 and 0 -> 1.
function FeedbackLogic.crossfade(t: number, duration: number): (number, number)
	if not finite(t) or not finite(duration) or duration <= 0 then
		return 0, 1
	end
	local x = math.clamp(t / duration, 0, 1)
	return math.cos(x * math.pi / 2), math.sin(x * math.pi / 2)
end

-- Footsteps ------------------------------------------------------------------------------------------

local SURFACE: { [string]: string } = {
	Snow = "snow",
	Ground = "snow",
	Grass = "snow",
	LeafyGrass = "snow",
	Mud = "snow",
	Sand = "snow",
	Salt = "snow",
	Fabric = "snow",
	Ice = "ice",
	Glacier = "ice",
	Glass = "ice",
	Wood = "wood",
	WoodPlanks = "wood",
	Slate = "stone",
	Rock = "stone",
	Concrete = "stone",
	Cobblestone = "stone",
	Brick = "stone",
	Granite = "stone",
	Basalt = "stone",
	Pavement = "stone",
	Limestone = "stone",
	Marble = "stone",
	Sandstone = "stone",
	CrackedLava = "stone",
	Asphalt = "stone",
	Metal = "stone",
	DiamondPlate = "stone",
	CorrodedMetal = "stone",
	Plastic = "stone",
	SmoothPlastic = "stone",
	Neon = "stone",
	Foil = "stone",
	Pebble = "stone",
}

-- The step surface for a floor material name (Enum.Material.Name), nil in the air or water.
function FeedbackLogic.surface(material: string?): string?
	if not material or material == "Air" or material == "Water" then
		return nil
	end
	return SURFACE[material] or "stone"
end

-- Studs between two steps at a horizontal speed (a longer stride when running), nil when too slow.
function FeedbackLogic.stride(speed: number): number?
	if not finite(speed) or speed < 2 then
		return nil
	end
	return math.clamp(speed * 0.17, 2.2, 4.5)
end

-- Adds `dist` studs walked to `acc`; returns the new accumulator and whether a step sounds. One step
-- at most per call (a long frame never fires a burst of steps).
function FeedbackLogic.stepAdvance(acc: number, dist: number, stride: number?): (number, boolean)
	if not stride or not finite(dist) or dist <= 0 then
		return 0, false
	end
	local total = acc + dist
	if total >= stride then
		return math.min(total - stride, stride), true
	end
	return total, false
end

-- Catch ring -----------------------------------------------------------------------------------------

-- The quarter mark (1, 2 or 3) the ring passed going from `before` to `after` (0..1), the highest
-- one; nil when none (or the ring went down).
function FeedbackLogic.ringTick(before: any, after: any): number?
	if not finite(before) or not finite(after) or after <= before then
		return nil
	end
	local hit: number? = nil
	for q = 1, 3 do
		local mark = q / 4
		if before < mark and after >= mark then
			hit = q
		end
	end
	return hit
end

-- Coins ----------------------------------------------------------------------------------------------

-- Whether a coin rise is "unexplained" (no other feedback cue within `quiet` seconds): only those
-- tick, so a purchase refund, an upgrade or a collect never sound twice.
function FeedbackLogic.coinTick(delta: any, sinceCue: number, quiet: number): boolean
	return finite(delta) and delta > 0 and sinceCue >= quiet
end

-- Whether a collector payout (Notify "collected") shows the "+N Coins from your exhibit" toast. Not
-- for Magnet's payouts (sku "magnet"; SKL-01-AC6, GAME_SPEC §8 "Magnet: the existing +Coins pop ...
-- None of them shows text"): those keep the coin fly and the counter tick only.
function FeedbackLogic.collectToast(payload: any): boolean
	return type(payload) == "table" and payload.sku ~= "magnet"
end

-- Pet sounds (spec rev 132, GAME_SPEC §4 Pet sounds, PSND-01) ---------------------------------------

export type FollowCue = {
	follow: string?, -- the pet that started following whose model shows the follow cue (nil: none)
	store: string?, -- the pet that stopped following whose last spot shows the puff (nil: none)
	storeMuted: boolean, -- the puff draws without its sound
}

-- The cues of one follower change, from the uids that followed `before` to the synced `list`: one
-- follow cue however many pets started following in it (Follow them, a quick-follow swap, a set), at
-- the first new one in the list; one puff for the pets that stopped following, quiet when the same
-- change started a follow or a base placement sounded `sincePlace` seconds ago (under `quiet`), so one
-- action makes one sound.
function FeedbackLogic.followCue(
	before: { [string]: boolean },
	list: { any },
	sincePlace: number,
	quiet: number
): FollowCue
	local now: { [string]: boolean } = {}
	local follow: string? = nil
	for _, uid in list do
		if type(uid) == "string" then
			now[uid] = true
			if not follow and not before[uid] then
				follow = uid
			end
		end
	end
	local gone: { string } = {}
	for uid in before do
		if not now[uid] then
			table.insert(gone, uid)
		end
	end
	table.sort(gone)
	return {
		follow = follow,
		store = gone[1],
		storeMuted = follow ~= nil or (finite(sincePlace) and sincePlace < quiet),
	}
end

return FeedbackLogic
