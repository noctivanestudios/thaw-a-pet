--!strict
-- Secret triggers (GAME_SPEC R28, §3 Achievements, secrets and style, §4 Secrets; SEC-01). Pure: every
-- decision comes from fixtures (positions, ground, movement flags, condition, unlocked zones, chain
-- steps), so tests/Secrets.spec pins each rule without a server. Holds no secret content: the
-- catalogue (ids, triggers, conditions, rewards) lives server-only in ServerScriptService
-- Server/Secrets/Catalogue and the anchors in ServerStorage (written by world/Secrets), so nothing a
-- client can read names, places or hints at a secret.
--
-- Triggers:
-- * place: the character's root within `radius` studs (flat) of the anchor and at standing height
--   over it (ROOT_UP +- ROOT_TOL, so a player on a hollow log's roof is not inside it), standing on
--   ground, no movement flag (R21 overdraw, a server move or a jump between two polls) in the last
--   FLAG_CLEAR s, the condition holding and the zone unlocked, all of that for DWELL s without a break.
-- * prompt: a ProximityPrompt trigger the server re-checks: the root within PROMPT_REACH of the anchor
--   (the prompt's part), a clear ray from the head, at most PROMPT_RATE tries a second, the condition
--   and the zone.
-- * dig: a catch of a `dig` twist pet whose catch point is within DIG_REACH (flat) of the anchor.
-- * chain: ordered steps; only the step after the saved one counts (Systems/Achievements.secretStep).

local SecretLogic = {}

-- Location secrets are shelved for launch. Keep the catalogue and saved discoveries intact.
SecretLogic.ENABLED = false

SecretLogic.DWELL = 1 -- seconds on the spot (place)
SecretLogic.FLAG_CLEAR = 2 -- seconds since the last movement flag (place)
SecretLogic.ROOT_UP = 3 -- the root's height over the ground a character stands on (R15 default)
SecretLogic.ROOT_TOL = 3 -- the root may be this far above or below ROOT_UP over the anchor
SecretLogic.PROMPT_REACH = 10 -- studs from the root to the anchor (the prompt's reach is 8)
SecretLogic.PROMPT_RATE = 2 -- tries a second at most (per player)
SecretLogic.DIG_REACH = 15 -- studs (flat) from the catch point to the anchor
-- a move between two polls longer than walk x JUMP_SLACK x dt + JUMP_EXTRA is a jump (a teleport)
SecretLogic.JUMP_SLACK = 1.3
SecretLogic.JUMP_EXTRA = 6
SecretLogic.EPS = 1e-6

-- The world's condition now (SpeciesConditions.live: night and the server weather id).
export type Context = { night: boolean, weather: string }

export type Trigger = {
	kind: string, -- "place" | "prompt" | "dig"
	radius: number?, -- place: studs (flat) from the anchor
	verb: string?, -- prompt: its one verb
	hold: number?, -- prompt: seconds to hold (nil or 0: a tap)
}

-- One place of a secret: a single secret has one, a chain one per step (in order).
export type Step = {
	zone: string?, -- the zone it is in (nil: the hub, always open)
	trigger: Trigger,
	cond: string?, -- nil | "night" | "snowfall" | "blizzard" | "aurora"
}

SecretLogic.CONDITIONS = { night = true, snowfall = true, blizzard = true, aurora = true } :: { [string]: boolean }
SecretLogic.KINDS = { place = true, prompt = true, dig = true } :: { [string]: boolean }

-- Whether `cond` holds in `ctx`. Aurora Night is a night weather: it needs both.
function SecretLogic.condition(cond: string?, ctx: Context): boolean
	if cond == nil then
		return true
	elseif cond == "night" then
		return ctx.night == true
	elseif cond == "aurora" then
		return ctx.night == true and ctx.weather == "aurora"
	elseif cond == "snowfall" or cond == "blizzard" then
		return ctx.weather == cond
	end
	return false -- an unknown condition never holds
end

-- Whether the step's zone is unlocked (the hub always is).
function SecretLogic.zoneOpen(zone: string?, zones: { [string]: boolean }?): boolean
	return zone == nil or (zones ~= nil and zones[zone] == true)
end

local function finite(v: Vector3): boolean
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < math.huge
end

local function flat(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end
SecretLogic.flat = flat

-- Whether a root at `pos` stands within `radius` of the anchor (flat) at standing height over it.
function SecretLogic.within(anchor: Vector3, pos: Vector3, radius: number): boolean
	if not finite(pos) or not finite(anchor) then
		return false
	end
	local dy = pos.Y - (anchor.Y + SecretLogic.ROOT_UP)
	return flat(anchor, pos) <= radius + SecretLogic.EPS and math.abs(dy) <= SecretLogic.ROOT_TOL
end

-- Whether a character moved from `prev` to `pos` in `dt` s faster than walking allows (a teleport, a
-- fling or a server move): such a move is a movement flag.
function SecretLogic.jumped(prev: Vector3, pos: Vector3, dt: number, walk: number): boolean
	if not finite(prev) or not finite(pos) then
		return true
	end
	local limit = math.max(0, walk) * SecretLogic.JUMP_SLACK * math.max(0, dt) + SecretLogic.JUMP_EXTRA
	return flat(prev, pos) > limit
end

-- One poll of a place step: what the server sees of the player now.
export type Sample = {
	pos: Vector3, -- the character's root
	grounded: boolean, -- standing on something (not in the air)
	flaggedAt: number?, -- the last movement flag (os.clock seconds), nil = never
	now: number,
	ctx: Context,
	zones: { [string]: boolean }?, -- the profile's unlocked zones
}

-- Every instant check of a place step (all but the dwell). Returns ok and, when not, why.
function SecretLogic.placeReady(step: Step, anchor: Vector3, s: Sample): (boolean, string?)
	if step.trigger.kind ~= "place" then
		return false, "kind"
	end
	if not SecretLogic.zoneOpen(step.zone, s.zones) then
		return false, "zone"
	end
	if not SecretLogic.within(anchor, s.pos, step.trigger.radius or 0) then
		return false, "far"
	end
	if not s.grounded then
		return false, "air"
	end
	if s.flaggedAt ~= nil and s.now - s.flaggedAt < SecretLogic.FLAG_CLEAR then
		return false, "flag"
	end
	if not SecretLogic.condition(step.cond, s.ctx) then
		return false, "condition"
	end
	return true, nil
end

-- The dwell clock of a place step: `since` = when every check began to hold without a break (nil: not
-- now). Returns the new `since` and whether the step is done (DWELL s held).
function SecretLogic.dwell(since: number?, now: number, ready: boolean): (number?, boolean)
	if not ready then
		return nil, false
	end
	local start = since or now
	return start, now - start >= SecretLogic.DWELL - SecretLogic.EPS
end

-- A prompt trigger as the server sees it.
export type PromptTry = {
	root: Vector3?, -- the character's root (nil: no character)
	clear: boolean, -- a clear ray from the head to the prompt's part
	tries: { number }, -- the player's earlier tries (os.clock seconds)
	now: number,
	ctx: Context,
	zones: { [string]: boolean }?,
}

-- Whether a prompt trigger counts. Returns ok, why not, and the player's tries to keep (this try is
-- recorded whenever the rate allows it, counted or not, so spamming from afar uses up the rate).
function SecretLogic.promptOk(step: Step, anchor: Vector3, t: PromptTry): (boolean, string?, { number })
	local recent: { number } = {}
	for _, at in t.tries do
		if t.now - at < 1 then
			table.insert(recent, at)
		end
	end
	if #recent >= SecretLogic.PROMPT_RATE then
		return false, "rate", recent
	end
	table.insert(recent, t.now)
	if step.trigger.kind ~= "prompt" then
		return false, "kind", recent
	end
	if not SecretLogic.zoneOpen(step.zone, t.zones) then
		return false, "zone", recent
	end
	local root = t.root
	if not root or not finite(root) or (root - anchor).Magnitude > SecretLogic.PROMPT_REACH + SecretLogic.EPS then
		return false, "far", recent
	end
	if not t.clear then
		return false, "sight", recent
	end
	if not SecretLogic.condition(step.cond, t.ctx) then
		return false, "condition", recent
	end
	return true, nil, recent
end

-- Whether a catch counts for a dig step: a `dig` twist pet caught within DIG_REACH (flat) of the
-- anchor, in an unlocked zone, in the condition.
function SecretLogic.digOk(
	step: Step,
	anchor: Vector3,
	at: Vector3?,
	twist: string?,
	ctx: Context,
	zones: { [string]: boolean }?
): (boolean, string?)
	if step.trigger.kind ~= "dig" then
		return false, "kind"
	end
	if twist ~= "dig" then
		return false, "twist"
	end
	if not SecretLogic.zoneOpen(step.zone, zones) then
		return false, "zone"
	end
	if not at or not finite(at) or flat(anchor, at) > SecretLogic.DIG_REACH + SecretLogic.EPS then
		return false, "far"
	end
	if not SecretLogic.condition(step.cond, ctx) then
		return false, "condition"
	end
	return true, nil
end

-- Whether `step` (1-based) is the next step of a chain with `have` steps saved and `steps` in all.
function SecretLogic.nextStep(have: number, steps: number, step: number): boolean
	return step == have + 1 and step >= 1 and step <= steps
end

-- The anchor folder's child name for secret `id` (a single secret: `step` nil) or its chain step.
function SecretLogic.anchorName(id: string, step: number?): string
	return if step then `{id}#{step}` else id
end

return SecretLogic
