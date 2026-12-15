--!strict
-- WTH-01 aurora (the owner's design of 2026-12-04, design/owner-input/2026-12-04-aurora-owner-design.md,
-- docs/notes/AURORA.md): pure checks of Config/AuroraData and Logic/AuroraLogic, one per point of the
-- design: one high layer above the clouds; tall square pillars; chessboard chains that keep turning, with
-- side-by-side pairs; lines that cross; nothing symmetric or repeated; the whole sky covered; emerald to
-- blue-violet with the fade; independent flicker; budgets. Runs offline under Lune (`lune run
-- tools/sim/run_specs.luau Aurora.spec`) and in Studio; the look is judged on screenshots.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AuroraData = require(Shared.Config.AuroraData)
local AuroraLogic = require(Shared.Logic.AuroraLogic)
local SkyData = require(Shared.Config.SkyData)
local SkyLogic = require(Shared.Logic.SkyLogic)

local function check(problems: { string }, ok: boolean, message: string)
	if not ok then
		table.insert(problems, message)
	end
end

local function report(problems: { string })
	if #problems > 0 then
		error(table.concat(problems, "\n"))
	end
end

-- Turn between two grid steps, in eighths of a full turn (-3..4).
local function turn(a: number, b: number): number
	local m = AuroraLogic.MOVES
	local d = math.atan2(m[b][2], m[b][1]) - math.atan2(m[a][2], m[a][1])
	return (math.round(d / (math.pi / 4)) + 3) % 8 - 3
end

local function turns(line: AuroraLogic.Line): { number }
	local out = {}
	for i = 2, #line.moves do
		table.insert(out, turn(line.moves[i - 1], line.moves[i]))
	end
	return out
end

