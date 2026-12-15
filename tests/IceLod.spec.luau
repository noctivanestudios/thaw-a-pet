--!strict
-- Ice block visuals build over several frames, nearest first (Codex audit 3.2, Logic/IceLodLogic),
-- and since spec rev 127 every block's pet is the species' own shape at every distance (no tiers,
-- nothing swapped as the camera moves). Pure: runs offline in Lune
-- (`lune run tools/sim/run_specs.luau IceLod.spec`). Catalogue part counts and timings come from the
-- counting harness `tools/sim/ice_lod_probe.luau`; the built models are checked by IceSilhouette.spec.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IceLodLogic = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("IceLodLogic"))

type Job = IceLodLogic.Job

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-6
end

-- Replays a queue the way IceController.pump does: every frame `take` from what is left. Returns
-- the parts built in each frame and the order the keys were built in.
local function drain(jobs: { Job }, budget: number?): ({ number }, { any })
	local left = table.clone(jobs)
	local frames: { number } = {}
	local order: { any } = {}
	while #left > 0 do
		local n = IceLodLogic.take(left, budget)
		local parts = 0
		for _ = 1, n do
			local j = table.remove(left, 1) :: Job
			parts += j.cost
			table.insert(order, j.key)
		end
		table.insert(frames, parts)
	end
	return frames, order
end

-- A stocked zone's backlog: `n` blocks of a species of `parts` parts at scrambled distances 0..174.
local function zone(n: number, parts: number?): { Job }
	local jobs: { Job } = {}
	for i = 1, n do
		table.insert(jobs, { key = i, dist = (i * 37) % 30 * 6, cost = IceLodLogic.cost(parts) })
	end
	return jobs
end

