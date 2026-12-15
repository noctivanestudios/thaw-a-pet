--!strict
-- Ice block visuals: the build queue (Codex audit 3.2, GAME_SPEC §13 low-end phone budget) and the
-- pet's pose in its block. Pure rules for IceController; no Instances and no services.
--
-- A zone streaming in hands the client up to 30 blocks (36 in a crowded zone, R1) at once. Building
-- every block's shell and pet on arrival was up to 30 x 43 = 1,290 parts in one frame. Instead a block
-- waits in a queue and blocks are built nearest the camera first, at most FRAME_BUDGET parts per frame
-- (one worst-case block fits alone).
--
-- Spec rev 127 (owner 2026-12-06: "when I ran up to the ice from far away, the pet's silhouette in it
-- changed"): one shape at every distance. The pet in a block is always the species' own PetBuilder
-- model in the ice tint, built in the same job as the block's shell, so a block never shows without
-- its pet and nothing is swapped as the camera moves. Rev 48 drew the body plan's generic
-- Shared/Silhouette (6-9 parts) beyond 90 studs and swapped the species' shape in on approach, which
-- the translucent ice showed. The measured cost of the choice: docs/notes/SILHOUETTE-LOD.md
-- (`tools/sim/ice_lod_probe.luau`).

local IceLodLogic = {}

-- One queued build: `key` is the caller's handle (the block part), `cost` the parts it adds.
export type Job = { key: any, dist: number, cost: number }
export type Box = { cf: CFrame, size: Vector3 }

IceLodLogic.SHELL_PARTS = 4 -- Ice, FrostCap, ChipA, ChipB
IceLodLogic.FULL_ESTIMATE = 40 -- PetBuilder.MAX_PARTS: a species this client has not built yet
IceLodLogic.FRAME_BUDGET = 48 -- parts built per frame; one worst-case block (4 + 40) fits
IceLodLogic.REFRESH = 0.25 -- seconds between re-rankings of a waiting backlog (the camera moves)

-- Parts one block adds: its shell and its pet. `fullParts` is the species' PetBuilder part count
-- when known (FULL_ESTIMATE otherwise).
function IceLodLogic.cost(fullParts: number?): number
	return IceLodLogic.SHELL_PARTS + (fullParts or IceLodLogic.FULL_ESTIMATE)
end

-- Sorts `jobs` nearest first (in place).
function IceLodLogic.rank(jobs: { Job })
	table.sort(jobs, function(a: Job, b: Job): boolean
		return a.dist < b.dist
	end)
end

-- How many of the ranked `jobs` from index `first` to run this frame: as many as fit `budget` parts
-- (FRAME_BUDGET by default) but at least one, so a block bigger than the budget is still built.
-- Codex audit B9 (2026-12-04): IceController ranks its backlog only when it changes (a block arrives,
-- every REFRESH while blocks wait) and each frame takes the next batch from the head, instead of
-- rebuilding and re-sorting the whole backlog every frame.
function IceLodLogic.batch(jobs: { Job }, first: number, budget: number?): number
	local limit = budget or IceLodLogic.FRAME_BUDGET
	local n, spent = 0, 0
	for i = first, #jobs do
		local j = jobs[i]
		if n > 0 and spent + j.cost > limit then
			break
		end
		n += 1
		spent += j.cost
	end
	return n
end

-- This frame's work from an unranked list: `rank`, then the first `batch`.
function IceLodLogic.take(jobs: { Job }, budget: number?): number
	IceLodLogic.rank(jobs)
	return IceLodLogic.batch(jobs, 1, budget)
end

-- The scale that fits a pet (length, height, width in studs at scale 1; its length lies along the
-- block's X) inside a block: 80 % of the block's width, 72 % of its height, 85 % of its depth. Spec
-- rev 48: no longer used for the pet in a block (it is drawn at its world size); kept for tools.
function IceLodLogic.fit(block: Vector3, len: number, hgt: number, wid: number): number
	return math.min(
		block.X * 0.8 / math.max(len, 0.1),
		block.Y * 0.72 / math.max(hgt, 0.1),
		block.Z * 0.85 / math.max(wid, 0.1)
	)
end

-- Where the pet inside a block stands (spec rev 48): its pivot (PetBuilder's bottom centre) on the
-- block's centre line, `lift` (IceLogic.PET_LIFT) of the block's height above its floor, side-on so
-- its length spans the block's X. The runner freezing into its new block ends in this pose.
function IceLodLogic.face(block: CFrame, size: Vector3, lift: number): CFrame
	return block * CFrame.new(0, -size.Y / 2 + size.Y * lift, 0) * CFrame.Angles(0, math.rad(-90), 0)
end

-- Bounds (lo, hi) of turned boxes in `frame`'s space.
function IceLodLogic.bounds(boxes: { Box }, frame: CFrame): (Vector3, Vector3)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, b in boxes do
		local rel = frame:ToObjectSpace(b.cf)
		local h = b.size / 2
		local x, y, z = rel.XVector, rel.YVector, rel.ZVector
		local ext = Vector3.new(
			math.abs(x.X) * h.X + math.abs(y.X) * h.Y + math.abs(z.X) * h.Z,
			math.abs(x.Y) * h.X + math.abs(y.Y) * h.Y + math.abs(z.Y) * h.Z,
			math.abs(x.Z) * h.X + math.abs(y.Z) * h.Y + math.abs(z.Z) * h.Z
		)
		lo = lo:Min(rel.Position - ext)
		hi = hi:Max(rel.Position + ext)
	end
	return lo, hi
end

return IceLodLogic
