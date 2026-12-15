--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Cost harness for pet animation (ANM-01 AC5, GAME_SPEC §7 Cost, §13). Builds the real pets offline
-- with Lune's @lune/roblox DOM and runs the pure animation (Logic/PetRig, Logic/PetAnim) the way
-- Controllers/PetAnimController does: one rig per species (built and fitted on first sight), tiers by
-- PetAnim.rank every RETIER seconds (nearest FULL_MAX on screen within FULL_DIST every frame, the other
-- on-screen pets within SLOW_DIST at SLOW_DT, none beyond or off screen), a 60 FPS camera walk.
--
-- A full server: PLAYERS players with FOLLOWERS followers each round the hub, RUNNERS runners in a
-- chase, EXHIBITS exhibit pets on the plots; the camera walks the hub at 16 studs/s. Prints the tier
-- counts, parts written per frame, Lune CPU ms per frame for the pose maths (median, P95, max), the
-- first-sight rig cost per species and the Lua heap growth per frame. Times are Lune CPU time, a
-- relative proxy only: no rendering, no BulkMoveTo, no engine; the Studio MicroProfiler label
-- "PetAnim" (PetAnimController) is the real number. From the repository root:
--
--   lune run tools/sim/pet_anim_probe.luau

local roblox = require("@lune/roblox")
local env = require("./lune_env")

for _, k in { "Instance", "Enum", "ColorSequence", "NumberSequence", "NumberSequenceKeypoint", "NumberRange" } do
	env.globals[k] = roblox[k]
end
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local Shared = env.game:GetService("ReplicatedStorage").Shared
local PetBuilder = env.require(Shared.PetBuilder)
local Pets = env.require(Shared.Config.Pets)
local PetAnim = env.require(Shared.Logic.PetAnim)
local PetRig = env.require(Shared.Logic.PetRig)

local PLAYERS, FOLLOWERS, RUNNERS, EXHIBITS = 12, 5, 10, 140
local FPS, SECONDS, RETIER = 60, 20, 0.25
local FOV, ASPECT, MARGIN = math.rad(70), 16 / 9, 0.15

-- a fixed stream so every run lays out the same server
local seed = 20261204
local function rand(): number
	seed = (seed * 1103515245 + 12345) % 2147483648
	return seed / 2147483648
end

