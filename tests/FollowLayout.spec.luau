--!strict
-- FOL-04 / FOL-01 layout cost (spec rev 67; coordinator 2026-12-04: no visible hitch when followers
-- change or a player respawns). FollowFormation.layout prunes its line searches (rule intervals along
-- each line, bounded sweeps) and runs as a job spread over frames (layoutJob / stepJob, about 2 ms a
-- frame in FollowerController), with the provisional formation standing in until it ends. Measured on
-- the worst sets: five of every huge species at 2.6 (the Beluga is the biggest) at the moving and the
-- full size, and random mixes of five with 0, 1, 2 and 5 huge pets. Times are this machine's (lune);
-- the operation counts are exact, and the same in Studio and lune (the mixes come from this spec's own
-- stream: Roblox's Random and lune's differ, so Studio round 5 measured other sets than lune did).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FollowFormation = require(Shared.Logic.FollowFormation) :: any
local PetLogic = require(Shared.Logic.PetLogic) :: any
local PetsConfig = require(Shared.Config.Pets) :: any

local BUDGET = 0.002 -- FollowerController.LAYOUT_BUDGET
local FRAME_MAX = 0.004 -- no frame may spend more than this in layout
local WORK_MAX = 0.04 -- seconds: a whole layout, generous for a slow machine (measured about 6 ms)
local LINES_MAX = 700 -- line searches in one layout (measured at most 500)
-- fit checks in one layout (76 302 before pruning). Studio round 5 hit 433 against the old 400, on a
-- mix lune's stream never drew. 2 x 19 200 random mixes (this spec's structure, 40 seeds) before and
-- after the pets merge (c1ecc27, spec rev 84: new species sizes): median 53 / 51, P99 144 / 148,
-- P99.9 235 / 287, worst 469 / 455 (the merge did not raise the tail; the old bound sat inside it,
-- set from a 100-check sample). The bound covers the worst seen with headroom; frame time stays
-- bounded by the slicing (FRAME_MAX), which is the real budget.
local FITS_MAX = 600

local function hugeAndOther(): ({ string }, { string })
	local huge, other = {}, {}
	for _, sp in PetsConfig.list do
		local fb, wb = PetLogic.followBox(sp.id, 2.6), PetLogic.worldBox(sp.id, 2.6)
		if fb and wb and math.abs(wb.X - fb.X) > 1e-6 then
			table.insert(huge, sp.id)
		else
			table.insert(other, sp.id)
		end
	end
	return huge, other
end

local function petOf(id: string, sz: number, full: boolean, key: string): any
	local b = if full then PetLogic.worldBox(id, sz) else PetLogic.followBox(id, sz)
	return { w = b.Z, l = b.X, key = key }
end

type Set = { label: string, cat: string, pets: { any } }

-- A seeded stream that gives the same numbers in Studio and lune (Park-Miller, exact in doubles), with
-- the two Random methods the sets use.
local Stream = {}
Stream.__index = Stream
function Stream.new(seed: number): any
	return setmetatable({ s = seed % 2147483646 + 1 }, Stream)
end
function Stream.NextNumber(self: any): number
	self.s = self.s * 48271 % 2147483647
	return (self.s - 1) / 2147483646
end
function Stream.NextInteger(self: any, lo: number, hi: number): number
	return math.min(hi, lo + math.floor(Stream.NextNumber(self) * (hi - lo + 1)))
end