return function(t: any)
	t.test("1. one horizontal layer, high above the high clouds", function()
		local problems = {}
		-- rev 108: the clouds hang at several heights; the aurora stays over the highest a cloud top can reach
		-- (the top of the highest layer's band)
		local cloudTop = 0
		for _, layer in SkyData.LAYERS do
			cloudTop = math.max(cloudTop, layer.altitude[2] + SkyData.THICK)
		end
		check(problems, SkyLogic.ceiling() <= cloudTop + 1e-6, "a cloud over its layer's band")
		local lowest = math.huge
		for _, c in SkyLogic.clouds() do
			lowest = math.min(lowest, c.pos.Y)
		end
		check(problems, lowest >= 340, "the clouds are not high")
		check(problems, AuroraData.ALTITUDE >= cloudTop + 120, "the aurora is not clearly above the clouds")
		for _, p in AuroraLogic.pillars() do
			if p.far then
				-- the far ring sinks outward (AuroraData.FAR.LOW_ALT): from the rig it reads as the same layer
				-- running on further out; still above the clouds and never above the layer
				local F = AuroraData.FAR
				check(problems, p.base.Y <= AuroraData.ALTITUDE and p.base.Y >= F.LOW_ALT, "a far pillar off its ring")
				check(problems, p.base.Y >= cloudTop + 60, "a far pillar down among the clouds")
			else
				check(problems, p.base.Y == AuroraData.ALTITUDE, "a pillar off the layer")
			end
		end
		report(problems)
	end)

	t.test("2. every section is a tall upright square pillar", function()
		local problems = {}
		for _, p in AuroraLogic.pillars() do
			check(problems, p.height >= 4 * AuroraData.CELL, "a pillar not tall")
		end
		report(problems)
	end)

	t.test("5. chessboard chains: corner to corner, sometimes side by side, always turning", function()
		local problems = {}
		local diagonal, side, total, runs, runSum = 0, 0, 0, 0, 0
		for li, line in AuroraLogic.lines() do
			for i = 2, #line.cells do
				local a, b = line.cells[i - 1], line.cells[i]
				local dx, dz = math.abs(b[1] - a[1]), math.abs(b[2] - a[2])
				check(problems, dx <= 1 and dz <= 1 and dx + dz > 0, `line {li}: cells {i - 1} and {i} do not touch`)
				total += 1
				diagonal += if dx == 1 and dz == 1 then 1 else 0
				side += if dx + dz == 1 then 1 else 0
			end
			local run = 1
			for i = 2, #line.moves do
				if line.moves[i] == line.moves[i - 1] then
					run += 1
				else
					runs += 1
					runSum += run
					run = 1
				end
				check(problems, run <= AuroraData.MAX_RUN, `line {li}: a straight run of {run}`)
			end
		end
		check(problems, diagonal >= 0.65 * total, string.format("only %.2f diagonal steps", diagonal / total))
		check(problems, side >= 0.08 * total, string.format("only %.2f side-by-side pairs", side / total))
		check(problems, runSum / math.max(runs, 1) <= 2, "lines turn too rarely")
		report(problems)
	end)

	t.test("1. lines cross", function()
		local cells: { [string]: number } = {}
		local steps: { [string]: number } = {}
		local crossings = 0
		for li, line in AuroraLogic.lines() do
			for i, c in line.cells do
				local k = `{c[1]},{c[2]}`
				if cells[k] and cells[k] ~= li then
					crossings += 1
				end
				cells[k] = cells[k] or li
				local n = line.cells[i + 1]
				if n and n[1] ~= c[1] and n[2] ~= c[2] then
					-- a diagonal step crosses the other diagonal of the same 2x2 square
					local other = `{n[1]},{c[2]}>{c[1]},{n[2]}`
					local other2 = `{c[1]},{n[2]}>{n[1]},{c[2]}`
					if (steps[other] and steps[other] ~= li) or (steps[other2] and steps[other2] ~= li) then
						crossings += 1
					end
					steps[`{c[1]},{c[2]}>{n[1]},{n[2]}`] = li
				end
			end
		end
		t.expect(crossings >= 2).toBe(true)
	end)

	t.test("6. nothing symmetric or repeated", function()
		local problems = {}
		local lines = AuroraLogic.lines()
		local lengths: { [number]: boolean } = {}
		local seqs: { { number } } = {}
		for li, line in lines do
			check(problems, not lengths[#line.cells], `line {li}: a repeated length {#line.cells}`)
			lengths[#line.cells] = true
			local s = turns(line)
			table.insert(seqs, s)
			-- not mirror-symmetric in itself (read backwards with turns mirrored)
			local mirrored = true
			for i = 1, #s do
				mirrored = mirrored and s[i] == s[#s + 1 - i]
			end
			check(problems, not mirrored or #s < 3, `line {li}: symmetric`)
		end
		-- no stretch of 9 turns repeats in another line, straight or mirrored
		local W = 9
		local seen: { [string]: number } = {}
		for li, s in seqs do
			for i = 1, #s - W + 1 do
				local a, m = {}, {}
				for j = i, i + W - 1 do
					table.insert(a, s[j])
					table.insert(m, -s[j])
				end
				for _, k in { table.concat(a, ","), table.concat(m, ",") } do
					check(problems, seen[k] == nil or seen[k] == li, `lines {seen[k]} and {li} repeat a stretch`)
				end
				seen[table.concat(a, ",")] = li
			end
		end
		-- no regular sawtooth: never four steps A-B-A-B
		for li, line in lines do
			local m = line.moves
			for i = 4, #m do
				check(problems, not (m[i] == m[i - 2] and m[i - 1] == m[i - 3]), `line {li}: an A-B-A-B zigzag`)
			end
		end
		-- no two lines run side by side (parallel strands): at most 6 cells of one within two cells of another
		for a, la in lines do
			for b, lb in lines do
				if a ~= b then
					local near: { [string]: boolean } = {}
					for _, c in lb.cells do
						for dx = -2, 2 do
							for dz = -2, 2 do
								near[`{c[1] + dx},{c[2] + dz}`] = true
							end
						end
					end
					local run, longest = 0, 0
					for _, c in la.cells do
						run = if near[`{c[1]},{c[2]}`] then run + 1 else 0
						longest = math.max(longest, run)
					end
					check(problems, longest <= 6, `lines {a} and {b} run side by side for {longest} cells`)
				end
			end
		end
		-- no pinwheel: the lines do not gather in the middle of the sky (a hub) more than elsewhere
		local hub, all = 0, 0
		for _, p in AuroraLogic.pillars() do
			all += 1
			hub += if Vector3.new(p.base.X, 0, p.base.Z).Magnitude < 0.25 * AuroraData.RADIUS then 1 else 0
		end
		check(problems, hub <= 0.15 * all, string.format("%.2f of the pillars crowd the middle", hub / all))
		-- the pillars' heights, periods and phases do not repeat along a line
		for _, p in AuroraLogic.pillars() do
			for _, q in AuroraLogic.pillars() do
				if p ~= q and p.line == q.line then
					local same = math.abs(p.period - q.period) < 0.02 and math.abs(p.phase - q.phase) < 0.05
					check(problems, not same, `line {p.line}: two pillars flicker in step`)
				end
			end
		end
		report(problems)
	end)

	t.test(
		"7. the whole sky: every direction near and far, the zenith; never at the horizon (owner 2026-12-04 night: fill the far sky, bases down to ~4 deg)",
		function()
			local problems = {}
			for _, low in { false, true } do
				local tag = if low then "low" else "full"
				local rings: { [number]: { [number]: number } } = {}
				local zenith = 0
				for _, p in AuroraLogic.pillars() do
					if AuroraLogic.drawn(p, low) then
						local r = Vector3.new(p.base.X, 0, p.base.Z).Magnitude
						local el = math.deg(math.atan2(p.base.Y, r))
						check(problems, el >= 3.5, string.format("%s: a pillar at %.1f deg", tag, el))
						local o, ring = AuroraLogic.bin(p.base)
						rings[o] = rings[o] or {}
						rings[o][ring] = (rings[o][ring] or 0) + 1
						zenith += if r < 0.18 * AuroraData.RADIUS then 1 else 0
					end
				end
				for o = 1, 8 do
					local got = 0
					for ring = 1, 3 do
						got += if (rings[o] and rings[o][ring] or 0) >= 2 then 1 else 0
					end
					check(problems, got >= 2, `{tag}: octant {o} has pillars in only {got} of 3 distance rings`)
				end
				check(problems, zenith >= 3, `{tag}: {zenith} pillars overhead`)
			end
			report(problems)
		end
	)

	t.test(
		"4. emerald and ~50 % opaque at the bottom (owner 2026-12-04 night), blue-violet and faded out at the top",
		function()
			local problems = {}
			local bottom = AuroraData.COLORS[1].color
			local top = AuroraData.COLORS[#AuroraData.COLORS].color
			local hb = bottom:ToHSV() * 360
			local ht = top:ToHSV() * 360
			check(problems, hb >= 140 and hb <= 165, string.format("bottom hue %.0f is not emerald", hb))
			check(problems, ht >= 245 and ht <= 275, string.format("top hue %.0f is not blue-violet", ht))
			local alpha = AuroraData.ALPHA
			check(problems, alpha[1].t == 0 and math.abs(alpha[1].a - 0.5) <= 0.05, "bottom not about 50 % opaque")
			check(problems, alpha[#alpha].t == 1 and alpha[#alpha].a == 1, "the top does not fade out")
			for i = 2, #alpha do
				check(
					problems,
					alpha[i].a > alpha[i - 1].a and alpha[i].t > alpha[i - 1].t,
					"the fade is not a gradient"
				)
			end
			check(problems, AuroraData.BOTTOM_FACE_ALPHA >= alpha[1].a, "the bottom face outshines the sides")
			report(problems)
		end
	)

	t.test("3. each pillar flickers on its own period and phase", function()
		local problems = {}
		local lo, hi = math.huge, 0
		for _, p in AuroraLogic.pillars() do
			for _, s in { 0, 0.7, 1.9, 4.1, 9.3 } do
				local f = AuroraLogic.flicker(p, s)
				lo, hi = math.min(lo, f), math.max(hi, f)
			end
			check(
				problems,
				p.period >= AuroraData.PERIOD[1] and p.period <= AuroraData.PERIOD[2],
				"period out of range"
			)
		end
		check(problems, hi - lo >= 0.3, "no visible flicker")
		-- neighbours are not in step: at one moment their brightness differs along each line
		local differ, pairs = 0, 0
		local ps = AuroraLogic.pillars()
		for i = 2, #ps do
			if ps[i].line == ps[i - 1].line then
				pairs += 1
				differ += if math.abs(AuroraLogic.flicker(ps[i], 3) - AuroraLogic.flicker(ps[i - 1], 3)) > 0.05
					then 1
					else 0
			end
		end
		check(problems, differ >= 0.7 * pairs, "neighbours flicker together")
		local a = AuroraLogic.follow(Vector3.zero, Vector3.new(50, 0, 0), 1 / 60)
		check(problems, a.X > 0 and a.X < 1, "rig does not lag")
		local b = AuroraLogic.follow(Vector3.zero, Vector3.new(0, 0, -3000), 1 / 60)
		check(problems, b.Z == -3000, "rig does not snap after a teleport")
		report(problems)
	end)

	t.test("budget: beams, Low effects fewer", function()
		local full, low = AuroraLogic.beamCount(false), AuroraLogic.beamCount(true)
		t.expect(full <= AuroraData.MAX_BEAMS).toBe(true)
		t.expect(low <= AuroraData.MAX_BEAMS_LOW).toBe(true)
		t.expect(low <= 0.75 * full).toBe(true)
	end)
end
