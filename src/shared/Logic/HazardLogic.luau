--!strict
-- Spec rev 153 (GAME_SPEC §4 Hazards; owner 2026-12-08: "if a player steps into this pool, he takes real
-- damage"): the Radiant Scar's pool of molten star-gold burns whoever wades in. Pure rules shared by the
-- server (Systems/Hazards, the only one that deals damage) and the client (Controllers/HazardController,
-- the warning sizzle only).
--
-- One marker locates the pool. The scorched bank uses the actual stepped Pit/Bank parts.
-- Only player feet are checked. The rim, flying pets and ice keep their original bounds.

local HazardLogic = {}

HazardLogic.TAG = "HazardPool" -- the pool's boxes (BaseParts, any turn about the vertical)
HazardLogic.DPS = 15 -- burn units per second between hits
HazardLogic.TICK = 0.25 -- seconds between the server's checks
HazardLogic.GRACE = 0.5 -- seconds in the pool before the first damage (the sizzle warns first)
HazardLogic.RESET = 1 -- seconds out of the pool before its clock starts again (a hop out is no escape)
HazardLogic.MAX_STEP = 1 -- a longer gap between two checks (a server hitch) counts as this much
HazardLogic.R6_HIP = 2 -- an R6 rig's legs under its root (its HipHeight is 0)

export type Area = {
	cframe: CFrame,
	size: Vector3,
}

export type State = {
	exposed: boolean, -- first observation establishes time zero for this exposure
	started: boolean, -- first hit already triggered for this exposure
	burn: number, -- fraction of a full health bar, stored as burn units
	inside: number, -- seconds in the pool (kept through short hops out)
	away: number, -- seconds out of it since the last time in
}

function HazardLogic.newState(): State
	return { inside = 0, away = 0, burn = 0, exposed = false, started = false }
end

-- The area of a marker part (its box).
function HazardLogic.areaOf(part: BasePart): Area
	return { cframe = part.CFrame, size = part.Size }
end

-- Player damage and client cues share the bank footprint. Catch paths still use areaOf.
-- Extend just above the floor for uneven stance, including the thin luminous cracks.
function HazardLogic.burnAreas(marker: BasePart): { Area }
	local pool = HazardLogic.areaOf(marker)
	local areas = { pool }
	local parent = marker.Parent
	local crater = parent and parent.Parent
	local pit = crater and crater:FindFirstChild("Pit")
	if marker:GetAttribute("Hazard") ~= "moltenPool" or not pit then
		return areas
	end
	local rise = Vector3.new(0, 0.35, 0)
	pool.cframe += rise / 2
	pool.size += rise
	for _, bank in pit:GetChildren() do
		if bank:IsA("BasePart") and string.match(bank.Name, "^Bank%d+$") then
			table.insert(areas, { cframe = bank.CFrame + rise / 2, size = bank.Size + rise })
		end
	end
	return areas
end

-- True when `point` (a character's feet) lies inside the box of `area`.
function HazardLogic.inArea(area: Area, point: Vector3): boolean
	local l = area.cframe:PointToObjectSpace(point)
	local h = area.size / 2
	return math.abs(l.X) <= h.X and math.abs(l.Y) <= h.Y and math.abs(l.Z) <= h.Z
end

-- True when `point` lies inside any of `areas`.
function HazardLogic.inAny(areas: { Area }, point: Vector3): boolean
	for _, a in areas do
		if HazardLogic.inArea(a, point) then
			return true
		end
	end
	return false
end

-- Where a character's feet are: the bottom of its root part less the legs under it (`hipHeight`: the
-- Humanoid's HipHeight for R15, R6_HIP for R6).
function HazardLogic.feet(rootPosition: Vector3, rootHeight: number, hipHeight: number): Vector3
	return rootPosition - Vector3.new(0, rootHeight / 2 + math.max(hipHeight, 0), 0)
end

-- Advances one player's time in the pool by `dt` seconds (clamped to 0..MAX_STEP; NaN counts as 0) and
-- returns the damage for this step: nothing while out or during the GRACE, then DPS for every second
-- past it. Out of the pool for RESET seconds, the clock starts again (the next wade waits the grace).
function HazardLogic.step(state: State, inside: boolean, dt: number): number
	local step = if dt == dt then math.clamp(dt, 0, HazardLogic.MAX_STEP) else 0
	if not inside then
		state.away += step
		if state.away >= HazardLogic.RESET then
			state.inside = 0
			state.burn = 0
			state.exposed = false
			state.started = false
		end
		return 0
	end
	state.away = 0
	-- The previous interval may have elapsed entirely on safe ground.
	if not state.exposed then
		state.exposed = true
		return 0
	end
	local before = state.inside
	state.inside = before + step
	local burning = state.inside - math.max(before, HazardLogic.GRACE)
	return if burning > 0 then burning * HazardLogic.DPS else 0
end

-- First hit as soon as the warning ends. Keep the usual interval between subsequent
-- hearts and carry fractional progress through a brief jump or a bank-to-pool crossing.
function HazardLogic.burnHit(state: State, damage: number, maxHearts: number): boolean
	if damage <= 0 then
		return false
	end
	state.burn += damage
	if not state.started then
		state.started = true
		return true
	end
	local threshold = 100 / maxHearts
	if state.burn < threshold then
		return false
	end
	state.burn -= threshold
	return true
end

return HazardLogic
