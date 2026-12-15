--!strict
-- The hand-made five-star forms (PetParts/FiveStarForms; data written by tools/fivestar/build.py from the
-- Blender scenes). Also runs with the Lune DOM: lune run tools/sim/run_specs.luau --dom FiveStarForms.spec
--   data       every form decodes, fits the part budget and has a Body
--   base       the parts a form keeps are the base's own parts in every variant, and the base has not
--              moved since the import (else re-run tools/fivestar/build.py)
--   lower      stars 1-4, ice and species without a form keep the procedural builds
--   rig        builder wings hinge at their root; no runtime motion group mixes two scene groups
--   motion     every form through the animation audit (AUD-1 rig, AUD-2 states at 30 Hz)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Builder = require(Shared.PetBuilder)
local Forms = require(Shared.PetParts.FiveStarForms)
local PetRig = require(Shared.Logic.PetRig) :: any
local PetAnim = require(Shared.Logic.PetAnim) :: any
local Pets = require(Shared.Config.Pets)
local Audit = require(script.Parent:WaitForChild("PetAnimAudit")) :: any

local MOTION = { "idle", "walk", "run", "celebrate", "celebrateWalk", "startstop", "thawFree", "slide", "hold" }

-- How far (pet space, before the recipe scale) a kept part may sit from where the form's scene had it
-- before the spec calls the import stale (re-run tools/fivestar/build.py after a base form changes).
-- Kit's z-fight guard decides some faces on a float at its threshold, so engines differ by up to
-- 0.24 (2026-12-15: the Lune DOM and tools/sim/world_env, e.g. Pale Cavefish LongFin3's depth).
local DRIFT = 0.3

-- Audit findings the reviewed art makes on purpose (motion test). Rig pairing: the audit pairs arm and
-- wing groups by the centre of their parts and counts limb parts by name, while the game moves each
-- group by its side; nothing else is excused.
local PAIRING: { [string]: string } = {
	acorn_squeak = "the left paw's acorn grows a sapling, so that arm's parts no longer mirror the empty paw",
	pinch_crab = "a fiddler crab: one great claw and one small one",
	lava_crab = "the right claw's new jaw and tooth are named ...R, so the name count differs",
}
-- a longer tail swings its tip further: the shard at the end of the reworked five-star tail (up to 0.64
-- of the size in the celebrate walk; base TailTip 0.44; the owner's Studio check judges it)
local SWING = { species = "arctic_kit", part = "ShardTipB", limit = 0.65 }

local function breathe()
	pcall(function()
		task.wait()
	end)
end

-- PetRig.describe, or under the Lune DOM (no PrimaryPart) the same read from the Body part
local function describe(model: Model): any
	local d = PetRig.describe(model, 1)
	if d then
		return d
	end
	local body = model:FindFirstChild("Body") :: BasePart
	local pivot = body.CFrame * body.PivotOffset
	local parts = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			local rig, set = child:GetAttribute("Rig"), child:GetAttribute("RigSet")
			table.insert(parts, {
				name = child.Name,
				cf = pivot:ToObjectSpace(child.CFrame),
				size = child.Size,
				rig = if type(rig) == "string" then rig else nil,
				set = if type(set) == "string" then set else nil,
			})
		end
	end
	local pivots = {}
	for _, group in PetRig.BUILDER_GROUPS do
		local at = model:GetAttribute("Rig" .. group)
		if typeof(at) == "Vector3" then
			pivots[group] = at
		end
	end
	return { parts = parts, pivots = pivots, height = model:GetAttribute("Height") }
end

local function partsOf(model: Model): { [string]: BasePart }
	local out = {}
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			out[p.Name] = p
		end
	end
	return out
end

local function near(a: Vector3, b: Vector3, tol: number): boolean
	return (a - b).Magnitude <= tol
end

return function(t: any)
	t.test("data: every form decodes within the part budget, with unique names and a Body", function()
		local list = Forms.list()
		t.expect(#list > 0).toBe(true)
		for _, id in list do
			local form = assert(Forms.get(id))
			assert(Pets.byId[id], id)
			assert(#form.parts <= Builder.MAX_PARTS, `{id}: {#form.parts} parts`)
			local seen: { [string]: boolean } = {}
			for _, spec in form.parts do
				assert(not seen[spec.name], `{id}: two parts named {spec.name}`)
				seen[spec.name] = true
				assert(form.groups[spec.group], `{id}/{spec.name}: no motion group {spec.group}`)
				assert(spec.size.X > 0 and spec.size.Y > 0 and spec.size.Z > 0, `{id}/{spec.name}`)
			end
			assert(seen.Body, `{id}: no Body`)
		end
		print(`[FiveStarForms] {#list} imported forms`)
	end)

	t.test("base: the parts a form keeps are the base's own, in every variant; the base has not moved", function()
		local stale, worst = {}, 0
		for _, id in Forms.list() do
			local form = assert(Forms.get(id))
			local k = Builder.speciesScale(id)
			for _, variant in Builder.VARIANTS do
				local base = partsOf(Builder.build(id, variant, { sparkle = false }))
				local five = partsOf(Builder.build(id, variant, { stars = 5, sparkle = false }))
				local shift: Vector3? = nil
				for _, spec in form.parts do
					if not spec.inherited then
						continue
					end
					local b, f = base[spec.name], five[spec.name]
					if not b then
						table.insert(stale, `{id}/{spec.name}: the base no longer makes it`)
						continue
					end
					-- the two models' pivots differ (bounds): the first kept part gives the shift
					local d = b.CFrame.Position - f.CFrame.Position
					shift = shift or d
					if
						not near(d, shift :: Vector3, 1e-3)
						or not near(b.Size, f.Size, 1e-4)
						or not near(b.CFrame.RightVector, f.CFrame.RightVector, 1e-5)
						or not near(b.CFrame.UpVector, f.CFrame.UpVector, 1e-5)
						or f.Color ~= b.Color
						or f.Material ~= b.Material
						or math.abs(f.Transparency - b.Transparency) > 1e-6
						or math.abs(f.Reflectance - b.Reflectance) > 1e-6
						or f.CastShadow ~= b.CastShadow
					then
						table.insert(stale, `{id}/{spec.name} {variant}: not the base part`)
					end
					if variant == "normal" then
						-- the base the form was drawn on: Kit's z-fight guard may grow a face by a step or
						-- two more or less on another engine (a float at its threshold), a redesign moves more
						local off = math.max(
							(b.CFrame.Position / k - spec.cframe.Position).Magnitude,
							(b.Size / k - spec.size).Magnitude
						)
						worst = math.max(worst, off)
						if off > DRIFT or not near(b.CFrame.UpVector, spec.cframe.UpVector, 1e-3) then
							table.insert(stale, `{id}/{spec.name}: the base moved {off} since the import`)
						end
					end
				end
			end
			breathe()
		end
		print(`[FiveStarForms] kept parts: at most {worst} from the base the forms were drawn on`)
		t.expect(table.concat(stale, "\n")).toBe("")
	end)

	t.test("lower: stars 1-4, ice and species without a form keep the procedural builds", function()
		local imported: { [string]: boolean } = {}
		for _, id in Forms.list() do
			imported[id] = true
		end
		for _, sp in Pets.list do
			local base = Builder.build(sp.id, "normal", { sparkle = false })
			local four = Builder.build(sp.id, "normal", { stars = 4, sparkle = false })
			local ice = Builder.build(sp.id, "normal", { stars = 5, tint = Color3.new(0, 0, 0) })
			local five = Builder.build(sp.id, "normal", { stars = 5, sparkle = false })
			local b = partsOf(base)
			for _, model in { four, ice } do
				for name, p in partsOf(model) do
					assert(b[name] and b[name].Size == p.Size, `{sp.id}: {model.Name} {name}`)
					assert(p:GetAttribute(Forms.RIG_SET) == nil, sp.id)
				end
			end
			local sets = 0
			for _, p in partsOf(five) do
				if p:GetAttribute(Forms.RIG_SET) ~= nil then
					sets += 1
				end
			end
			assert((sets > 0) == (imported[sp.id] == true), sp.id)
			for _, m in { base, four, ice, five } do
				m:Destroy()
			end
		end
	end)

	-- A wing the form keeps hinges where the base's does. A reshaped wing keeps its scene's hinge (the
	-- base shoulder); whether it stays on the body as it flaps is the motion test's (detach, tear,
	-- cross, AUD-6). The hinge's distance from a reshaped wing is printed for the Studio check.
	t.test("rig: builder wings keep the base hinge; a wing the form keeps, exactly", function()
		local winged = 0
		local off = {}
		for _, id in Forms.list() do
			local form = assert(Forms.get(id))
			if #form.wings == 0 then
				continue
			end
			winged += 1
			local k = Builder.speciesScale(id)
			local base = Builder.build(id, "normal", { sparkle = false })
			local five = Builder.build(id, "normal", { stars = 5, sparkle = false })
			-- the two models' pivots differ (bounds): a kept part gives the shift
			local kept: string? = nil
			for _, spec in form.parts do
				if spec.inherited then
					kept = spec.name
					break
				end
			end
			local name = assert(kept, id)
			local shift = (base:FindFirstChild(name) :: BasePart).CFrame.Position
				- (five:FindFirstChild(name) :: BasePart).CFrame.Position
			for _, group in form.wings do
				local a = base:GetAttribute("Rig" .. group)
				local b = five:GetAttribute("Rig" .. group)
				assert(typeof(a) == "Vector3" and typeof(b) == "Vector3", `{id} {group}`)
				local all, nearest = true, math.huge
				for _, spec in form.parts do
					if form.groups[spec.group].id ~= group then
						continue
					end
					all = all and spec.inherited
					local part = five:FindFirstChild(spec.name) :: BasePart
					local l = part.CFrame:PointToObjectSpace(b)
					local h = part.Size / 2
					local out = Vector3.new(
						math.max(math.abs(l.X) - h.X, 0),
						math.max(math.abs(l.Y) - h.Y, 0),
						math.max(math.abs(l.Z) - h.Z, 0)
					)
					nearest = math.min(nearest, out.Magnitude)
				end
				if nearest > 0.02 * k then
					table.insert(off, `{id} {group} {math.floor(nearest / k * 1000 + 0.5) / 1000}`)
				end
				if all then
					assert(near(b + shift, a, 2e-3), `{id} {group}: {b + shift} vs {a}`)
				end
			end
			base:Destroy()
			five:Destroy()
		end
		print(`[FiveStarForms] {winged} forms with builder wings; hinge off a reshaped wing: {table.concat(off, ", ")}`)
	end)

	t.test("rig: no runtime motion group mixes parts of two scene motion groups", function()
		local bad, split = {}, {}
		for _, id in Forms.list() do
			local sp = Pets.byId[id]
			local form = assert(Forms.get(id))
			local model = Builder.build(id, "normal", { stars = 5, sparkle = false })
			local d = assert(describe(model))
			local rig = PetRig.build(d.parts, {
				species = id,
				plan = sp.plan,
				family = PetAnim.familyOf(sp),
				pivots = d.pivots,
				height = d.height,
			})
			local scene: { [string]: string } = {}
			for _, spec in form.parts do
				scene[spec.name] = form.groups[spec.group].id
			end
			local owner: { [number]: string } = {}
			local spread: { [string]: { [number]: boolean } } = {}
			for i, p in rig.parts do
				local g = rig.partGroup[i]
				local s = assert(scene[p.name], `{id}: {p.name} is not in the form`)
				if owner[g] and owner[g] ~= s then
					table.insert(bad, `{id}: {rig.groups[g].id} holds {owner[g]} and {s} ({p.name})`)
				end
				owner[g] = s
				spread[s] = spread[s] or {}
				spread[s][g] = true
			end
			for s, gs in spread do
				local ids = {}
				for g in gs do
					table.insert(ids, rig.groups[g].id)
				end
				if #ids > 1 then
					table.sort(ids)
					table.insert(split, `{id} {s}->{table.concat(ids, ",")}`)
				end
			end
			model:Destroy()
		end
		table.sort(split)
		-- a split is the rig's own seeding (a seal's flippers, a new Fluke link): reported, not an error
		print(`[FiveStarForms] scene groups the rig splits further: {table.concat(split, "; ")}`)
		t.expect(table.concat(bad, "\n")).toBe("")
	end)

	t.test("motion: every form through the animation audit (AUD-1 rig, AUD-2 states at 30 Hz)", function()
		local problems, excused = {}, {}
		local runs = 0
		for _, id in Forms.list() do
			local sp = Pets.byId[id]
			local pet = Audit.pet(sp, nil, 5)
			for _, k in Audit.kinds(pet) do
				table.insert(problems, `{id}: {k.part} in a {k.kind} group, wants {k.want} ({k.why})`)
			end
			for _, p in Audit.pairIssues(pet) do
				table.insert(if PAIRING[id] then excused else problems, `{id}: {p.what} {p.a}/{p.b} {p.value}`)
			end
			for _, p in Audit.pierce(pet) do
				table.insert(problems, `{id}: {p.part} pokes out of the body by {p.value}`)
			end
			local prepared = Audit.prepare(pet, 1)
			for _, state in MOTION do
				local r = Audit.run(pet, Audit.STATE[state], 30, { every = 2 }, prepared)
				runs += 1
				for _, d in Audit.defects(r) do
					if d.code == "alias" then
						continue
					end
					local swing = id == SWING.species and d.code == "flyoff" and d.where == SWING.part
					local line = `{id} {state}: {d.code} {d.value} {d.where}`
					table.insert(if swing and d.value <= SWING.limit then excused else problems, line)
				end
				for _, d in Audit.motionIssues(pet, r) do
					table.insert(problems, `{id} {state}: {d.code} {d.value} {d.where}`)
				end
			end
			breathe()
		end
		print(`[FiveStarForms] {runs} motion runs at 30 Hz, {#problems} problems, {#excused} excused:`)
		print(table.concat(excused, "\n"))
		t.expect(table.concat(problems, "\n")).toBe("")
	end)
end
