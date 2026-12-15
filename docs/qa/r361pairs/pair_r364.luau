--!nocheck
-- Match the full replicated Pose within each R364 trial. Recompute standing,
-- all rewind candidates, fill and clocks from the raw traces, without Studio.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local args = require("@lune/process").args
local V = require("@lune/roblox").Vector3
local env = require("../../../tools/sim/lune_env")
local C = env.require(env.services.ReplicatedStorage.Shared.Logic.CatchLogic)
local dir = args[1] or "docs/qa/release-364"
local function vec(a)
	return V.new(a[1], a[2], a[3])
end
local function flat(a, b)
	return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
end
local function close(a, b)
	return math.abs(a - b) < 1e-5
end
local totals = {}
local lags = {}
local checked = {}
local rays
local function add(name, n)
	totals[name] = (totals[name] or 0) + (n or 1)
end
local function trial(data)
	local key = data.trial.key
	local trail, byPose, miss = {}, {}, {}
	local clock = { outFor = 0, giveUpFor = 0, farFor = 0 }
	local n, accepted, rewound, paused = 0, 0, 0, 0
	local eligible, visible, flags, paired = 0, 0, 0, 0
	local peak, rolling = 0, 0
	local path = {}
	local prev
	local serverStart, clientStart
	local function window()
		-- For a piecewise-linear distance history the extrema occur when
		-- either end of a one-second window is a sample time.
		local function distance(t)
			for i = 2, #path do
				local a, b = path[i - 1], path[i]
				if t <= b.t then
					return a.s + (t - a.t) / (b.t - a.t) * (b.s - a.s)
				end
			end
			return path[#path].s
		end
		for _, pt in path do
			if pt.t - 1 >= path[1].t then
				rolling = math.max(rolling, pt.s - distance(pt.t - 1))
			end
			if pt.t + 1 <= path[#path].t then
				rolling = math.max(rolling, distance(pt.t + 1) - pt.s)
			end
		end
		table.clear(path)
	end
	for _, z in data.server do
		local p = vec(z.pet)
		C.record(trail, z.tick, p)
		if z.status ~= "decision" then
			assert(z.phase == "breakout", key .. " unhandled nondecision")
			prev = z
			continue
		end
		local id = key .. " " .. z.seq
		assert(z.valid and z.alive and z.stepped, id .. " missing ordinary decision")
		assert(not byPose[z.pose], id .. " duplicate Pose")
		byPose[z.pose] = z
		checked["s" .. z.seq] = z
		local root = vec(z.root)
		local at = C.standing(root, z.ground)
		assert((at - vec(z.at)).Magnitude < 0.0001, id .. " standing")
		assert(z.rewind >= 0.25 and z.rewind <= 0.6, id .. " rewind")
		local near = C.nearOwner(p, trail, z.tick, at, z.radius, z.rewind)
		assert(near == z.near and z.flag == near, id .. " near")
		if C.inRange(p, at, 0.8 * z.radius) then
			serverStart = serverStart or z.tick
			if z.tick - serverStart > 0.2 then
				add("serverDwell")
				assert(z.flag, id .. " eligible actual runner rejected")
			end
		else
			serverStart = nil
		end
		assert(z.vanished == z.paused, id .. " pause")
		assert(close(z.rate, data.trial.s.rate), id .. " rate")
		local fill = C.stepRing(z.before, near, clock.outFor, z.dt, z.rate, z.vanished)
		assert(close(z.after, fill), id .. " fill")
		C.refreezeStep(clock, z.valid, near, z.vanished, flat(root, p), z.dt, 1)
		assert(
			close(z.out, clock.outFor) and close(z.giveUp, clock.giveUpFor) and close(z.far, clock.farFor),
			id .. " clocks"
		)
		if prev.after then
			assert(close(z.before, prev.after), id .. " discontinuity")
		end
		if near then
			accepted += 1
			assert(z.match and C.inRange(vec(z.match), at, z.radius), id .. " match")
			if not C.inRange(p, at, z.radius) then
				rewound += 1
			end
		end
		if z.vanished then
			paused += 1
		end
		if z.phase == "dig" or prev.phase == "dig" then
			window()
		else
			local d = flat(p, vec(prev.pet))
			peak = math.max(peak, d / z.dt)
			if #path == 0 then
				table.insert(path, { t = prev.tick, s = 0 })
			end
			table.insert(path, { t = z.tick, s = path[#path].s + d })
		end
		n += 1
		prev = z
	end
	window()
	local w = {
		maxSpeed = C.speedCap(data.trial.gear.gear),
		ownerWalk = data.trial.gear.speed,
		speedMult = data.trial.s.speedMult,
	}
	local cap = C.walkOf(w, data.trial.s.archetype) + C.TRICK_OVER
	assert(rolling <= cap + 0.001, key .. " one-second travel")
	assert(peak <= cap + 0.001, key .. " horizontal step displacement")
	assert(data.trial.s.count == data.trial.gear.n + 1 and prev.after == 1, key .. " final grant")
	for _, o in data.client do
		if o.phase == "breakout" then
			continue
		end
		local z = assert(byPose[o.pose], key .. " unmatched client pose")
		local id = key .. " " .. z.seq
		assert(
			z.phase == o.phase and z.flag == o.flag and math.floor(z.after * 100) / 100 == o.ring,
			id .. " presentation"
		)
		local dist = flat(vec(o.root), vec(o.pivot or o.part))
		if not o.pivot then
			add("fallback")
		end
		assert(close(dist, o.dist), id .. " client distance")
		local lag = 1000 * (o.sync - z.sync)
		table.insert(lags, lag)
		paired += 1
		z.seen = true
		local shown = o.pivot and o.onScreen and not o.hidden and o.ltmMax >= 0 and o.ltmMax < 1
		-- The local floor isn't recorded. Count a separate conservative
		-- subset without lowering the local root to an assumed floor.
		if shown and C.inRange(vec(o.pivot), vec(o.root), 0.8 * o.radius) then
			clientStart = clientStart or o.sync
			if o.sync - clientStart > 0.2 then
				add("rawLocalDwell")
				if not o.flag then
					add("rawLocalOff")
				end
			end
		else
			clientStart = nil
		end
		if dist > 0.8 * o.radius or o.hold <= 0.2 then
			continue
		end
		eligible += 1
		if shown then
			visible += 1
		end
		if o.phase == "dig" then
			add("digFrames")
		end
		if o.flag then
			continue
		end
		flags += 1
		local a = miss[z.seq]
		if not a then
			a = {
				z = z,
				frames = 0,
				lo = math.huge,
				hi = 0,
				minY = math.huge,
				maxY = -math.huge,
				first = o.age,
				shown = 0,
				grounded = 0,
			}
			miss[z.seq] = a
		end
		local dy = math.abs(z.at[2] - o.pivot[2])
		a.minY = math.min(a.minY, dy)
		a.maxY = math.max(a.maxY, dy)
		a.lo = math.min(a.lo, dist)
		a.hi = math.max(a.hi, dist)
		a.last = o.age
		a.frames += 1
		if shown then
			a.shown += 1
		end
		if not o.jumping then
			a.grounded += 1
		end
		if dy > C.HEIGHT_TOL then
			add("high")
		end
	end
	for _, z in data.server do
		if z.status == "decision" and not z.seen then
			assert(z.after == 1, key .. " nonterminal decision never observed")
			add("terminal")
		end
		local a = miss[z.seq]
		if not a then
			continue
		end
		add("negativeDecisions")
		add("late", a.grounded)
		add("shownOff", a.shown)
		print(
			string.format(
				"  %s #%d %d frames %.4f-%.4f s, local %.3f-%.3f, server %.3f, ground %s, atY %.3f, drawn dY %.3f-%.3f, not jumping %d",
				key,
				z.seq,
				a.frames,
				a.first,
				a.last,
				a.lo,
				a.hi,
				flat(vec(z.root), vec(z.pet)),
				tostring(z.ground),
				z.at[2],
				a.minY,
				a.maxY,
				a.grounded
			)
		)
	end
	print(
		string.format(
			"%s decisions %d accepted %d rewind-only %d paused %d | paired %d close %d shown %d off %d | peak %.3f 1s %.3f limit %.3f",
			key,
			n,
			accepted,
			rewound,
			paused,
			paired,
			eligible,
			visible,
			flags,
			peak,
			rolling,
			cap
		)
	)
	add("trials")
	add("decisions", n)
	add("accepted", accepted)
	add("rewind", rewound)
	add("paused", paused)
	add("paired", paired)
	add("close", eligible)
	add("shown", visible)
	add("off", flags)
end
local files = fs.readDir(dir)
table.sort(files)
for _, name in files do
	if not name:match("%.json$") then
		continue
	end
	local raw = fs.readFile(dir .. "/" .. name):gsub("^\239\187\191", "")
	local trace = serde.decode("json", raw)
	if trace.trial and trace.server and trace.client then
		trial(trace)
	elseif name == "rays.json" then
		rays = trace
	end
end
assert(rays, "missing replay rays")
for id, ray in rays do
	local rayY = tonumber(string.split(ray.pos, ",")[2])
	local root = vec(ray.root)
	if id == "r361" then
		local at = C.standing(root, rayY)
		local pet = V.new(10.928112030029297, 0, -766.6729736328125)
		assert(
			ray.inReach and not C.inRange(pet, at, 7.9) and C.inRange(pet, C.standing(root, 0), 7.9),
			"R361 floor contrast"
		)
		print(string.format("R361 %s hit %.4f, standing %.4f", ray.path, rayY, at.Y))
	else
		local z = assert(checked[id], "missing decision " .. id)
		assert((vec(z.root) - root).Magnitude < 0.0001, id .. " ray position")
		if ray.inReach then
			assert(close(z.ground, rayY), id .. " ray height")
		else
			assert(z.ground == nil and root.Y - rayY > C.STAND + C.JUMP_REACH, id .. " ray reach")
		end
		add("rays")
	end
end
assert(#lags > 0, "no R364 trial data")
table.sort(lags)
print(serde.encode("json", totals))
print(string.format("Pose age in ms min %.3f median %.3f max %.3f", lags[1], lags[math.ceil(#lags / 2)], lags[#lags]))
