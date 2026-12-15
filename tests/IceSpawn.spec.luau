--!strict
-- Spec rev 20 (owner 2026-12-04: rarer Epic and Legendary on view, no fixed block places; no
-- starter blocks at the pens since rev 19). Unit: the per-spawn class roll follows the spawn weights and never
-- passes a per-zone cap; the expected Epic and Legendary on view drop below the fixed layout used up
-- to rev 19 (Birch about 1 Epic, well under 0.5 Legendary in a fresh zone); the position validator
-- rejects band, gate, sightline, landmark, path, too-close and player-near points and `find` returns
-- a valid, entry-facing place; rev 28: every class ranges over the whole depth (bigger ones lean
-- deeper) and `find` takes the valid candidate with the most room (best candidate; the zone-wide
-- spread is IceSpread.spec); the field survives its attribute round trip. Engine (Play, t.skip
-- otherwise): every zone holds its slot blocks, none over a cap, each at a place the rules and the
-- engine query accept, and no starter block exists.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local IceSpawnLogic = require(Shared.Logic.IceSpawnLogic) :: any
local HeartwoodLayout = require(Shared.HeartwoodLayout) :: any

-- The layout up to rev 19: fixed spawn points per zone (13/8/5/3/1), for the before/after comparison.
local FIXED = { small = 13, medium = 8, large = 5, titan = 3, core = 1 }

-- A synthetic zone like the built ones: 240 x 440, entry edge at z = -180, exit at z = -620, a
-- straight path down the middle, the landmark east of it in the middle.
local function testField(): any
	local field = {
		biome = Biomes.starter.id,
		origin = Vector3.new(0, 0, -400),
		halfX = 120,
		halfZ = 220,
		path = { Vector3.new(0, 0, -179), Vector3.new(0, 0, -621) },
		pathWidth = 10,
		landmark = Vector3.zero,
		landmarkRadius = 20,
	}
	field.landmark = Vector3.new(60, 0, IceSpawnLogic.depthZ(field, 0.52))
	return field
end

local function epicPlus(view: { [string]: number }): (number, number)
	return view.epic or 0, view.legendary or 0
end