return function(t: any)
	t.test("rev 127: one shape at every distance, no tiers and no swap band", function()
		-- owner 2026-12-06: the pet's silhouette in the ice changed as he ran up. Rev 48's distance tiers
		-- (NEAR 90 / FAR 110, a generic silhouette beyond) are gone, so there is no band to flicker in and
		-- nothing a moving camera can swap; a block's cost no longer depends on where the camera is
		local api = IceLodLogic :: any
		for _, gone in { "tier", "NEAR", "FAR", "CHEAP_PARTS", "cheapScale", "centred", "FIT_STEPS" } do
			t.expect(api[gone]).toBe(nil)
		end
		t.expect(IceLodLogic.cost(26)).toBe(IceLodLogic.SHELL_PARTS + 26)
	end)

	t.test("cost: a block is its shell and its pet; an unbuilt species is estimated at the maximum", function()
		t.expect(IceLodLogic.cost(38)).toBe(IceLodLogic.SHELL_PARTS + 38)
		t.expect(IceLodLogic.cost(nil)).toBe(IceLodLogic.SHELL_PARTS + IceLodLogic.FULL_ESTIMATE)
		-- one worst-case block (any species: PetBuilder.MAX_PARTS 40) fits the frame budget on its own
		t.expect(IceLodLogic.cost(nil) <= IceLodLogic.FRAME_BUDGET).toBe(true)
	end)

	t.test("take: nearest first, within the budget, always at least one", function()
		t.expect(IceLodLogic.take({}, 48)).toBe(0)
		local jobs: { Job } = {
			{ key = "far", dist = 80, cost = 13 },
			{ key = "near", dist = 5, cost = 30 },
			{ key = "mid", dist = 40, cost = 13 },
			{ key = "next", dist = 60, cost = 13 },
		}
		local n = IceLodLogic.take(jobs, 48)
		t.expect(jobs[1].key).toBe("near")
		t.expect(jobs[2].key).toBe("mid")
		t.expect(n).toBe(2) -- 30 + 13 = 43; + 13 would pass 48
		local big: { Job } = { { key = "huge", dist = 1, cost = 90 } }
		t.expect(IceLodLogic.take(big, 48)).toBe(1)
	end)

	t.test("B9: ranked once, drained from the head in the same order and batches as take", function()
		-- Codex audit B9: the controller ranks the backlog when it changes and takes each frame's batch
		-- from the head; for a still camera that is exactly the old every-frame take
		local jobs = zone(30, 26)
		local oldFrames, oldOrder = drain(jobs)
		local ranked = table.clone(jobs)
		IceLodLogic.rank(ranked)
		local head, frames, order = 1, {}, {}
		while head <= #ranked do
			local n = IceLodLogic.batch(ranked, head)
			t.expect(n >= 1).toBe(true)
			local parts = 0
			for i = head, head + n - 1 do
				parts += ranked[i].cost
				table.insert(order, ranked[i].key)
			end
			table.insert(frames, parts)
			head += n
		end
		t.expect(#frames).toBe(#oldFrames)
		for i, p in frames do
			t.expect(p).toBe(oldFrames[i])
		end
		for i, key in order do
			t.expect(key).toBe(oldOrder[i])
		end
		-- past the end there is nothing to take
		t.expect(IceLodLogic.batch(ranked, #ranked + 1)).toBe(0)
	end)

	t.test("a stocked zone streaming in builds over frames, nearest first (audit worst case)", function()
		-- 30 blocks of a 38-part species: the burst before Codex audit 3.2 built 30 x (4 + 38) at once;
		-- the queue builds the same parts (every block its own shape, rev 127), at most FRAME_BUDGET a
		-- frame
		local jobs = zone(30, 38)
		local frames, order = drain(jobs)
		local peak, total = 0, 0
		for _, p in frames do
			peak = math.max(peak, p)
			total += p
		end
		t.expect(total).toBe(1260)
		t.expect(peak <= IceLodLogic.FRAME_BUDGET).toBe(true)
		t.expect(#frames).toBe(30) -- one 42-part block a frame
		-- nearest first: the build order follows the distance
		local last = -1
		for _, key in order do
			local d = (key * 37) % 30 * 6
			t.expect(d >= last).toBe(true)
			last = d
		end
	end)

	t.test("budget: a crowded zone at the part cap stays within the frame budget (GAME_SPEC §13 rev 127)", function()
		-- R1: up to 36 blocks in a zone with more than 10 players; every pet at PetBuilder.MAX_PARTS is
		-- the most a zone can hand the client: 36 x 44 = 1,584 parts, never more than 48 in one frame
		local frames = drain(zone(36, nil))
		local peak, total = 0, 0
		for _, p in frames do
			peak = math.max(peak, p)
			total += p
		end
		t.expect(total).toBe(36 * (IceLodLogic.SHELL_PARTS + IceLodLogic.FULL_ESTIMATE))
		t.expect(total).toBe(1584)
		t.expect(peak <= IceLodLogic.FRAME_BUDGET).toBe(true)
		-- a median species (26 parts, 30 per block) takes one block a frame too: 36 frames
		t.expect(#drain(zone(36, 26))).toBe(36)
	end)

	t.test("fit keeps the old in-block fit (80 % width, 72 % height, 85 % depth)", function()
		local block = Vector3.new(6, 5, 4)
		t.expect(near(IceLodLogic.fit(block, 4, 3, 2), math.min(6 * 0.8 / 4, 5 * 0.72 / 3, 4 * 0.85 / 2))).toBe(true)
		t.expect(near(IceLodLogic.fit(block, 0, 3, 2), math.min(6 * 0.8 / 0.1, 5 * 0.72 / 3, 4 * 0.85 / 2))).toBe(true)
	end)

	t.test("bounds measure turned boxes", function()
		local lo, hi = IceLodLogic.bounds({
			{ cf = CFrame.new(0, 0.5, 0) * CFrame.Angles(0, math.rad(90), 0), size = Vector3.new(4, 1, 2) },
		}, CFrame.identity)
		t.expect(near(hi.X - lo.X, 2)).toBe(true)
		t.expect(near(hi.Z - lo.Z, 4)).toBe(true)
		t.expect(near(lo.Y, 0) and near(hi.Y, 1)).toBe(true)
	end)
end
