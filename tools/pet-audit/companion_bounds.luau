--!strict
-- Offline ANM-01 / FOL-07. Run from the root with lune run tools/pet-audit/companion_bounds.luau.
-- Test configuration bounds even for species with a narrower natural drop table.
-- --wake isolates temporal warnings. --repro repeats affected species with
-- and without the controller's 10/s exponential speed smoothing on wake.
local mode = require("@lune/process").args[1]
local repro = mode == "--repro"
local wakeOnly = mode == "--wake"
assert(mode == nil or repro or wakeOnly, "unknown option")
local selected = { dambuilder = true, dusty_mole = true, eclipse_owlbear = true }
local env = require("../sim/lune_env")
local roblox = require("@lune/roblox")
for _, k in
	{
		"Instance",
		"Enum",
		"ColorSequence",
		"ColorSequenceKeypoint",
		"NumberSequence",
		"NumberSequenceKeypoint",
		"NumberRange",
	}
do
	env.globals[k] = roblox[k]
end
local shared = env.game:GetService("ReplicatedStorage").Shared
local audit = env.require(env.game:GetService("ServerStorage").Tests.PetAnimAudit)
local pets = env.require(shared.Config.Pets)
local logic = env.require(shared.Logic.PetLogic)
local rest = env.require(shared.Logic.FollowRest)
local catch = env.require(shared.Logic.CatchLogic)
local economy = env.require(shared.Config.EconomyData)
local classes = env.require(shared.Config.IceClasses)
local maxRoll = classes.list[#classes.list].size[2]
local boots = economy.boots
local walk = boots.walkSpeed + boots.maxLevel * boots.speedStep
local catchup = walk + logic.FOLLOW_CATCHUP
local dash = catch.dashSpeed(catch.speedCap(economy.zones[#economy.zones].gear), catch.TRICK_OVER, 0)
local sleepAt = rest.new(audit.SEED).sleepAt
local counts, failures, maxima = {}, {}, {}
local runs, frames, failed, parts = 0, 0, 0, 0
local function check(pet, hz, state)
	if wakeOnly and state.id ~= "sleep" then
		return
	end
	local r = audit.run(pet, state, hz, { shapes = false, geometry = not wakeOnly })
	runs += 1
	frames += r.frames
	local problems = audit.defects(r)
	if repro and state.id == "sleep" and r.pops > 0 then
		-- Replay the same clocks from alert. Keep the original finding in
		-- the matrix even when this independent control also flags the step.
		local alert = table.clone(state)
		alert.restAge = 0
		local control = audit.run(pet, alert, hz, { shapes = false, geometry = false })
		print("alert control", pet.sp.id, hz, control.popPart, control.popAt, control.pop)
	end
	if #problems > 0 then
		failed += 1
	end
	for _, issue in problems do
		local roll = state.scale / logic.worldScale(pet.sp.id, 1)
		if state.id == "catchup" then
			roll = state.scale / logic.followScale(pet.sp.id, 1)
		end
		print("finding", pet.sp.id, hz, state.id, roll, state.scale, issue.code, issue.value, issue.where)
		local key = state.id .. "/" .. issue.code
		failures[key] = (failures[key] or 0) + 1
		if not maxima[key] or maxima[key].value < issue.value then
			maxima[key] =
				{ value = issue.value, species = pet.sp.id, hz = hz, scale = state.scale, where = issue.where }
		end
	end
end
for _, sp in pets.list do
	if repro and not selected[sp.id] then
		continue
	end
	local pet = audit.pet(sp)
	local family = pet.family
	counts[family] = (counts[family] or 0) + 1
	parts += #pet.rest0
	local minRoll = classes.byId[pets.sizeClassById[sp.sizeClass].minBlock].size[1]
	for _, roll in { minRoll, maxRoll } do
		local world = logic.worldScale(sp.id, roll)
		local moving = logic.followScale(sp.id, roll)
		for _, hz in { 10, 30 } do
			check(pet, hz, {
				id = "sleep",
				ctx = "follower",
				scale = world,
				from = 0,
				restAge = sleepAt - 3.3,
				segments = { { secs = 5.6, speed = 0 }, { secs = 1, speed = 16 } },
			})
			if repro then
				local segments = { { secs = 5.6, speed = 0 } }
				for index = 1, hz do
					table.insert(segments, { secs = 1 / hz, speed = 16 * (1 - math.exp(-10 * index / hz)) })
				end
				check(pet, hz, {
					id = "smoothed",
					ctx = "follower",
					scale = world,
					from = 0,
					restAge = sleepAt - 3.3,
					segments = segments,
				})
				continue
			end
			check(pet, hz, {
				id = "catchup",
				ctx = "follower",
				scale = moving,
				from = 0,
				segments = {
					{ secs = 1, speed = walk },
					{ secs = 1, speed = catchup },
				},
			})
			check(pet, hz, {
				id = "dash",
				ctx = "runner",
				scale = world,
				from = 0,
				segments = {
					{ secs = 1, speed = 25 },
					{ secs = 1.2, speed = dash },
				},
			})
		end
	end
end
print("species", if repro then 3 else #pets.list, "parts", parts, "walk", walk, "catchup", catchup, "dash", dash)
print("families", counts)
print("runs", runs, "frames", frames, "failed runs", failed)
local keys = {}
for key in failures do
	table.insert(keys, key)
end
table.sort(keys)
for _, key in keys do
	local p = maxima[key]
	print(
		string.format(
			"%s %d worst %.6f %s %dHz scale %.6f %s",
			key,
			failures[key],
			p.value,
			p.species,
			p.hz,
			p.scale,
			p.where
		)
	)
end
if repro then
	assert(runs == 24 and frames == 3168, "incomplete reproduction")
else
	assert(
		#pets.list == 156
			and runs == (if wakeOnly then 624 else 1872)
			and frames == (if wakeOnly then 82368 else 134784),
		"incomplete motion matrix"
	)
end
assert(failed == 0, "motion matrix exceeded audit thresholds")
