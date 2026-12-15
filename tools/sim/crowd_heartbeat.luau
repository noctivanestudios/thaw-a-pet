--!strict
-- lune run tools/sim/crowd_heartbeat.luau [--cadence-matrix]
-- Drive both real Heartbeats and the Exhibit RenderStepped hook. Local UI,
-- streams, instances and signals are doubles. No Studio or real particles.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local r = require("@lune/roblox")
local env = require("./lune_env")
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
	env.globals[k] = r[k]
end
local rs = env.game:GetService("ReplicatedStorage")
local shared = rs.Shared
local exhibit = env.require(shared.Logic.ExhibitLogic)
local crowd = env.require(shared.Logic.CrowdBudget)
local cf, v = r.CFrame, r.Vector3
local camera = { CFrame = cf.new(70, 8, 110), ViewportSize = r.Vector2.new(1280, 720), FieldOfView = 70 }
local matrix = table.find(require("@lune/process").args, "--cadence-matrix") ~= nil
local workStep, workClock = 0, 0
local low, plate, now = false, false, 0
local heartbeat, render, emitters = {}, {}, {}
local exhibits, turns = {}, {}
local records = {}
local pivots, rear, changed, live, peak = 0, 0, 0, 0, 0
local function noop() end
local function signal(target)
	return {
		Connect = function(_, cb)
			table.insert(target, cb)
		end,
	}
end
local players = {}
local services = {
	Players = {
		LocalPlayer = {},
		GetPlayers = function()
			return players
		end,
	},
	Workspace = { CurrentCamera = camera },
	GuiService = { ReducedMotionEnabled = false },
	RunService = { Heartbeat = signal(heartbeat), RenderStepped = signal(render) },
	ReplicatedStorage = rs,
}
local function object()
	return {
		Destroy = function(self)
			self.Parent = nil
		end,
	}
end
local function instance(class)
	local inst = object()
	if class == "ParticleEmitter" then
		inst.Clear = function(self)
			self.clears = (self.clears or 0) + 1
		end
		table.insert(emitters, inst)
	end
	return inst
end
local function newModel()
	local m = {
		PrimaryPart = {
			Size = v.one,
			IsA = function(_, k)
				return k == "BasePart"
			end,
		},
		GetDescendants = function()
			return {}
		end,
		GetAttribute = noop,
		GetScale = function()
			return 1
		end,
		GetBoundingBox = function(self)
			return self.pose, v.one
		end,
		GetPivot = function(self)
			return self.pose
		end,
	}
	records[m] = { slot = { tier = 2 }, stagger = 0, world = true, rt = {} }
	m.PrimaryPart.Parent = m
	function m:PivotTo(p)
		if self.pose then
			pivots += 1
			turns[self] = (turns[self] or 0) + 1
			if camera.CFrame:PointToObjectSpace(p.Position).Z > 5 then
				rear += 1
			end
			if self.pose.LookVector ~= p.LookVector then
				changed += 1
			end
		end
		self.pose = p
	end
	function m:Destroy()
		records[self] = nil
		exhibits[self] = nil
		live -= 1
		self.Parent = nil
	end
	return m
