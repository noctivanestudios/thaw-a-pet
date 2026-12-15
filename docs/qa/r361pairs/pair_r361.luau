--!nocheck
-- Audit the frozen R361 observations. Keep synthetic probes separate from
-- recorded evidence. Run with Lune from the repository root. No writes.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local rb = require("@lune/roblox")
local V = rb.Vector3
local env = require("../../../tools/sim/lune_env")
local shared = env.services.ReplicatedStorage.Shared
local C = env.require(shared.Logic.CatchLogic)
local A = env.require(shared.Config.Archetypes)
local dir = "docs/qa/release-361/"
local summary = serde.decode("json", fs.readFile(dir .. "results.json"))
local function vec(s)
	local a = s:split(",")
	return V.new(tonumber(a[1]), tonumber(a[2]), tonumber(a[3]))
end
local function gap(a, b)
	local delta = a - b
	return math.sqrt(delta.X ^ 2 + delta.Z ^ 2)
end
local function count(t, key, n)
	t[key] = (t[key] or 0) + (n or 1)
end
local totals, classes, lags = {}, {}, {}
local digPeak = 0
local dash = { burst = true, cut = true, vault = true, rush = true }
local function inspect(trial)
	local k = trial.key
	local results = summary.samples[k]
	local off = trial.clientOff or {}
	local server = trial.serverOutOfRange or {}
	assert(#off == results.render[2] and #trial.serverOff == results.server[2], k)
	count(totals, "trials")
	count(totals, "render", results.render[1])
	count(totals, "server", results.server[1])
	count(totals, "floor", if results.floorEligible then results.floorEligible[1] else 0)
	assert(not results.floorEligible or results.floorEligible[2] == 0, k)
	count(totals, "serverOff", #trial.serverOff)
	count(totals, "clientOff", #off)
	count(totals, "negativeRows", #server)
	local cap = C.speedCap(trial.gear.gear)
	local walk =
		C.walkOf({ maxSpeed = cap, ownerWalk = trial.gear.speed, speedMult = trial.speedMult }, results.archetype)
	for state, v in trial.phase do
		if state == "dig" then
			digPeak = math.max(digPeak, v.max)
			if v.max > cap + 0.001 then
				count(totals, "digOver")
			end
		else
			local limit = if dash[state] then walk + C.TRICK_OVER else cap
			assert(v.max <= limit + 0.001, string.format("%s %s %.4f above %.4f", k, state, v.max, limit))
			count(totals, "phaseRows")
		end
	end
	local byRow = {}
	local first = 1
	for index, o in off do
		-- A short lag per packet need not mean a short run on screen.
		-- 30 ms joins neighbouring samples from the ~60 Hz capture.
		local following = off[index + 1]
		if not following or following.age - o.age > 0.030 then
			count(totals, "clusters")
			local span = o.age - off[first].age
			if span > 0.2 then
				print(
					string.format(
						"%s cluster starts %.4f s, %d flags spanning %.1f ms",
						k,
						off[first].age,
						index - first + 1,
						1000 * span
					)
				)
			end
			first = index + 1
		end
		assert(o.hold > 0.2 and o.d <= 0.8 * trial.netRadius, k)
		if not o.sync then
			count(classes, "no clock")
			continue
		end
		assert(o.model and math.abs(gap(vec(o.root), vec(o.pet)) - o.d) < 0.001, k)
		local hit, latest = nil, nil
		-- State, floored fill and authoritative part XZ must agree.
		-- Model coordinates follow a separate snapshot interpolator. Server
		-- runner Y can differ from part Y by a deliberate visual lift.
		for i, a in server do
			local age = o.sync - a[1]
			if age >= 0 then
				latest = i
			end
			if
				age >= 0
				and age <= 0.2
				and o.phase == a[2]
				and math.abs(o.ring - math.floor(a[5] * 100) / 100) < 0.00001
				and gap(vec(o.part), vec(a[4])) < 0.0001
			then
				assert(hit == nil, "ambiguous pair " .. k)
				hit = i
			end
		end
		if not hit then
			count(classes, "no match")
			print(
				string.format(
					"%s no match %.3fs, %d server rows, latest %.0f ms earlier",
					k,
					o.age,
					#server,
					1000 * (o.sync - server[latest][1])
				)
			)
			continue
		end
		if hit ~= latest then
			count(totals, "older")
		end
		local age = 1000 * (o.sync - server[hit][1])
		table.insert(lags, age)
		byRow[hit] = byRow[hit] or {}
		table.insert(byRow[hit], age)
	end
	local groundIndex = 0
	for i, a in server do
		local root, pet = vec(a[3]), vec(a[4])
		local d = gap(root, pet)
		local near = d <= trial.netRadius
		local high = root.Y > C.STAND + C.JUMP_REACH
		if a[2] ~= "breakout" and near and not high then
			count(totals, "groundCandidates")
		end
		local rows = byRow[i]
		if not rows then
			continue
		end
		count(totals, "pairs")
		local dwell = nil
		for _, stamp in trial.serverOff do
			if
				math.abs(d - stamp.d) < 0.001
				and math.abs(pet.Y - root.Y - stamp.y) < 0.001
				and math.abs(stamp.fill - a[5]) < 0.001
			then
				assert(not dwell, "duplicate dwell")
				dwell = stamp
			end
		end
		local label
		if dwell then
			groundIndex += 1
			assert(dwell.hold > 0.2 and d <= 0.8 * trial.netRadius, k)
			local ground = dwell.ground
			if k == "PMole" then
				ground = summary.groundAfterPMole[groundIndex][2]
			end
			assert(ground and root.Y - C.STAND - ground > C.JUMP_REACH, k)
			assert(not C.inRange(pet, C.standing(root, ground), trial.netRadius), k)
			label = "dwell / high"
			count(totals, "dwellMatches")
		elseif a[6] then
			label = "dig"
		elseif not near then
			label = "beyond radius"
		elseif high then
			label = if d <= 0.8 * trial.netRadius then "high / no dwell record" else "high / outer band"
		else
			label = "review floor"
			assert(not C.inRange(pet, C.standing(root, nil), trial.netRadius), "no floor accepted " .. k)
			assert(C.inRange(pet, C.standing(root, 0), trial.netRadius), "flat floor rejected " .. k)
		end
		count(classes, label, #rows)
		print(
			string.format(
				"%-9s %.6f | %d frames %.1f-%.1f ms | d %.3f R %.2f rootY %.3f | %s",
				k,
				a[1],
				#rows,
				rows[1],
				rows[#rows],
				d,
				trial.netRadius,
				root.Y,
				label
			)
		)
	end
end
for line in fs.readFile(dir .. "samples.jsonl"):gmatch("[^\r\n]+") do
	inspect(serde.decode("json", line))
end
table.sort(lags)
assert(totals.dwellMatches == totals.serverOff, "missing dwell observation")
assert(#lags + classes["no clock"] + classes["no match"] == totals.clientOff, "missed client records")
print("totals", serde.encode("json", totals))
print("frames", serde.encode("json", classes))
print(string.format("%d matched, min/median/max %.2f/%.2f/%.2f ms", #lags, lags[1], lags[(#lags + 1) / 2], lags[#lags]))

-- Controlled dig witness. Enter with the recorded peak field, then integrate
-- the real two-leg path. This does not reconstruct an R361 trajectory.
local dirZ = V.new(0, 0, 1)
local r = C.newRunner(V.zero, dirZ)
local world = {
	owner = -dirZ * 6,
	home = V.zero,
	others = {},
	boundsCentre = V.zero,
	boundsHalf = rb.Vector2.new(5000, 5000),
	maxSpeed = C.speedCap(3),
	ownerWalk = 21,
	speedMult = 1.08,
	twist = "dig",
}
local rng = env.Random.new(361)
local dig = A.TWISTS.dig
r.speed = digPeak
r.act = assert(C.tryDig(r, dig, world, dirZ, rng), "no dig in the open fixture")
local travelled = 0
for i = 1, 8 do
	local before = r.pos
	C.steer(r, "runner", world, dig.hide / 8, rng)
	local moved = gap(r.pos, before)
	assert(math.abs(moved - dig.dist / 8) < 0.001, "unexpected dig displacement")
	travelled += moved
	if i < 8 then
		assert(r.vanished and r.speed == digPeak, "carried speed changed")
	end
end
assert(not r.vanished, "dig still hidden")
print(
	string.format(
		"synthetic dig, stored %.4f during carry, path %.3f studs over %.3f s = %.3f studs/s",
		digPeak,
		travelled,
		dig.hide,
		travelled / dig.hide
	)
)
