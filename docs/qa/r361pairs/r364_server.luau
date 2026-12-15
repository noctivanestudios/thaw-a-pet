--!nocheck
-- Execute ONCE on the already-muted, solo, unpublished Studio Mock server.
-- Never require this file from a game script. No attributes or remotes are added.
local rs = game:GetService("RunService")
local players = game:GetService("Players")
local world = game:GetService("Workspace")
assert(
	rs:IsStudio() and rs:IsServer() and rs:IsRunning() and game.PlaceId == 0 and game.GameId == 0,
	"scratch server only"
)
assert(world:GetAttribute("LiveDevData") ~= true and #players:GetPlayers() == 1, "solo Mock only")
local owner = players:GetPlayers()[1]
local systems = game:GetService("ServerScriptService").Server.Systems
local catch = require(systems.Catch)
local move = require(systems.Movement)
local logic = require(game:GetService("ReplicatedStorage").Shared.Logic.CatchLogic)
assert(not table.isfrozen(logic) and not table.isfrozen(move), "frozen module")
local api, rows, hooks = {}, {}, {}
local active, problem, conflicts = false, nil, 0
local mounted = false
local current, run, thread, probing
local number = 0
local function xyz(v)
	return { v.X, v.Y, v.Z }
end
local function own()
	return active and current and thread == coroutine.running()
end
local function restore()
	if not mounted then
		return
	end
	mounted = false
	active = false
	current, run, thread, probing = nil, nil, nil, nil
	for _, h in hooks do
		if h.tab[h.name] == h.hook then
			h.tab[h.name] = h.orig
		elseif h.tab[h.name] ~= h.orig then
			conflicts += 1
		end
	end
	if move._R364 == api then
		move._R364 = nil
	end
end
local function guarded(f, ...)
	if not active then
		return
	end
	local ok, why = pcall(f, ...)
	if not ok then
		problem = tostring(why)
		active = false
		current, run, thread, probing = nil, nil, nil, nil
	end
end
function api.read(first, count)
	local page = {}
	first = first or 1
	for i = first, math.min(#rows, first + (count or 10) - 1) do
		table.insert(page, table.clone(rows[i]))
	end
	return { active = active, problem = problem, conflicts = conflicts, total = #rows, rows = page }
end
function api.stop()
	restore()
	return api.read(1, #rows)
end
local function after(tab, name, fn)
	local orig = tab[name]
	assert(type(orig) == "function", name)
	local function hook(...)
		local value = orig(...)
		guarded(fn, value, ...)
		return value
	end
	table.insert(hooks, { tab = tab, name = name, orig = orig, hook = hook })
end

-- record() returns no values. Run this only for the live owner's trail.
local function start(trail, t, pos)
	local found = catch.runFor(owner)
	if not found or found.trail ~= trail then
		return
	end
	assert(#rows < 1000, "capture full")
	if run ~= found then
		number += 1
	end
	run, thread, probing = found, coroutine.running(), nil
	local part = found.part
	current = {
		seq = #rows + 1,
		chase = number,
		sync = world:GetServerTimeNow(),
		tick = t,
		pose = part:GetAttribute("Pose"),
		pet = xyz(pos),
		before = found.ring,
		speed = found.r.speed,
		phase = found.state or part:GetAttribute("State"),
		status = "record",
	}
	table.insert(rows, current)
end
local record = logic.record
assert(type(record) == "function", "record")
table.insert(hooks, {
	tab = logic,
	name = "record",
	orig = record,
	hook = function(...)
		record(...)
		guarded(start, ...)
	end,
})
after(move, "isStunned", function(stunned, p)
	if own() and p == owner and stunned then
		current.status = "stunned"
		current = nil
	end
end)
after(logic, "standing", function(at, checkedAt, ground)
	if own() then
		current.root = xyz(checkedAt)
		current.ground = ground
		current.at = xyz(at)
	end
end)
-- Observe the first accepted current or rewind candidate without another
-- spatial query. The original functions run once with their original arguments.
after(logic, "inRange", function(hit, pet)
	if own() and probing and hit then
		current.match = xyz(pet)
	end
end)
local near = logic.nearOwner
assert(type(near) == "function", "nearOwner")
local function beginNear(trail, radius, rewind)
	if own() and run.trail == trail then
		probing = true
		current.radius = radius
		current.rewind = rewind
	end
end
table.insert(hooks, {
	tab = logic,
	name = "nearOwner",
	orig = near,
	hook = function(pos, trail, now, at, radius, rewind)
		guarded(beginNear, trail, radius, rewind)
		local value = near(pos, trail, now, at, radius, rewind)
		probing = nil
		return value
	end,
})
after(logic, "stepRing", function(value, _, flag, _, dt, rate, paused)
	if own() then
		current.status = "step"
		current.flag = flag
		current.dt = dt
		current.rate = rate
		current.paused = paused
		current.after = value
	end
end)
after(logic, "refreezeStep", function(_, clocks, valid, nearNow, vanished, _, dt)
	if not own() or clocks ~= run then
		return
	end
	local row = current
	current = nil
	row.status = "decision"
	row.phase = run.state
	row.valid = valid
	row.near = nearNow
	row.radius = run.world.reach
	row.vanished = vanished
	row.dt = dt
	row.stepped = row.flag ~= nil
	row.flag = row.flag == true
	row.after = run.ring
	row.out = run.outFor
	row.giveUp = run.giveUpFor
	row.far = run.farFor
	local char = owner.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	row.alive = hum ~= nil and hum.Health > 0
end)

assert(move._R364 == nil, "already installed")
move._R364 = api
mounted = true
local ok, why = pcall(function()
	for _, h in hooks do
		assert(h.tab[h.name] == h.orig, h.name)
		h.tab[h.name] = h.hook
	end
	active = true
	task.delay(240, restore)
end)
if not ok then
	restore()
	error(why)
end
return api.read()