end
local rest = env.require(shared.Logic.FollowRest)
local parent = {
	FollowerController = {
		companion = function()
			return rest.new(0.33)
		end,
	},
	Parent = { UI = { SparkBadge = {
		setLow = function(on)
			plate = on
		end,
	} } },
	SettingsController = {
		shown = function(k)
			return k == "lowFx" and low
		end,
	},
	InputController = { on = noop },
}
local stubs = {
	[shared.Net] = {
		event = function()
			return { OnClientEvent = { Connect = noop } }
		end,
	},
	[shared.Theme] = { world = {}, palette = {}, font = {} },
	[shared.Config.UiText] = { exhibit = {} },
	[shared.PetDisplay] = {
		model = function()
			live += 1
			peak = math.max(peak, live)
			local model = newModel()
			exhibits[model] = true
			return model
		end,
	},
}
local function load(name)
	local path = "src/client/Controllers/" .. name .. ".luau"
	local src = fs.readFile(path)
	if name == "ExhibitController" then
		local n
		src, n = src:gsub(
			"return ExhibitController%s*$",
			[[
   folder={}
   baseParts=function() return {FindFirstChild=function(self) return self end} end
   buildBoard=function(view) view.board=object() end
   anchorPart,studsBoard,textLabel=object,object,object
   petTagText,updateFocus,updateBoard,placeLabels=noop,noop,noop,noop
   return ExhibitController
  ]]
		)
		assert(n == 1, "controller export moved")
	elseif name == "PetAnimController" then
		-- Feed the real tier accessor without constructing 125 rigs in this fixture.
		-- crowd_cost independently exercises the same accessor after full preparation.
		local n
		src, n = src:gsub("return PetAnimController%s*$", "PetAnimController.records=recs return PetAnimController")
		assert(n == 1, "animator export moved")
	end
	local globals = table.clone(env.globals)
	globals.game = {
		GetService = function(_, k)
			return services[k]
		end,
	}
	globals.script = { Parent = parent }
	globals.require = function(m)
		return if m and m._file then stubs[m] or env.require(m) else m
	end
	globals.UDim2 = r.UDim2
	globals.Enum = r.Enum
	globals.debug = { profilebegin = noop, profileend = noop }
	globals.warn = error
	globals.os = {
		clock = function()
			if name == "PetAnimController" and workStep > 0 then
				workClock += workStep
				return workClock
			end
			return now
		end,
	}
	globals.object = object
	globals.Instance = { new = instance }
	globals.noop = noop
	for _, k in
		{ "Vector2", "Vector3", "CFrame", "NumberRange", "NumberSequence", "NumberSequenceKeypoint", "ColorSequence" }
	do
		globals[k] = r[k]
	end
	return luau.load(src, { debugName = path, environment = globals })()
end
local glint = load("GlintController")
parent.GlintController = glint
local animator = load("PetAnimController")
parent.PetAnimController = animator
records = animator.records
local pens = load("ExhibitController")
local show, pets = {}, {}
for i = 1, 14 do
	local key = tostring(i)
	show[key] = key
	pets[key] = { sp = "reedling", sz = 1, va = "normal", stars = 1, sk = 8 + i % 2 }
end
for i = 1, 16 do
	players[i] = {
		BaseIndex = i,
		UserId = i,
		Exhibit = exhibit.encodeShow(show, pets, 14),
		ExhibitSlots = 14,
		ExhibitBought = 6,
		GetAttribute = function(self, key)
			return self[key]
		end,
		GetAttributeChangedSignal = function()
			return { Connect = object }
		end,
	}
end
-- Simulate the rig clock only in the isolated fixture. Pair the real
-- controllers below with their production binding.
local bind = animator.bindExhibits
animator.bindExhibits = function(cb)
	bind(cb)
	local clock = 0
	table.insert(render, function(dt)
		cb(dt, clock, clock + dt)
		clock += dt
	end)