-- the worst sets
local function sets(): { Set }
	local huge, other = hugeAndOther()
	local out: { Set } = {}
	for _, id in huge do
		for _, full in { false, true } do
			local list = {}
			for i = 1, 5 do
				list[i] = petOf(id, 2.6, full, `five-{id}-{i}`)
			end
			table.insert(
				out,
				{ label = `five {id} at 2.6 ({if full then "full" else "moving"})`, cat = "five huge", pets = list }
			)
		end
	end
	local rng = Stream.new(67)
	for _, nh in { 0, 1, 2, 5 } do
		for n = 1, 60 do
			local ids, szs = {}, {}
			for i = 1, 5 do
				ids[i] = if i <= nh then huge[rng:NextInteger(1, #huge)] else other[rng:NextInteger(1, #other)]
				szs[i] = 0.8 + rng:NextNumber() * 1.8
			end
			for _, full in { false, true } do
				local list = {}
				for i = 1, 5 do
					list[i] = petOf(ids[i], szs[i], full, `mix{nh}-{n}-{i}`)
				end
				table.insert(out, { label = `mix {nh} huge #{n}`, cat = `mix {nh} huge`, pets = list })
			end
		end
	end
	return out
end

local function same(a: any, b: any): boolean
	if #a ~= #b then
		return false
	end
	for i, s in a do
		local o = b[i]
		if
			s.pos ~= o.pos
			or s.line ~= o.line
			or s.angle ~= o.angle
			or s.edge ~= o.edge
			or s.room ~= o.room
			or s.crowded ~= o.crowded
			or s.lag ~= o.lag
		then
			return false
		end
	end
	return true
end

local function pct(list: { number }, q: number): number
	local sorted = table.clone(list)
	table.sort(sorted)
	return sorted[math.clamp(math.ceil(#sorted * q), 1, #sorted)]
end

local function ms(x: number): string
	return string.format("%.2f", x * 1000)
end

return function(t: any)
	t.test("FOL-04 the pruned search gives exactly the plain scan's layout", function()
		-- PRUNE false: every grid point through `fits`, unbounded sweeps (before 2026-12-04's pruning)
		local checked, plainWorst = 0, 0
		for n, set in sets() do
			if n <= 28 or n % 6 == 0 then
				local fast = FollowFormation.layout(set.pets)
				FollowFormation.PRUNE = false
				local t0 = os.clock()
				local ok, plain = pcall(FollowFormation.layout, set.pets)
				plainWorst = math.max(plainWorst, os.clock() - t0)
				FollowFormation.PRUNE = true
				t.expect(ok).toBe(true)
				if not same(fast, plain) then
					error(`{set.label}: the pruned layout differs from the plain scan's`)
				end
				checked += 1
			end
		end
		print(`[FOL-04 layout] {checked} sets identical to the plain scan (its worst {ms(plainWorst)} ms)`)
		t.expect(checked >= 100).toBe(true)
	end)

	t.test("FOL-04 a layout job gives exactly the layout, however finely it is sliced", function()
		local all = sets()
		local checked = 0
		for n, set in all do
			if n <= 28 or n % 8 == 0 then
				local want = FollowFormation.layout(set.pets)
				local job = FollowFormation.layoutJob(set.pets)
				local steps = 0
				while not FollowFormation.stepJob(job, 0.0002) do
					steps += 1
					t.expect(steps < 100000).toBe(true)
				end
				t.expect(job.err).toBe(nil)
				if not same(job.slots, want) then
					error(`{set.label}: the job's slots differ from layout's`)
				end
				checked += 1
			end
		end
		t.expect(checked > 50).toBe(true)
		-- a plain layout never yields, even inside a coroutine
		local co = coroutine.create(function()
			return FollowFormation.layout(all[1].pets)
		end)
		local ok, slots = coroutine.resume(co)
		t.expect(ok).toBe(true)
		t.expect(coroutine.status(co)).toBe("dead")
		t.expect(#slots).toBe(5)
	end)

	t.test("FOL-04 layout cost: worst sets within the slice budget and the work bounds", function()
		local byCat: { [string]: { number } } = {}
		local cats: { string } = {}
		local worst, worstLabel = 0, ""
		local maxSlice, maxSlices, maxLines, maxFits, maxProv = 0, 0, 0, 0, 0
		for _, set in sets() do
			local label, cat, list = set.label, set.cat, set.pets
			-- the whole layout in one call, and its operation counts
			FollowFormation.work.lines, FollowFormation.work.fits = 0, 0
			local t0 = os.clock()
			FollowFormation.layout(list)
			local total = os.clock() - t0
			maxLines = math.max(maxLines, FollowFormation.work.lines)
			maxFits = math.max(maxFits, FollowFormation.work.fits)
			if not byCat[cat] then
				byCat[cat] = {}
				table.insert(cats, cat)
			end
			table.insert(byCat[cat], total)
			if total > worst then
				worst, worstLabel = total, label
			end
			-- as FollowerController runs it: BUDGET per frame
			local job = FollowFormation.layoutJob(list)
			local frames = 1
			while not FollowFormation.stepJob(job, BUDGET) do
				frames += 1
			end
			t.expect(frames).toBe(job.slices)
			maxSlice = math.max(maxSlice, job.maxSlice)
			maxSlices = math.max(maxSlices, job.slices)
			-- the provisional formation stands in meanwhile, in one call
			t0 = os.clock()
			FollowFormation.provisional(list)
			maxProv = math.max(maxProv, os.clock() - t0)
		end
		for _, cat in cats do
			local list = byCat[cat]
			print(
				`[FOL-04 layout] {cat}: {#list} layouts, median {ms(pct(list, 0.5))} ms, P95 {ms(pct(list, 0.95))} ms, `
					.. `worst {ms(pct(list, 1))} ms`
			)
		end
		print(
			`[FOL-04 layout] worst {ms(worst)} ms ({worstLabel}); sliced at {ms(BUDGET)} ms: longest slice {ms(maxSlice)} ms, `
				.. `at most {maxSlices} frames; provisional at most {ms(maxProv)} ms; at most {maxLines} line searches `
				.. `and {maxFits} fit checks`
		)
		t.expect(maxSlice <= FRAME_MAX).toBe(true)
		t.expect(maxProv <= FRAME_MAX / 2).toBe(true)
		t.expect(worst <= WORK_MAX).toBe(true)
		t.expect(maxLines <= LINES_MAX).toBe(true)
		t.expect(maxFits <= FITS_MAX).toBe(true)
	end)

	t.test("FOL-04 a join with ten owners of five huge pets: no frame over the budget", function()
		-- FollowerController's queue: every owner's two layouts, one shared BUDGET a frame
		local queue = {}
		for owner = 1, 10 do
			for _, full in { true, false } do
				local list = {}
				for i = 1, 5 do
					list[i] = petOf("beluga", 2.6, full, `owner{owner}-{i}`)
				end
				table.insert(queue, FollowFormation.layoutJob(list))
			end
		end
		local frames, worstFrame, work = 0, 0, 0
		while #queue > 0 do
			frames += 1
			t.expect(frames < 10000).toBe(true)
			local t0 = os.clock()
			while #queue > 0 do
				local left = BUDGET - (os.clock() - t0)
				if left <= 0 then
					break
				end
				if FollowFormation.stepJob(queue[1], left) then
					work += queue[1].work
					table.remove(queue, 1)
				end
			end
			worstFrame = math.max(worstFrame, os.clock() - t0)
		end
		print(
			`[FOL-04 layout] ten owners x five Belugas x two sizes: {ms(work)} ms of work over {frames} frames, `
				.. `the longest frame {ms(worstFrame)} ms`
		)
		t.expect(worstFrame <= FRAME_MAX).toBe(true)
	end)
end
