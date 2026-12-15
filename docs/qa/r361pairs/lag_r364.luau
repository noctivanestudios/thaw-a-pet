--!nocheck
-- Fixed-route sensitivity experiment. No bot, purchases, Studio or writes.
-- Add symmetric latency to the measured trajectories and first Pose receipts.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local dir = require("@lune/process").args[1] or "docs/qa/release-364"
local V = require("@lune/roblox").Vector3
local env = require("../../../tools/sim/lune_env")
local shared = env.services.ReplicatedStorage.Shared
local C = env.require(shared.Logic.CatchLogic)
local S = env.require(shared.Logic.SnapshotLogic)
local function vec(t)
	return V.new(t[1], t[2], t[3])
end
local function flat(v)
	return V.new(v.X, 0, v.Z)
end
local trials = {}
for _, key in { "PRepeat", "PMeerkat", "PGround", "PRepeat2", "PRepeat3", "PRepeat4", "PRepeat5", "KGrub" } do
	local path = dir .. "/" .. key .. ".json"
	local t = serde.decode("json", fs.readFile(path):gsub("^\239\187\191", ""))
	assert(t.trial.key == key, key)
	trials[key] = t
end
local function hold(since, ok, now)
	if not ok then
		return nil, false
	end
	since = since or now
	return since, now - since > 0.2
end
local rays = serde.decode("json", fs.readFile(dir .. "/rays.json"))
local function floorAt(z)
	local r = rays["s" .. z.seq]
	return if r then tonumber(string.split(r.pos, ",")[2]) else z.ground