end
pens.start({})
animator.bindExhibits = bind
glint.start({})
assert(#heartbeat == 2 and #render == 1, "scheduler missing")
-- 5 own and 75 remote candidates, pre-ranked. The follower view itself is
-- covered in capacity_check. Silhouettes never register with GlintController.
local followers = {}
for i = 1, 80 do
	local m = newModel()
	m.pose = cf.new(70, 4, 95 - i * 0.4)
	followers[i] = m
	glint.add(m, 8 + i % 2)
end
local function settings(on)
	low = on
	local full = 0
	for i, m in followers do
		m.Parent = if i <= 5 or crowd.followerLod(i - 5, on) == "full" then services.Workspace else nil
		if m.Parent then
			full += 1
		end
	end
	assert(full == (if low then 15 else 25), "wrong follower population")
end
local function frame(n, seconds)
	local dt = seconds or 1 / 30
	for _ = 1, n do
		now += dt
		for _, cb in heartbeat do
			cb(dt)
		end
		for _, cb in render do
			cb(dt)
		end
		assert(live <= 84, "pen count exceeded after callback")
	end
end
local function enabled(attachedOnly)
	local count = 0
	for _, e in emitters do
		if e.Enabled and e.Parent.Parent and (not attachedOnly or e.Parent.Parent.Parent.Parent) then
			count += 1
		end
	end
	return count
end
local function assertPens()
	local built, drawn = 0, 0
	for _, owner in players do
		local b = pens.debugState(owner)
		if b.built then
			built += 1
			for _, slot in b.slots do
				assert(slot.present and slot.model, "missing slot")
				drawn += 1
			end
		end
	end
	assert(built == 6 and drawn == 84 and live == drawn, `built={built} drawn={drawn} live={live}`)
end
settings(false)
frame(8)
assertPens()
assert(enabled() == 20 and glint.count() == 20, "glints did not saturate")
settings(true)
local lag = 0
local attached = 0
for _ = 1, 8 do
	frame(1)
	if enabled() > 0 then
		lag += 1
		attached = math.max(attached, enabled(true))
	end
end
print("Low at 30 Hz, frames still enabled", lag, "peak attached", attached, "then", enabled())
assert(plate and enabled() == 0 and glint.count() == 0, "Low failed to clear at tick")
for _, e in emitters do
	assert(e.clears and e.clears >= 1, "particles not cleared")
end
settings(false)
frame(8)
assert(not plate and enabled() == 20, "glints did not resume")
-- Observe emitter state after CurrentCamera goes nil, including detached followers.
services.Workspace.CurrentCamera = nil
settings(true)
frame(32)
local stranded = enabled()
print("Low after 32 camera-less frames", stranded, "attached", enabled(true), "plateLow", plate)
services.Workspace.CurrentCamera = camera
frame(16)
assertPens()
assert(plate and enabled() == 0, "camera return did not clear")
local outside = 0
for _, mode in { "normal", "low", "reduced" } do
	settings(mode == "low")
	services.GuiService.ReducedMotionEnabled = mode == "reduced"
	frame(8)
	pivots, rear, changed = 0, 0, 0
	frame(30)
	print(mode, "glints", enabled(), "exhibit pivots/s", pivots, "behind camera", rear, "changed yaw", changed)
	assert(enabled() == (if low then 0 else 20), "stable glint cap")
	outside += rear
	assert(pivots <= 360 and rear == pivots, "unexpected exhibit work")
end
-- Turn to face these same pets and guard against a fix that simply removes turning.
settings(false)
services.GuiService.ReducedMotionEnabled = false
camera.CFrame = cf.new(70, 8, 110) * cf.Angles(0, math.pi, 0)
frame(8)
pivots, rear, changed = 0, 0, 0
frame(30)
print("facing exhibits", pivots, "behind camera", rear, "changed yaw", changed)
assert(pivots > 0 and pivots <= 360 and changed > 0 and rear == 0, "no visible exhibit animation")
-- Exercise both the immediate RenderStepped guard and the next ranking.
local forward = camera.CFrame
for _, mode in { "reverse", "cameraLost", "low", "reduced" } do
	if mode == "reverse" then
		camera.CFrame = cf.new(70, 8, 110)
	elseif mode == "cameraLost" then
		services.Workspace.CurrentCamera = nil
	elseif mode == "low" then
		settings(true)
	else
		services.GuiService.ReducedMotionEnabled = true
	end
	pivots, rear, changed = 0, 0, 0
	frame(1)
	assert(pivots == 0, `{mode}: cached pivots escaped immediate suppression`)
	local expected = if mode == "cameraLost" or mode == "low" then 0 else 20
	assert(enabled() == expected and glint.count() == expected, `{mode}: wrong glint count after one callback`)
	frame(8)
	assert(pivots == 0, `{mode}: unneeded pivots after rerank`)
	camera.CFrame = forward
	services.Workspace.CurrentCamera = camera
	services.GuiService.ReducedMotionEnabled = false
	settings(false)
	frame(1)
	assert(enabled() == 20 and not plate, `{mode}: glint recovery delayed`)
	frame(7)
	assertPens()
	assert(pivots > 0 and changed > 0 and rear == 0, `{mode}: visible turns did not recover within one ranking`)
	print(mode, "immediate suppression, glints recovered first frame, animation resumed by frame 8")
end
-- Compare independent yaw scheduling against the real ranker. Use the
-- largest per-pet part budget so any smaller rig would also fit. Synthetic
-- follower coordinates represent the normal limit of five groups of five.
local anim = env.require(shared.Logic.PetAnim)
local visibility = env.require(shared.Logic.PetVisibility)
local view = visibility.new()
visibility.refresh(view, camera.CFrame, 1280, 720, 70)
local slots = {}
local function rankSlot(model)
	local visible, dist = visibility.test(view, model.pose.Position + v.new(0, 1.5, 0), 2, 120)
	table.insert(slots, { model = model, dist = dist, visible = visible, parts = 40, tier = 0 })
end
for i = 1, 25 do
	local m = followers[i]
	m.pose = cf.new(64 + 3 * ((i - 1) % 5), 4, 122 + 3 * math.floor((i - 1) / 5))
	rankSlot(m)
end
for model in exhibits do
	rankSlot(model)
end
local full = anim.rank(slots)
for _, slot in slots do
	records[slot.model].slot = slot
end
table.clear(turns)
frame(30)
local extra, slowTurning, yaw = 0, 0, 0
for _, slot in slots do
	local steps = turns[slot.model] or 0
	if slot.tier == 1 and steps > 0 then
		slowTurning += 1
		yaw += steps
		if steps > 10 then
			extra += 1
		end
	end
end
print("full-rate poses", full, "additional 30 Hz yaw on slow slots", extra, "union", full + extra)
assert(full == 24, "full-rate fixture did not saturate")
print("turning slow slots", slowTurning, "total pivots", yaw)
assert(full + extra <= 24, `{full} full-rate poses plus {extra} slow slots turning over 10 Hz`)
assert(slowTurning == 12 and yaw == 120, "slow turns should continue at 10 Hz")
for m in exhibits do
	records[m] = nil
end
pivots = 0
frame(30)
assert(pivots == 0 and animator.tier({}) == 0, "untracked models animated")
for m in exhibits do
	records[m] = { slot = { tier = 0 }, stagger = 0, world = true, rt = {} }
end
frame(30)
assert(pivots == 0, "tier zero animated")
for m in exhibits do
	records[m].slot.tier = 2
end
frame(30)
assert(pivots == 360, "near turns did not return")
print("untracked 0, tier 0 held, tier 2 resumed 360 pivots/s")
for i = 1, 16 do
	camera.CFrame = cf.new(if i % 2 == 0 then 70 else -70, 8, 110)
	frame(8)
	assertPens()
end
print("16 swaps, models after each callback", live, "peak concurrently allocated within sync", peak)
assert(peak == 84, "pens allocated before stale models retired")
assert(lag == 0 and stranded == 0 and outside == 0, `Low lag={lag} stranded={stranded} offscreen={outside}`)
-- Paired callbacks. Replace the supplied tier records with actual PetBuilder
-- rigs, picked up via Workspace folders. Use the deterministic fixture clock
-- so all rigs finish on the first render. Timing is measured in crowd_cost.
table.clear(records)
local builder = env.require(shared.PetBuilder)
local look = env.require(shared.Logic.PetLook)
local none = { Connect = object }
local folders = { Followers = {}, Exhibits = {}, Runners = {} }
local owners, writes = {}, {}
local function prepare(model, folder, context)
	local id = "reedling"
	local source = builder.build(id, "normal", { scale = look.scaleFor(context, id, 1, 1) })
	local body = assert(source:FindFirstChild("Body"), "missing body")
	model.PrimaryPart = body
	model.Destroying, model.AncestryChanged, model.ChildRemoved = none, none, none
	model.GetChildren = function()
		return source:GetChildren()
	end
	model.GetFullName = function()
		return context .. tostring(model.pose.Position)
	end
	model.GetAttribute = function(_, key)
		return source:GetAttribute(key)
	end
	model.SetAttribute = function(_, key, value)
		source:SetAttribute(key, value)
	end
	model.IsA = function(_, key)
		return key == "Model"
	end
	owners[body] = model
	table.insert(folder, model)
end
for m in exhibits do
	prepare(m, folders.Exhibits, "exhibit")
end
for i = 1, 25 do
	prepare(followers[i], folders.Followers, "follower")
end
services.Players.LocalPlayer.WaitForChild = function()
	return { DescendantAdded = none }
end
services.RunService.IsStudio = function()
	return false
end
local added = {}
services.Workspace.FindFirstChild = function(_, name)
	return {
		DescendantAdded = if name == "Exhibits" then signal(added) else none,
		GetDescendants = function()
			return if matrix and name == "Exhibits" then {} else folders[name]
		end,
	}
end
services.Workspace.BulkMoveTo = function(_, parts)
	for _, part in parts do
		local m = owners[part]
		if m then
			writes[m] = (writes[m] or 0) + 1
		end
	end
end
camera.CFrame = forward
table.clear(render)
animator.start({})
assert(#render == 1, "missing paired render callback")
if matrix then
	table.clear(turns)
	frame(16)
	assert(next(turns) == nil and animator.budget().pets == 25, "unregistered rigs moved")
	-- Force yields in real preparation via the callback's clock budget. No device time is inferred.
	assert(#added == 1, "exhibit listener disconnected")
	workStep = 0.00015
	for _, m in folders.Exhibits do
		added[1](m)
	end
	local callbacks = 0
	local first
	repeat
		table.clear(turns)
		frame(1)
		callbacks += 1
		for m in turns do
			assert(records[m].rt and animator.tier(m) > 0, "pending rig received a yaw write")
			first = first or callbacks
		end
		assert(callbacks < 2000, "fixture did not finish preparing late arrivals")
	until not animator.budget().families.pending
	assert(callbacks > 1, "late fixture skipped rig yielding")
	print("late arrivals", #folders.Exhibits, "preparation callbacks", callbacks, "first yaw", first)
	workStep = 0
end
frame(16)
local function paired(expected)
	table.clear(turns)
	table.clear(writes)
	local touched, previous = {}, {}
	for _ = 1, 30 do
		frame(1)
		for _, m in owners do
			local changes = (writes[m] or 0) + (turns[m] or 0)
			if changes > (previous[m] or 0) then
				touched[m] = (touched[m] or 0) + 1
			end
			previous[m] = changes
		end
	end
	local b = animator.budget()
	assert(b.pets == 109 and not b.families.pending, "pet models failed to register or prepare")
	local moving, split, peakTouched = 0, 0, 0
	local union = 0
	for _, m in owners do
		local n = turns[m] or 0
		local w = writes[m] or 0
		if n > 0 then
			moving += 1
			peakTouched = math.max(peakTouched, touched[m])
			if touched[m] > expected then
				split += 1
			end
			assert(n == expected and w == expected, `expected {expected} yaw and pose calls, got {n} and {w}`)
		end
		if touched[m] == 30 then
			union += 1
		end
	end
	print(
		"paired after rig preparation",
		b.pets,
		"full",
		b.full,
		"tier union",
		union,
		"turning",
		moving,
		"turns per model",
		expected,
		"different pose and yaw frames",
		split,
		"max frames with either",
		peakTouched
	)
	assert(peakTouched <= expected, `{peakTouched} distinct change frames, expected {expected}`)
	assert(union == b.full and union <= 24 and moving == 12, "joint animation budget or visible motion failed")
end
paired(10)
for _, m in folders.Followers do
	m.pose = cf.new(70, 4, 65)
end
frame(16)
paired(30)
if table.find(require("@lune/process").args, "--distance-crossing") then
	local unpaired, checked = 0, 0
	for _ = 1, 24 do
		camera.CFrame = forward
		table.clear(turns)
		frame(9)
		local target
		for model in turns do
			if animator.tier(model) == 2 then
				target = model
				break
			end
		end
		assert(target, "missing near candidate")
		local rt = records[target].rt
		local center = target.pose.Position + target.pose.UpVector * (rt.rig.height * rt.h0 * 0.5)
		local ray = (center - forward.Position).Unit
		camera.CFrame = cf.new(center - ray * 60.5) * cf.Angles(0, math.pi, 0)
		table.clear(writes)
		table.clear(turns)
		-- A camera sample between the 0.25 s exhibit selections.
		frame(1)
		assert(animator.tier(target) == 1, "incorrect crossing tier")
		if turns[target] then
			checked += 1
			if not writes[target] then
				unpaired += 1
			end
		end
	end
	print("60.5 crossing", checked, "yaw", unpaired, "unpaired")
	assert(unpaired == 0, `{unpaired} of 24 boundary crossings turned without posing`)
	camera.CFrame = forward
end
if not matrix then
	return
end
-- Count individual callbacks where the model moved. At 10 Hz even a slow
-- rig updates on each callback, so the 24-pet cap is a tier count there.
local function measure(hz, seq, label)
	local step = seq[1]
	local function window(crowded)
		for i, m in folders.Followers do
			m.pose = if crowded
				then cf.new(64 + 3 * ((i - 1) % 5), 4, 122 + 3 * math.floor((i - 1) / 5))
				else cf.new(70, 4, 65)
		end
		frame(math.ceil(0.5 / step), step)
		local totals, last = {}, {}
		local worst, t = 0, 0
		for i = 1, hz do
			local dt = seq[1 + (i - 1) % #seq]
			t += dt
			table.clear(turns)
			table.clear(writes)
			frame(1, dt)
			local active = 0
			for m, n in turns do
				active += 1
				assert(n == 1 and writes[m] == 1, `{label}: plinth moved outside a pose frame`)
				assert(animator.tier(m) == (if crowded then 1 else 2), `{label}: unexpected turning tier`)
				totals[m] = (totals[m] or 0) + 1
				if last[m] then
					worst = math.max(worst, t - last[m])
				end
				last[m] = t
			end
			assert(active <= 12, `{label}: more than twelve turns`)
		end
		local b = animator.budget()
		assert(math.abs(t - 1) < 1e-6 and b.full <= 24 and b.pets == 109, `{label}: wrong interval or population`)
		local n, min, max = 0, math.huge, 0
		for _, total in totals do
			n += 1
			min = math.min(min, total)
			max = math.max(max, total)
		end
		assert(n == 12, `{label}: a visible slot failed to animate`)
		if crowded then
			assert(min == 10 and max == 10 and b.full == 24, `{label}: slow-tier cadence drifted`)
		else
			assert(min == max and min > 0 and max <= math.min(hz, 30), `{label}: fast-tier cap`)
		end
		return min, worst * 1000
	end
	local slowCount, slowGap = window(true)
	local nearCount, nearGap = window(false)
	print(
		string.format(
			"%s slow=%d near=%d max gap(ms) slow=%.2f near=%.2f",
			label,
			slowCount,
			nearCount,
			slowGap,
			nearGap
		)
	)
	assert(nearCount == math.min(hz, 30), `{label}: {nearCount} full turns under target`)
	if #seq == 1 then
		local latencies = {}
		for _, mode in { "hidden", "low", "reduced" } do
			if mode == "hidden" then
				camera.CFrame = cf.new(70, 8, 110) * cf.Angles(math.pi / 2, 0, 0)
			elseif mode == "low" then
				settings(true)
			else
				services.GuiService.ReducedMotionEnabled = true
			end
			table.clear(turns)
			table.clear(writes)
			frame(math.ceil(hz * 0.4), step)
			assert(next(turns) == nil, `{label} {mode}: stale turns`)
			if mode == "hidden" then
				assert(next(writes) == nil, `{label}: hidden poses`)
			else
				assert(next(writes) and animator.budget().low, `{label} {mode}: minimal body animation stopped`)
			end
			camera.CFrame = forward
			settings(false)
			services.GuiService.ReducedMotionEnabled = false
			local delay = 0
			repeat
				frame(1, step)
				delay += 1
				assert(delay <= math.ceil(0.45 * hz), `{label} {mode}: no recovery`)
			until next(turns)
			table.insert(latencies, math.floor(delay * step * 1000 + 0.5))
			frame(math.ceil(hz * 0.35), step)
		end
		print(label, "re-entry ms (hidden/Low/reduced)", table.concat(latencies, "/"))
	end
end
for _, hz in { 10, 30, 60, 120 } do
	measure(hz, { 1 / hz }, tostring(hz))
end
measure(30, { 1 / 30 - 0.001, 1 / 30 + 0.001 }, "30 jitter")
measure(60, { 0.015, 0.016, 0.019 }, "60 jitter")
measure(31, { 1 / 31 }, "31")
measure(61, { 1 / 61 }, "61")