local rigs, rigMs = {}, {}
local function newPet(sp, ctx: string, at: Vector3, speed: number)
	local model = PetBuilder.build(sp.id, "normal", {})
	local d = PetRig.describe(model, 1)
	local rig = rigs[sp.id]
	if not rig then
		local t0 = os.clock()
		rig = PetRig.build(d.parts, {
			species = sp.id,
			plan = sp.plan,
			family = PetAnim.familyOf(sp),
			pivots = d.pivots,
			height = d.height,
		})
		PetAnim.fit(rig)
		rigMs[sp.id] = (os.clock() - t0) * 1000
		rigs[sp.id] = rig
	end
	local rest0, size0 = {}, {}
	for i, p in d.parts do
		rest0[i] = p.cf
		size0[i] = p.size
	end
	return {
		rt = PetAnim.newRuntime(rig, rest0, size0, d.height, ctx, rand()),
		at = at,
		speed = speed,
		heading = rand() * 2 * math.pi,
		slot = { dist = 0, visible = false, parts = #d.parts, tier = 0 },
		acc = rand() * PetAnim.SLOW_DT,
	}
end

local pets, slots = {}, {}
local function add(p)
	table.insert(pets, p)
	table.insert(slots, p.slot)
end
local list = Pets.list
for _ = 1, PLAYERS do
	-- each player somewhere in the hub, walking or standing
	local centre = Vector3.new((rand() - 0.5) * 220, 0, (rand() - 0.5) * 220)
	local walking = rand() < 0.6
	for _ = 1, FOLLOWERS do
		local off = Vector3.new((rand() - 0.5) * 10, 0, (rand() - 0.5) * 10)
		add(newPet(list[1 + math.floor(rand() * #list)], "follower", centre + off, if walking then 16 else 0))
	end
end
for _ = 1, RUNNERS do
	add(newPet(list[1 + math.floor(rand() * #list)], "runner", Vector3.new((rand() - 0.5) * 80, 0, 40 + rand() * 60), 14))
end
for i = 1, EXHIBITS do
	-- plots in a ring of rows round the hub
	local a = 2 * math.pi * (i / EXHIBITS)
	local r = 90 + (i % 4) * 8
	add(newPet(list[1 + math.floor(rand() * #list)], "exhibit", Vector3.new(math.cos(a) * r, 0, math.sin(a) * r), 0))
end

-- the camera walks across the hub and turns slowly
local function camera(t: number): (Vector3, Vector3)
	local pos = Vector3.new(-120 + 16 * t * 0.75, 6, -40 + 16 * t * 0.4)
	local yaw = 0.3 * t
	return pos, Vector3.new(math.sin(yaw), -0.15, math.cos(yaw)).Unit
end

local function onScreen(camPos: Vector3, look: Vector3, p: Vector3): boolean
	local v = p - camPos
	local z = v:Dot(look)
	if z <= 0 then
		return false
	end
	local right = look:Cross(Vector3.yAxis).Unit
	local up = right:Cross(look)
	local tanV = math.tan(FOV / 2) * (1 + MARGIN)
	local tanH = tanV * ASPECT
	return math.abs(v:Dot(right) / z) <= tanH and math.abs(v:Dot(up) / z) <= tanV
end

local dt = 1 / FPS
local frames = SECONDS * FPS
local times, parts, fullN, slowN = {}, {}, {}, {}
local retier = RETIER
local grown = 0 -- KB the heap grew within the frames' pose maths (GC steps make it a lower bound)
for f = 1, frames do
	local t = f * dt
	retier += dt
	if retier >= RETIER then
		retier = 0
		local camPos, look = camera(t)
		for _, p in pets do
			p.slot.dist = (p.at - camPos).Magnitude
			p.slot.visible = onScreen(camPos, look, p.at)
		end
		local full, slow = PetAnim.rank(slots)
		table.insert(fullN, full)
		table.insert(slowN, slow)
	end
	local kb0 = gcinfo()
	local t0 = os.clock()
	local written = 0
	for _, p in pets do
		local tier = p.slot.tier
		local step = 0
		if tier == 2 then
			step = p.acc + dt
		elseif tier == 1 then
			p.acc += dt
			if p.acc >= PetAnim.SLOW_DT then
				step = p.acc
			end
		end
		if step > 0 then
			p.acc = 0
			-- walkers move along their heading
			p.at += Vector3.new(math.sin(p.heading), 0, math.cos(p.heading)) * p.speed * step
			local pivot = CFrame.new(p.at) * CFrame.Angles(0, p.heading, 0)
			PetAnim.update(p.rt, step, p.speed, "move", false, 1, pivot)
			written += #p.rt.out
		end
	end
	table.insert(times, (os.clock() - t0) * 1000)
	grown += math.max(0, gcinfo() - kb0)
	table.insert(parts, written)
end
local heapGrowth = grown / frames

local function stats(xs)
	local s = table.clone(xs)
	table.sort(s)
	local function q(x)
		return s[math.clamp(math.ceil(x * #s), 1, #s)]
	end
	return q(0.5), q(0.95), s[#s]
end

local rigList = {}
for id, ms in rigMs do
	table.insert(rigList, { id = id, ms = ms })
end
table.sort(rigList, function(a, b)
	return a.ms > b.ms
end)
local rm, rp, rx = stats((function()
	local out = {}
	for _, r in rigList do
		table.insert(out, r.ms)
	end
	return out
end)())

print(`pet_anim_probe: {#pets} pets ({PLAYERS}x{FOLLOWERS} followers, {RUNNERS} runners, {EXHIBITS} exhibits), {SECONDS} s at {FPS} FPS`)
local fm, fp, fx = stats(fullN)
local sm, sp, sx = stats(slowN)
print(string.format("  full tier (every frame): median %d, P95 %d, max %d (cap %d)", fm, fp, fx, PetAnim.FULL_MAX))
print(string.format("  slow tier (%.0f Hz): median %d, P95 %d, max %d", 1 / PetAnim.SLOW_DT, sm, sp, sx))
local pm, pp, px = stats(parts)
print(string.format("  parts written per frame (both tiers): median %d, P95 %d, max %d (full tier cap %d)", pm, pp, px, PetAnim.PART_BUDGET))
local tm, tp, tx = stats(times)
print(string.format("  pose maths, Lune CPU ms per frame: median %.3f, P95 %.3f, max %.3f", tm, tp, tx))
print(string.format("  heap growth per frame: %.2f KB (CFrame values; no tables are made per frame)", heapGrowth))
print(string.format("  rig build + fit per species on first sight: median %.1f ms, P95 %.1f ms, max %.1f ms (%s)", rm, rp, rx, rigList[1].id))