end
-- Interpolate valid roots, then call standing with the measured floor.
-- A missed short ray is not proof of a pit. Use the extended ray if
-- available. Do not interpolate the height correction across a jump.
local function shifted(history, t)
	local b = history[#history]
	if t >= b.sync then
		local at = vec(b.at)
		return at, at, at, at
	end
	for i = #history - 1, 1, -1 do
		local a = history[i]
		if a.sync <= t then
			local k = (t - a.sync) / (b.sync - a.sync)
			local p = vec(a.root):Lerp(vec(b.root), k)
			local lo, hi = floorAt(a), floorAt(b)
			local earlier, later = C.standing(p, lo), C.standing(p, hi)
			local sample = if k < 0.5 then earlier else later
			local arc = sample
			local prior = history[i - 1]
			if
				prior
				and lo
				and lo == hi
				and floorAt(prior) == lo
				and math.min(a.root[2], b.root[2], prior.root[2]) > lo + C.STAND + 0.5
			then
				-- Quadratic through three successive airborne root samples.
				local va = (a.root[2] - prior.root[2]) / (a.sync - prior.sync)
				local vb = (b.root[2] - a.root[2]) / (b.sync - a.sync)
				local correction = (vb - va) / (b.sync - prior.sync) * (t - a.sync) * (t - b.sync)
				arc = C.standing(p + V.new(0, correction, 0), lo)
			end
			return sample, earlier, later, arc
		end
		b = a
	end
	return nil, nil, nil
end
-- Independent check on the sensitive Meerkat landing. Estimate which
-- client samples correspond to the two bounding server roots. This is a
-- spatial fit, not a measurement of network transit time.
local function fittedY(frames, history, t)
	local a, b = history[#history - 2], history[#history - 1]
	assert(a.sync <= t and t <= b.sync, "landing bracket")
	local function fit(z)
		local time, errorDist = nil, math.huge
		for _, f in frames do
			local dt = z.sync - f.sync
			if dt >= 0 and dt <= 0.32 then
				local d = (vec(z.root) - vec(f.root)).Magnitude
				if d < errorDist then
					time, errorDist = f.sync, d
				end
			end
		end
		assert(errorDist < 0.03, "insufficiently close client anchor")
		return time
	end
	local start, finish = fit(a), fit(b)
	local at = start + (finish - start) * (t - a.sync) / (b.sync - a.sync)
	for i = 2, #frames do
		local x, y = frames[i - 1], frames[i]
		if x.sync <= at and at <= y.sync then
			return x.root[2] + (y.root[2] - x.root[2]) * (at - x.sync) / (y.sync - x.sync)
		end
	end
	error("missing fitted client interval")
end
local function replay(data, ms, stats, skew)
	local up, down = ms / 2000 + skew, ms / 2000 - skew
	local key = data.trial.key
	local frames = data.client
	local trail, planar, history, published = {}, {}, {}, {}
	local highOnly = {}
	local track = S.new()
	local look = { vanished = false, pendingVanish = false, pendingAt = 0 }
	local cursor, delivered = 1, 0
	local draw, trip, prior, pose
	local realStart, screenStart
	local updatedStart, failedAt
	local covered = false
	local ping = if ms == 0 then data.trial.c.lag.ping else ms / 1000
	local function render(f)
		local now = f.sync
		local floor = now - C.drawLagMax(ping, trip)
		local dt = if prior then now - prior else 1 / 60
		prior = now
		while delivered < #frames and frames[delivered + 1].sync + down <= now do
			delivered += 1
		end
		if delivered == 0 then
			return
		end
		local received = frames[delivered]
		if received.pose ~= pose then
			pose = received.pose
			local stamp, cf, cuts = S.decode(pose)
			if S.push(track, stamp, cf, now, cuts) then
				trip = S.tripStep(trip, now - stamp)
			end
		end
		S.vanishStep(look, received.phase == "dig", now, track.lead)
		local cf, cut = S.sample(track, now, floor, trip)
		if not cf then
			return
		end
		local p = cf.Position
		local previous = draw
		draw = if draw
				and not cut
				and (p - draw).Magnitude <= S.CUT
			then draw:Lerp(p, 1 - math.exp(-25 * math.min(dt, 0.5)))
			else p
		local valid = published[pose] ~= nil and not look.vanished and received.phase ~= "dig"
		local close = valid and C.inRange(previous or draw, vec(f.root), 0.8 * f.radius)
		screenStart, covered = hold(screenStart, close, now)
		updatedStart = hold(updatedStart, valid and C.inRange(draw, vec(f.root), 0.8 * f.radius), now)
		if covered then
			stats.display += 1
			if published[pose] == false then
				stats.displayOff += 1
			end
		end
		if ms == 0 and valid and f.pivot and not f.hidden then
			table.insert(stats.errors, (flat(draw) - flat(vec(f.pivot))).Magnitude)
			table.insert(stats.previous, (flat(previous or draw) - flat(vec(f.pivot))).Magnitude)
		end
	end
	for _, z in data.server do
		local pos = vec(z.pet)
		C.record(trail, z.tick, pos)
		C.record(planar, z.tick, flat(pos))
		if z.status ~= "decision" then
			continue
		end
		while cursor <= #frames and frames[cursor].sync <= z.sync do
			render(frames[cursor])
			cursor += 1
		end
		table.insert(history, z)
		local actual = vec(z.at)
		local real
		realStart, real = hold(realStart, not z.vanished and C.inRange(pos, actual, 0.8 * z.radius), z.sync)
		local span = if ms == 0 then z.rewind else C.rewind(ping)
		local at, earlier, later, arc = shifted(history, z.sync - up)
		if not at then
			continue
		end
		local function near(a)
			return C.nearOwner(pos, trail, z.tick, a, z.radius, span)
		end
		local yes = near(at)
		if failedAt then
			print(string.format("   next #%d accepted %s dt %.4f", z.seq, tostring(yes), z.sync - failedAt))
			failedAt = nil
		end
		published[z.pose] = yes
		stats.ticks += 1
		if ms == 0 then
			assert(yes == z.flag, key .. " control mismatch")
			if not yes and C.nearOwner(flat(pos), planar, z.tick, flat(at), z.radius, span) then
				stats.height += 1
				highOnly[z.pose] = true
				print(string.format("  height only %s #%d", key, z.seq))
			end
		end
		if z.vanished then
			continue
		end
		if real then
			stats.real += 1
		end
		if covered then
			stats.shown += 1
		end
		if real or covered then
			stats.union += 1
			if z.seq == 90 and key == "PMeerkat" and ms == 350 then
				print(
					string.format(
						"  #90 up %.3f held %.4f measured Y %.4f linear standing %.4f arc standing %.4f spatial fit Y %.4f",
						up,
						z.sync - screenStart,
						actual.Y,
						at.Y,
						arc.Y,
						fittedY(frames, history, z.sync - up)
					)
				)
			end
			if not near(arc) then
				stats.arc += 1
				print(string.format("  %d arc %s #%d linearY %.4f arcY %.4f", ms, key, z.seq, at.Y, arc.Y))
			end
			if not yes then
				failedAt = z.sync
				stats.off += 1
				local match = C.posAt(trail, z.tick - span)
				local best = (flat(match) - flat(at)).Magnitude
				for _, entry in trail do
					if entry.t >= z.tick - span then
						best = math.min(best, (flat(entry.pos) - flat(at)).Magnitude)
					end
				end
				print(
					string.format(
						"   before / after draw dwell %.4f / %.4f, best XZ %.4f, actual radius %.3f, rewind %.3f",
						prior - (screenStart or prior),
						prior - (updatedStart or prior),
						best,
						z.radius,
						span
					)
				)
				local horizontal = C.nearOwner(flat(pos), planar, z.tick, flat(at), z.radius, span)
				local a, b = near(earlier), near(later)
				if not a and not b then
					stats.both += 1
				end
				if not horizontal then
					stats.planar += 1
				end
				print(
					string.format(
						"  %d %s #%d direct %s screen %s earlier %s later %s planar %s atY %.3f measuredY %.3f",
						ms,
						key,
						z.seq,
						tostring(real),
						tostring(covered),
						tostring(a),
						tostring(b),
						tostring(horizontal),
						at.Y,
						actual.Y
					)
				)
			end
		end
	end
	if ms == 0 then
		for _, f in frames do
			if
				f.pivot
				and not f.hidden
				and f.onScreen
				and f.phase ~= "breakout"
				and f.hold > 0.2
				and f.dist <= f.radius * 0.8
			then
				local high = math.abs(f.root[2] - f.pivot[2]) > C.HEIGHT_TOL
				if high and f.flag then
					stats.falseHint += 1
				end
				if not f.flag then
					stats.localOff += 1
					if high then
						stats.hint += 1
					end
					assert(highOnly[f.pose], "non-height close pause")
				end
			end
		end
	end
end
for _, config in { { 0, 0 }, { 50, 0 }, { 100, 0 }, { 200, 0 }, { 350, 0 }, { 350, -0.020 }, { 350, 0.020 } } do
	local ms, skew = config[1], config[2]
	local stats = {
		ticks = 0,
		display = 0,
		displayOff = 0,
		real = 0,
		shown = 0,
		union = 0,
		off = 0,
		both = 0,
		planar = 0,
		localOff = 0,
		hint = 0,
		falseHint = 0,
		height = 0,
		errors = {},
		previous = {},
		arc = 0,
	}
	for _, data in trials do
		replay(data, ms, stats, skew)
	end
	print(
		string.format(
			"%d ms %+d up: ticks %d, direct %d, shown %d, either %d, off %d, both floors %d, planar off %d, false displayed %d/%d, arc off %d",
			ms,
			skew * 1000,
			stats.ticks,
			stats.real,
			stats.shown,
			stats.union,
			stats.off,
			stats.both,
			stats.planar,
			stats.displayOff,
			stats.display,
			stats.arc
		)
	)
	if ms == 0 then
		local e = stats.errors
		local p = stats.previous
		table.sort(p)
		print(
			string.format(
				"pre-update XZ error median %.4f p95 %.4f max %.4f",
				p[math.ceil(#p / 2)],
				p[math.ceil(#p * 0.95)],
				p[#p]
			)
		)
		table.sort(e)
		print(
			string.format(
				"baseline XZ error %d frames median %.4f p95 %.4f max %.4f, height-only decisions %d, raw hint %d/%d false frames, also %d credited",
				#e,
				e[math.ceil(#e / 2)],
				e[math.ceil(#e * 0.95)],
				e[#e],
				stats.height,
				stats.hint,
				stats.localOff,
				stats.falseHint
			)
		)
	end
end