return function(t: any)
	t.test("rev 20 class roll: a refilled slot follows the per-spawn weights of the classes its zone allows", function()
		for _, b in { Biomes.starter, Biomes.list[2] } do
			local allowed = IceSpawnLogic.classWeights(b.id, {})
			local total = 0
			for _, w in allowed do
				total += w
			end
			local n = 100000
			local counts: { [string]: number } = {}
			local rng = Random.new(17)
			for _ = 1, n do
				local id = IceSpawnLogic.pickClass(b.id, {}, rng)
				counts[id] = (counts[id] or 0) + 1
			end
			for _, c in IceClasses.list do
				local share = (counts[c.id] or 0) / n
				local want = (allowed[c.id] or 0) / total
				if math.abs(share - want) > 0.005 then
					error(`{b.id} {c.id}: {share} vs {want}`)
				end
			end
		end
		-- zone 2 has no override: all five classes at their EconomyData weights
		for _, c in IceClasses.list do
			t.expect(IceSpawnLogic.classWeights(Biomes.list[2].id, {})[c.id]).toBe(c.spawnWeight)
		end
		-- Birch (spec rev 20): no Titan or Core blocks at all
		t.expect(IceSpawnLogic.cap(Biomes.starter.id, "titan")).toBe(0)
		t.expect(IceSpawnLogic.cap(Biomes.starter.id, "core")).toBe(0)
	end)

	t.test("rev 20 caps: a class at its cap in the zone is never rolled", function()
		local zone = Biomes.list[2].id
		local atCap: { [string]: number } = {}
		local capped = 0
		for _, c in IceClasses.list do
			local cap = IceSpawnLogic.cap(zone, c.id)
			t.expect(cap).toBe(c.spawnCap)
			if cap then
				atCap[c.id] = cap
				capped += 1
			end
		end
		t.expect(capped >= 2).toBe(true) -- at least Titan and Core are capped
		t.expect(IceClasses.get("titan").spawnCap ~= nil and IceClasses.get("core").spawnCap ~= nil).toBe(true)
		local open = IceSpawnLogic.classWeights(zone, atCap)
		local rest = 0
		for _, c in IceClasses.list do
			if c.spawnCap then
				t.expect(open[c.id]).toBe(nil)
			else
				t.expect(open[c.id]).toBe(c.spawnWeight)
				rest += c.spawnWeight
			end
		end
		local rng = Random.new(5)
		local seen: { [string]: number } = {}
		for _ = 1, 50000 do
			local id = IceSpawnLogic.pickClass(zone, atCap, rng)
			seen[id] = (seen[id] or 0) + 1
		end
		for _, c in IceClasses.list do
			if c.spawnCap then
				t.expect(seen[c.id]).toBe(nil)
			elseif math.abs((seen[c.id] or 0) / 50000 - c.spawnWeight / rest) > 0.01 then
				error(`{c.id}: {(seen[c.id] or 0) / 50000} vs {c.spawnWeight / rest}`)
			end
		end
		-- one below the cap: the class can come again
		local below = table.clone(atCap)
		below.core = (below.core :: number) - 1
		t.expect(IceSpawnLogic.classWeights(zone, below).core).toBe(IceClasses.get("core").spawnWeight)
	end)

	-- Codex audit 2026-12-04 (2.6): a roll that found no place for PENDING_TRIES passes was dropped and
	-- its slot rolled again, so hard-to-place classes (Titan, Core) spawned less often than their weight.
	-- Now the slot hands the roll back (held) and rolls again; the held roll goes first into the next
	-- free slot it fits.
	t.test("audit 2.6 refill: a roll that cannot fit is held, not dropped; its slot rolls again", function()
		local r = IceSpawnLogic.newRefill()
		local drawn = 0
		local function draw(): any
			drawn += 1
			return { cls = if drawn == 1 then "titan" else "small", n = drawn }
		end
		local fits = { titan = false, small = false }
		local where: { [number]: number } = {} -- roll number -> slot it was placed in
		local function place(roll: any, slot: number): boolean
			if fits[roll.cls] then
				where[roll.n] = slot
				return true
			end
			return false
		end
		-- slot 1's Titan finds no place for PENDING_TRIES passes: handed back, kept, still counted
		for _ = 1, IceSpawnLogic.PENDING_TRIES do
			IceSpawnLogic.refill(r, { 1 }, draw, place)
		end
		t.expect(#r.held).toBe(1)
		t.expect(r.held[1].roll.cls).toBe("titan")
		t.expect(r.pending[1]).toBe(nil)
		t.expect(#IceSpawnLogic.waiting(r)).toBe(1)
		-- the next pass: the held Titan is tried first; it still does not fit, the slot rolls a Small
		fits.small = true
		IceSpawnLogic.refill(r, { 1 }, draw, place)
		t.expect(drawn).toBe(2)
		t.expect(where[2]).toBe(1)
		t.expect(#r.held).toBe(1)
		-- slot 2 frees: its own roll is drawn only when the held Titan does not fit; once it fits, the
		-- Titan takes the slot before any new roll
		fits.titan = true
		IceSpawnLogic.refill(r, { 2 }, draw, place)
		t.expect(where[1]).toBe(2)
		t.expect(drawn).toBe(2)
		t.expect(#r.held).toBe(0)
		t.expect(#IceSpawnLogic.waiting(r)).toBe(0)
		-- a slot whose own roll waits and is then taken by a held roll hands its own roll back
		fits.titan, fits.small = false, false
		local r2 = IceSpawnLogic.newRefill()
		drawn = 0
		for _ = 1, IceSpawnLogic.PENDING_TRIES do
			IceSpawnLogic.refill(r2, { 1 }, draw, place) -- Titan (roll 1) held
		end
		IceSpawnLogic.refill(r2, { 1 }, draw, place) -- slot 1 draws Small (roll 2), no place
		t.expect(r2.pending[1].roll.n).toBe(2)
		fits.titan = true
		IceSpawnLogic.refill(r2, { 1 }, draw, place)
		t.expect(where[1]).toBe(1)
		t.expect(r2.pending[1]).toBe(nil)
		t.expect(#r2.held).toBe(1)
		t.expect(r2.held[1].roll.n).toBe(2)
	end)

	t.test("audit 2.6 refill: obstructed refills keep every class's share of the spawns", function()
		local zone = Biomes.list[2].id
		local weights = IceSpawnLogic.classWeights(zone, {})
		local total = 0
		for _, w in weights do
			total += w
		end
		-- the chance one pass finds a place, by class: the bigger classes are hard to place (crowded
		-- zone, players in the way); the old drop after 30 passes lost ~16 % of Titans, ~40 % of Cores
		local fit = { small = 0.9, medium = 0.7, large = 0.3, titan = 0.06, core = 0.03 }
		local PER, SECONDS = IceSpawnLogic.PER_ZONE, 60000
		local function run(seed: number): ({ [string]: number }, number)
			local rng = Random.new(seed)
			local r = IceSpawnLogic.newRefill()
			local life = table.create(PER, 0) -- seconds the slot's block stays on view
			local respawn = table.create(PER, 0)
			local placed: { [string]: number } = {}
			local n = 0
			local function draw(): any
				return { cls = IceSpawnLogic.pickClass(zone, {}, rng) }
			end
			local function place(roll: any, slot: number): boolean
				if rng:NextNumber() >= fit[roll.cls] then
					return false
				end
				life[slot] = rng:NextInteger(5, 15)
				placed[roll.cls] = (placed[roll.cls] or 0) + 1
				n += 1
				return true
			end
			for _ = 1, SECONDS do
				local free = {}
				for i = 1, PER do
					if life[i] > 0 then
						life[i] -= 1
						if life[i] == 0 then
							respawn[i] = 6 -- Ice.RESPAWN
						end
					elseif respawn[i] > 0 then
						respawn[i] -= 1
					else
						table.insert(free, i)
					end
				end
				IceSpawnLogic.refill(r, free, draw, place)
			end
			return placed, n
		end
		local function rel(placed: { [string]: number }, n: number, cls: string): number
			return ((placed[cls] or 0) / n) / (weights[cls] / total)
		end
		local placed, n = run(26)
		t.expect(n > 80000).toBe(true)
		for cls, w in weights do
			local share = (placed[cls] or 0) / n
			-- the IceSpawn class-roll threshold (0.005 over 100k rolls) ...
			if math.abs(share - w / total) > 0.005 then
				error(`{cls}: {share} vs {w / total}`)
			end
		end
		-- ... and, since 0.005 is the whole Core share, Titan and Core within 10 % / 15 % of theirs
		t.expect(math.abs(rel(placed, n, "titan") - 1) <= 0.1).toBe(true)
		t.expect(math.abs(rel(placed, n, "core") - 1) <= 0.15).toBe(true)
		-- the same run with every handed-back roll dropped (the old rule) fails the check: it is sensitive
		local maxHeld = IceSpawnLogic.MAX_HELD
		IceSpawnLogic.MAX_HELD = 0
		local ok, oldPlaced, oldN = pcall(run, 26)
		IceSpawnLogic.MAX_HELD = maxHeld
		t.expect(ok).toBe(true)
		print(
			string.format(
				"audit 2.6 refill: %d spawns; Titan / Core share x%.3f / x%.3f of their weight (dropping: x%.3f / x%.3f)",
				n,
				rel(placed, n, "titan"),
				rel(placed, n, "core"),
				rel(oldPlaced, oldN, "titan"),
				rel(oldPlaced, oldN, "core")
			)
		)
		t.expect(rel(oldPlaced, oldN, "titan") < 0.92).toBe(true)
		t.expect(rel(oldPlaced, oldN, "core") < 0.8).toBe(true)
	end)

	t.test(
		"rev 21 rarity on view: Birch under 0.5 Epic and 0.05 Legendary, every zone below the fixed layout",
		function()
			local birch = Biomes.starter.id
			for _, b in Biomes.list do
				local fresh = IceSpawnLogic.classCounts(b.id, "fresh")
				local settled = IceSpawnLogic.classCounts(b.id, "settled")
				local sumFresh, sumSettled = 0, 0
				for _, c in IceClasses.list do
					sumFresh += fresh[c.id]
					sumSettled += settled[c.id]
					local cap = IceSpawnLogic.cap(b.id, c.id)
					if cap then
						t.expect(settled[c.id]).toBe(cap)
					end
				end
				t.expect(math.abs(sumFresh - IceSpawnLogic.PER_ZONE) < 1e-6).toBe(true)
				t.expect(math.abs(sumSettled - IceSpawnLogic.PER_ZONE) < 1e-6).toBe(true)
				local e0, l0 = epicPlus(IceSpawnLogic.onView(b.id, FIXED))
				local e1, l1 = epicPlus(IceSpawnLogic.onView(b.id, fresh))
				local e2, l2 = epicPlus(IceSpawnLogic.onView(b.id, settled))
				-- a fresh zone shows well under half the fixed layout's Epic and Legendary; a zone whose
				-- capped classes are never cracked shows fewer too
				if e1 > e0 / 2 or l1 > l0 / 2 or e2 >= e0 or l2 >= l0 then
					error(`{b.id}: fixed {e0}/{l0}, fresh {e1}/{l1}, settled {e2}/{l2} (Epic/Legendary)`)
				end
				if b.id == birch then
					-- the owner's first zone, fresh and settled (rev 21, owner 2026-12-04: "a Legendary must
					-- mean something"): under half an Epic and one Legendary in 20 views of the zone
					for _, v in { { e1, l1 }, { e2, l2 } } do
						if v[1] < 0.25 or v[1] > 0.5 or v[2] >= 0.05 then
							error(`Birch: {v[1]} Epic, {v[2]} Legendary on view`)
						end
					end
				end
			end
		end
	)

	t.test("a block's footprint never reaches into a gate zone (Codex review 2026-12-04)", function()
		local f = testField()
		local r = 5
		-- centre just outside the entry gate's side edge: the point alone is clear, the footprint is not
		local z = f.origin.Z + f.halfZ - IceSpawnLogic.ENTRY_GATE / 2
		local p = Vector3.new(f.origin.X + IceSpawnLogic.GATE_HALF + 0.1, 0, z)
		t.expect(IceSpawnLogic.inGate(f, p)).toBe(false)
		t.expect(IceSpawnLogic.inGate(f, p, r)).toBe(true)
		local q = Vector3.new(f.origin.X + IceSpawnLogic.GATE_HALF + r + 0.1, 0, z)
		t.expect(IceSpawnLogic.inGate(f, q, r)).toBe(false)
	end)

	t.test("rev 20 field attributes round-trip; an incomplete field is refused", function()
		local field = testField()
		local attrs = IceSpawnLogic.toAttributes(field)
		local back = IceSpawnLogic.fromAttributes(attrs)
		t.expect(back ~= nil).toBe(true)
		t.expect(back).toEqual(field)
		local broken = table.clone(attrs)
		broken.Path2 = nil
		t.expect(IceSpawnLogic.fromAttributes(broken)).toBe(nil)
		local noLandmark = table.clone(attrs)
		noLandmark.Landmark = nil
		t.expect(IceSpawnLogic.fromAttributes(noLandmark)).toBe(nil)
	end)

	t.test("rev 20 position validator: rejects band, gate, sightline, landmark, path, gap and player", function()
		local f = testField()
		local r = 3 -- a Small block's footprint radius
		local function why(class: string, x: number, z: number, others: any?, players: any?): string?
			return IceSpawnLogic.reject(f, class, Vector3.new(x, 0, z), r, others or {}, players or {})
		end
		-- a clear Small spot: entry third, 60 studs off the path, far from the landmark; since rev 28
		-- the zone middle too
		t.expect(why("small", -60, -280)).toBe(nil)
		t.expect(why("small", -60, -400)).toBe(nil)
		-- before the entry buffer, past the exit buffer and beyond the side margin
		t.expect(why("small", -60, IceSpawnLogic.depthZ(f, 0.03))).toBe("band")
		t.expect(why("small", -60, IceSpawnLogic.depthZ(f, 0.95))).toBe("band")
		t.expect(why("small", 110, -280)).toBe("band")
		-- the entry gate zone (|x| < 30 within 34 studs of the entry edge)
		t.expect(why("small", -20, -210)).toBe("gate")
		-- on the path and just beside it (half width 5 + 3 clear + footprint 3)
		t.expect(why("small", 2, -280)).toBe("path")
		t.expect(why("small", -10.5, -280)).toBe("path")
		t.expect(why("small", -11.5, -280)).toBe(nil)
		-- the landmark (radius 20 + 8 clear + footprint) for a Large block in the middle
		local lz = IceSpawnLogic.depthZ(f, 0.52)
		t.expect(why("large", 75, lz)).toBe("landmark")
		t.expect(why("large", 60 + 20 + 8 + r + 1, lz)).toBe(nil)
		-- the corridor in front of the exit barrier for a Core block; beside it (the Core's clearing,
		-- about 36 studs off the axis) is fine
		t.expect(why("core", 20, -570)).toBe("sightline")
		t.expect(why("core", 36, -570)).toBe(nil)
		t.expect(why("core", 80, -570)).toBe(nil)
		-- the class gap: max(own gap, other's gap) between centres
		local small = { { pos = Vector3.new(-60, 0, -280), gap = IceSpawnLogic.band("small").gap } }
		t.expect(why("small", -60, -290, small)).toBe("gap")
		t.expect(why("small", -60, -294, small)).toBe(nil)
		local titan = { { pos = Vector3.new(-60, 0, -280), gap = IceSpawnLogic.band("titan").gap } }
		t.expect(why("small", -60, -298, titan)).toBe("gap") -- 18 < Titan gap 22
		-- a character within footprint + 6 studs
		t.expect(why("small", -60, -280, nil, { Vector3.new(-60, 3, -285) })).toBe("player")
		t.expect(why("small", -60, -280, nil, { Vector3.new(-60, 3, -292) })).toBe(nil)
	end)

	t.test("rev 20 find: candidates stay in the band; a found place is valid and faces the entry", function()
		local f = testField()
		local rng = Random.new(3)
		local lastMean = 0
		for _, c in IceClasses.list do
			local band = IceSpawnLogic.band(c.id)
			-- rev 28: every class from the entry buffer to the exit buffer
			t.expect(band.t0).toBe(IceSpawnLogic.DEPTH_T0)
			t.expect(band.t1).toBe(IceSpawnLogic.DEPTH_T1)
			local sum = 0
			for _ = 1, 2000 do
				local p = IceSpawnLogic.candidate(f, c.id, rng)
				local t0 = IceSpawnLogic.depthOf(f, p)
				if t0 < band.t0 - 1e-6 or t0 > band.t1 + 1e-6 then
					error(`{c.id} candidate at depth {t0} outside {band.t0}-{band.t1}`)
				end
				t.expect(IceSpawnLogic.reject(f, c.id, p, 0, {}, {}) ~= "band").toBe(true)
				sum += t0
			end
			-- bigger classes lean deeper (IceClasses.list runs Small .. Core)
			local mean = sum / 2000
			if mean <= lastMean then
				error(`{c.id} candidates average depth {mean}, not deeper than the previous class`)
			end
			lastMean = mean
		end
		local size = Vector3.new(6, 4, 3)
		local free = function(_cf: CFrame, _size: Vector3): boolean
			return false
		end
		for _, c in IceClasses.list do
			local cf = IceSpawnLogic.find(f, c.id, size, {}, {}, rng, free)
			if not cf then
				error(`{c.id}: no place found in an empty zone`)
			end
			local p = cf.Position
			t.expect(IceSpawnLogic.reject(f, c.id, p, IceSpawnLogic.footprint(size), {}, {})).toBe(nil)
			-- the front (LookVector) faces the entry edge's middle within the +-0.45 rad jitter
			local toEntry = Vector3.new(f.origin.X - p.X, 0, f.origin.Z + f.halfZ - p.Z).Unit
			local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z).Unit
			t.expect(look:Dot(toEntry) >= math.cos(IceSpawnLogic.YAW_JITTER / 2) - 1e-6).toBe(true)
		end
		-- every candidate blocked by the engine query: no place this time
		local blocked = function(_cf: CFrame, _size: Vector3): boolean
			return true
		end
		t.expect(IceSpawnLogic.find(f, "small", size, {}, {}, rng, blocked)).toBe(nil)
		-- the query box: the footprint plus the margin, from above the ground patches to over the top
		local boxCf, boxSize = IceSpawnLogic.queryBox(CFrame.new(10, 0, 20), Vector3.new(4, 3, 2))
		local m = IceSpawnLogic.QUERY_MARGIN
		t.expect(boxSize).toBe(Vector3.new(4 + 2 * m, 4 - IceSpawnLogic.QUERY_FLOOR, 2 + 2 * m))
		t.expect(boxCf.Position).toBe(Vector3.new(10, (IceSpawnLogic.QUERY_FLOOR + 4) / 2, 20))
	end)

	t.test("rev 28 find: the valid candidate with the most room wins, the next one when it is blocked", function()
		local f = testField()
		local function flat(a: Vector3, b: Vector3): number
			return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
		end
		-- room: the nearest other block, each long side counted as a mirrored neighbour
		t.expect(IceSpawnLogic.spread(f, Vector3.new(100, 0, -400), {})).toBe(40)
		t.expect(IceSpawnLogic.spread(f, Vector3.new(100, 0, -400), { { pos = Vector3.new(90, 0, -400), gap = 13 } }))
			.toBe(10)
		local size = Vector3.new(4.8, 4, 4.8)
		local radius = IceSpawnLogic.footprint(size)
		local others = {
			{ pos = Vector3.new(-60, 0, -280), gap = 13 },
			{ pos = Vector3.new(-40, 0, -450), gap = 15 },
			{ pos = Vector3.new(80, 0, -300), gap = 13 },
			{ pos = Vector3.new(-80, 0, -560), gap = 22 },
		}
		local base = Random.new(21)
		-- replay the candidates `find` draws (all of them come before any facing jitter)
		local replay = base:Clone()
		local ranked = {}
		for _ = 1, IceSpawnLogic.TRIES do
			local p = IceSpawnLogic.candidate(f, "small", replay)
			if IceSpawnLogic.reject(f, "small", p, radius, others, {}) == nil then
				table.insert(ranked, { p = p, room = IceSpawnLogic.spread(f, p, others) })
			end
		end
		table.sort(ranked, function(a, b)
			return a.room > b.room
		end)
		t.expect(#ranked >= 2).toBe(true)
		local free = function(_cf: CFrame, _size: Vector3): boolean
			return false
		end
		local cf = IceSpawnLogic.find(f, "small", size, others, {}, base:Clone(), free)
		t.expect(cf ~= nil and flat(cf.Position, ranked[1].p) < 1e-6).toBe(true)
		-- the best place under a prop (the engine query): the next best
		local best = ranked[1].p
		local propAtBest = function(boxCf: CFrame, _size: Vector3): boolean
			return flat(boxCf.Position, best) < 1e-3
		end
		local cf2 = IceSpawnLogic.find(f, "small", size, others, {}, base:Clone(), propAtBest)
		t.expect(cf2 ~= nil and flat(cf2.Position, ranked[2].p) < 1e-6).toBe(true)
	end)

	-- Studio B68-2 (fails every run: "16 Sanctum blocks flagged band"): the Heartwood's field (SCAR-05) rolls
	-- blocks of the Scar's zone (biome "sanctum") into its own slots `inner#n`, so a test that checked every
	-- sanctum block against the Scar's IceField judged the Heartwood's blocks by the Scar's band. Each field
	-- is checked on its own now, as Ice places them (the slot key's prefix, Ice's fieldOf): the zones' fields,
	-- and the Heartwood's tagged field with its clearings (HeartwoodLayout.fieldSpot) against its own area.
	-- Studio B69 also showed "sanctum: 6 large blocks, cap 3": Ice caps a class per field (classCounts by
	-- fieldOf), so the Scar and its Heartwood hold up to 3 large each; the caps are checked per field too.
	t.test("rev 20 live zones: slot blocks at valid random places, caps kept, no starter blocks", function()
		if not RunService:IsRunning() then
			t.skip("needs Play")
		end
		local Ice = require(ServerScriptService.Server.Systems.Ice) :: any
		local world = Workspace:FindFirstChild("World")
		t.expect(world ~= nil).toBe(true)
		local biomes = (world :: Instance):FindFirstChild("Biomes") :: Instance
		local iceFolder = (world :: Instance):FindFirstChild("Ice") :: Instance
		local bad = {}
		type Check = { key: string, zone: string, area: Instance, field: any, slots: number }
		local checks: { Check } = {}
		for _, b in Biomes.list do
			local area = biomes:FindFirstChild(`Biome_{b.id}`) :: Instance
			local fieldFolder = area:FindFirstChild("IceField") :: Instance
			local field = IceSpawnLogic.fromAttributes(fieldFolder:GetAttributes())
			t.expect(field ~= nil).toBe(true)
			table.insert(
				checks,
				{ key = b.id, zone = b.id, area = area, field = field, slots = IceSpawnLogic.PER_ZONE }
			)
		end
		local hwFields = CollectionService:GetTagged(HeartwoodLayout.FIELD_TAG)
		t.expect(#hwFields).toBe(1)
		for _, inst in hwFields do
			local field = IceSpawnLogic.fromAttributes(inst:GetAttributes())
			t.expect(field ~= nil and inst.Parent ~= nil).toBe(true)
			field.keepOut = function(p: Vector3, radius: number): boolean
				return not HeartwoodLayout.fieldSpot(p, radius)
			end
			table.insert(checks, {
				key = HeartwoodLayout.PART,
				zone = HeartwoodLayout.ZONE,
				area = inst.Parent :: Instance,
				field = field,
				slots = HeartwoodLayout.FIELD_BLOCKS,
			})
		end
		local counted = 0
		for _, c in checks do
			local exclude: { Instance } = { iceFolder }
			for _, name in { "Ground", "Path" } do
				local f = c.area:FindFirstChild(name)
				if f then
					table.insert(exclude, f)
				end
			end
			for _, p in Players:GetPlayers() do
				if p.Character then
					table.insert(exclude, p.Character)
				end
			end
			local params = OverlapParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = exclude
			local mine = {}
			local perClass: { [string]: number } = {}
			for _, block in Ice.all() do
				local key = string.match(block.spawnKey, "^([^#]+)#") or block.biome
				if block.kind == "biome" and key == c.key and not block.cracked then
					t.expect(block.biome).toBe(c.zone)
					table.insert(mine, block)
					perClass[block.cls] = (perClass[block.cls] or 0) + 1
				end
			end
			counted += #mine
			if #mine < c.slots - 5 then
				table.insert(bad, `{c.key}: only {#mine} slot blocks`)
			end
			for cls, n in perClass do
				local cap = IceSpawnLogic.cap(c.zone, cls)
				if cap and n > cap then
					table.insert(bad, `{c.key}: {n} {cls} blocks, cap {cap}`)
				end
			end
			for _, block in mine do
				local others = {}
				for _, other in mine do
					if other ~= block then
						table.insert(others, { pos = other.part.Position, gap = IceSpawnLogic.band(other.cls).gap })
					end
				end
				local part = block.part :: BasePart
				local radius = IceSpawnLogic.footprint(part.Size)
				local reason = IceSpawnLogic.reject(c.field, block.cls, part.Position, radius, others, {})
				if reason then
					table.insert(bad, `{c.key} {block.cls} at {part.Position}: {reason}`)
				end
				local bottom = part.CFrame * CFrame.new(0, -part.Size.Y / 2, 0)
				local boxCf, boxSize = IceSpawnLogic.queryBox(bottom, part.Size)
				-- only the built world counts: a pet or a character walking by is not a prop
				for _, hit in Workspace:GetPartBoundsInBox(boxCf, boxSize, params) do
					if hit:IsDescendantOf(c.area) then
						table.insert(bad, `{c.key} {block.cls} at {part.Position} overlaps {hit:GetFullName()}`)
						break
					end
				end
			end
		end
		-- every slot block on view was checked by its own field (none left out by a key no field has)
		local onView = 0
		for _, block in Ice.all() do
			if block.kind == "biome" and not block.cracked then
				onView += 1
			end
		end
		t.expect(counted).toBe(onView)
		-- no starter blocks: nothing at the pens belongs to a player as a "starter"
		for _, block in Ice.all() do
			if block.kind == "starter" then
				table.insert(bad, `starter block {block.id} still spawned`)
			end
		end
		t.expect(Ice.FTUE_STARTERS).toBe(nil)
		t.expect(Ice.respawnStartersForQA).toBe(nil)
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
	end)
end
