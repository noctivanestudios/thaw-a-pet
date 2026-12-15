--!strict
-- The pet in an ice block is the species' own shape at every distance (spec rev 127). Offline in Lune
-- with the DOM (`lune run tools/sim/run_specs.luau --dom IceSilhouette.spec`) and in Studio.
--
-- Owner 2026-12-06: "І коли здалеку я підбігав до криги, то силует пета в ній змінився. Це треба
-- поправити" (when I ran up to the ice from far away, the pet's silhouette in it changed; fix it).
-- Root cause: rev 48's level of detail drew a block farther than 90 studs with its body plan's generic
-- Shared/Silhouette (6-9 parts, one of four shapes) and swapped the species' PetBuilder model in when
-- the camera came within 90 studs; the ice is translucent, so the swap showed. The earlier fix (owner
-- 2026-12-04, "the pet shrinks as I walk up") only stretched the generic shape to the pet's box, so
-- the box matched but the outline did not. Now Shared/IcePet draws every block's pet, it takes no
-- camera or distance, and IceController never swaps it (docs/notes/SILHOUETTE-LOD.md has the budget).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetsConfig = require(Shared.Config.Pets) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Variants = require(Shared.Config.Variants) :: any
local PetLook = require(Shared.Logic.PetLook) :: any
local PetLogic = require(Shared.Logic.PetLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local IceLodLogic = require(Shared.Logic.IceLodLogic) :: any
local PetBuilder = require(Shared.PetBuilder) :: any
local PetDisplay = require(Shared.PetDisplay) :: any
local IcePet = require(Shared.IcePet) :: any
local Silhouette = require(Shared.Silhouette) :: any

local SIZES = { 0.8, 1.0, 1.6, 2.6 }
local EPS = 1e-4

local function partsByName(m: Instance): { [string]: BasePart }
	local out: { [string]: BasePart } = {}
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			out[d.Name] = d
		end
	end
	return out
end

local function sameFrame(a: CFrame, b: CFrame): boolean
	return (a.Position - b.Position).Magnitude < EPS
		and a.XVector:Dot(b.XVector) > 1 - EPS
		and a.YVector:Dot(b.YVector) > 1 - EPS
		and a.ZVector:Dot(b.ZVector) > 1 - EPS
end

return function(t: any)
	t.test(
		"rev 211: ice preserves every anatomical part and omits only flat eye paint (every species, size, look)",
		function()
			t.expect(#PetsConfig.list).toBe(#PetsConfig.NUMBERED) -- every species (rev 148: 152; rev 159: 151)
			local cases, bad = 0, {}
			local seen: { [string]: number } = {}
			for i, sp in PetsConfig.list do
				for j, sz in SIZES do
					-- every species at every size; the variant look cycles, so each look meets every size
					local va = Variants.ids[(i + j) % #Variants.ids + 1]
					seen[va] = (seen[va] or 0) + 1
					local size = IceLogic.blockFor(sp.biome, { sp = sp.id, sz = sz })
					local block = CFrame.new(20 * i, size.Y / 2, 0) * CFrame.Angles(0, 0.3 * j, 0)
					local ice, n = IcePet.build(block, size, { sp = sp.id, sz = sz, va = va })
					t.expect(ice ~= nil).toBe(true)
					-- the pet after the thaw (the runner), in the pose it holds inside the block (a moth mid-block,
					-- IceLogic.MIDAIR)
					local rec = { sp = sp.id, sz = sz, va = va, stars = 1 }
					local look = PetLook.describe(rec, "ice")
					local running = PetLook.describe(rec, "runner")
					-- Compare at the instant of thaw, before giant growth. Both must have
					-- exactly the same geometry at equal scale, including all variant parts.
					if PetLogic.isGiant(sp.id) then
						-- Huge guardians meet their frozen dimensions at the maximum roll.
						t.expect(running.scale >= look.scale - 1e-6).toBe(true)
						running.scale = look.scale
					else
						t.expect(running.scale).toBe(look.scale)
					end
					local runner = PetDisplay.model(running, {
						cframe = IceLodLogic.face(block, size, IceLogic.petLift(sp.id, sz, size)),
						name = "Runner",
					})
					local a, b = partsByName(ice), partsByName(runner)
					local count = 0
					local why: string? = nil
					for name, p in a do
						count += 1
						local q = b[name]
						if not q then
							why = `{name} only in the ice`
						elseif (p.Size - q.Size).Magnitude > EPS or not sameFrame(p.CFrame, q.CFrame) then
							why = `{name} differs`
						elseif p.Color ~= look.tint then
							why = `{name} not in the ice tint` -- one flat dark silhouette (R2)
						end
					end
					for name in b do
						local paint = string.gsub(name, "%d+$", "")
						local eyePaint = paint == "Eye" or paint == "EyeShine" or paint == "EyeLid" or paint == "Pupil"
						if eyePaint and not sp.p.eye then
							if a[name] then
								why = `{name} retained in flat tint`
							end
						elseif not a[name] then
							why = `{name} missing from the ice`
						end
					end
					if count ~= n or n ~= ice:GetAttribute("PartCount") then
						why = `part count {count} / {n} / {ice:GetAttribute("PartCount")}`
					end
					if why then
						table.insert(bad, `{sp.id} {va} sz {sz}: {why}`)
					end
					cases += 1
					ice:Destroy()
					runner:Destroy()
				end
			end
			if #bad > 0 then
				error(
					`{#bad} of {cases} ice pets differ from the thawed pet: {table.concat(
						bad,
						"; ",
						1,
						math.min(#bad, 6)
					)}`
				)
			end
			t.expect(cases).toBe(#PetsConfig.NUMBERED * 4) -- every species x 4 sizes (rev 148: 152 x 4; rev 159: 151 x 4)
			for _, va in Variants.ids do
				t.expect((seen[va] or 0) > 0).toBe(true)
			end
		end
	)

	t.test("rev 127: no distance input and no hidden state, so no swap and no flicker", function()
		-- IcePet.build takes the block and its prize only: building the same block again (as a camera
		-- walking away and back would) gives the same model; and an unknown species draws no pet
		local sp = PetsConfig.list[37]
		local size = IceLogic.blockFor(sp.biome, { sp = sp.id, sz = 1.6 })
		local block = CFrame.new(4, size.Y / 2, -9) * CFrame.Angles(0, 1.1, 0)
		local one = IcePet.build(block, size, { sp = sp.id, sz = 1.6, va = "golden" })
		local two = IcePet.build(block, size, { sp = sp.id, sz = 1.6, va = "golden" })
		local a, b = partsByName(one), partsByName(two)
		for name, p in a do
			local q = b[name] :: BasePart?
			if not q then
				error(`{name} missing from the second build`)
			end
			t.expect((p.Size - q.Size).Magnitude < EPS and sameFrame(p.CFrame, q.CFrame)).toBe(true)
		end
		t.expect(one:GetAttribute("Lod")).toBe(nil) -- rev 48's tier mark is gone
		local none, n = IcePet.build(block, size, { sp = "no_such_pet" })
		t.expect(none).toBe(nil)
		t.expect(n).toBe(0)
		-- bad replicated attributes fall back to size 1 and the normal look (PetLook.describe)
		local fallback = IcePet.build(block, size, { sp = sp.id, sz = 0 / 0, va = 42 })
		t.expect(fallback ~= nil).toBe(true)
		t.expect(fallback:GetAttribute("Variant")).toBe("normal")
		-- offline only (Lune reads the source): IceController draws every pet through IcePet and has no
		-- other pet model, generic silhouette or swap left to show at a distance
		local fs: any = nil
		pcall(function()
			fs = (require :: any)("@lune/fs")
		end)
		if fs then
			local code = fs.readFile("src/client/Controllers/IceController.luau")
			t.expect(string.find(code, "IcePet.build(", 1, true) ~= nil).toBe(true)
			for _, banned in
				{ "Shared.Silhouette", "Silhouette.build", "PetDisplay.model", "PetBuilder.build", "swap(" }
			do
				if string.find(code, banned, 1, true) then
					error(`IceController uses {banned}: the ice pet must be IcePet's at every distance (rev 127)`)
				end
			end
		end
	end)

	t.test("budget (GAME_SPEC §13 rev 127): every block fits one frame; zone totals at their 36-block cap", function()
		-- the measure behind the choice (docs/notes/SILHOUETTE-LOD.md, tools/sim/ice_lod_probe.luau):
		-- every species' own shape at most PetBuilder.MAX_PARTS, so one block (shell + pet) is one
		-- frame's work, and a zone of 36 blocks of its own species averages at most 1,250 parts
		-- (2026-12-06: Pine the most, 1,178; a higher cap is a GAME_SPEC §13 revision)
		t.expect(IceLodLogic.FULL_ESTIMATE).toBe(PetBuilder.MAX_PARTS)
		t.expect(IceLodLogic.SHELL_PARTS + PetBuilder.MAX_PARTS <= IceLodLogic.FRAME_BUDGET).toBe(true)
		local sum: { [string]: number } = {}
		local count: { [string]: number } = {}
		local worst = 0
		for _, sp in PetsConfig.list do
			local m = PetBuilder.build(sp.id, "normal", { tint = Color3.new(0, 0, 0), sparkle = false })
			local n = m:GetAttribute("PartCount") :: number
			m:Destroy()
			t.expect(n <= PetBuilder.MAX_PARTS).toBe(true)
			worst = math.max(worst, n)
			sum[sp.biome] = (sum[sp.biome] or 0) + n
			count[sp.biome] = (count[sp.biome] or 0) + 1
		end
		t.expect(IceLodLogic.cost(worst) <= IceLodLogic.FRAME_BUDGET).toBe(true)
		for _, biome in Biomes.list do
			local mean = sum[biome.id] / count[biome.id]
			local zone = 36 * (IceLodLogic.SHELL_PARTS + mean)
			if zone > 1250 then
				error(
					`{biome.id}: 36 blocks of its species average {math.floor(zone)} parts (cap 1,250, GAME_SPEC §13)`
				)
			end
		end
	end)

	t.test("the generic stand-in keeps its shape under a uniform scale (follower stand-in, runner fallback)", function()
		for _, plan in { "quad", "owl", "bird", "fish" } do
			local one = Silhouette.layout(plan, 1)
			local two = Silhouette.layout(plan, 2)
			t.expect(#one).toBe(#two)
			for i, p in one do
				local q = two[i]
				t.expect((q.size - p.size * 2).Magnitude < 1e-5).toBe(true)
				t.expect((q.cf.Position - p.cf.Position * 2).Magnitude < 1e-5).toBe(true)
				t.expect(q.cf.LookVector:Dot(p.cf.LookVector) > 1 - 1e-6).toBe(true)
				t.expect(q.cf.UpVector:Dot(p.cf.UpVector) > 1 - 1e-6).toBe(true)
			end
			t.expect(#one <= 9).toBe(true)
		end
		-- the generic shapes at scale 1 (unchanged art): quad 2.2 across, 4.4 tall, 5.55 long
		local lo, hi = Silhouette.bounds("quad", 1)
		local ext = hi - lo
		t.expect(math.abs(ext.X - 2.2) < 1e-5 and math.abs(ext.Y - 4.4) < 1e-5 and math.abs(ext.Z - 5.55) < 1e-5)
			.toBe(true)
		-- a turned piece keeps its turn: the flyer's left wing, 25 degrees
		for _, p in Silhouette.layout("bird", 1) do
			if p.name == "WingL" then
				local want = CFrame.new(-1.6, 2.3, 0) * CFrame.Angles(0, 0, math.rad(25))
				t.expect((p.cf.Position - want.Position).Magnitude < 1e-5).toBe(true)
				t.expect(p.cf.RightVector:Dot(want.RightVector) > 1 - 1e-6).toBe(true)
				t.expect((p.size - Vector3.new(2.0, 0.3, 1.6)).Magnitude < 1e-5).toBe(true)
			end
		end
	end)
end
