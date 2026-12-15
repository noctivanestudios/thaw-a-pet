--!strict
-- Five-star anatomy in unscaled pet space. Keep the rig seeds, insignia
-- surfaces and asymmetric spine links of each species intact.
local Kit = require(script.Parent.Kit)
type Ctx = Kit.Ctx
local V, T, R = Kit.V, Kit.T, Kit.R
local box, pair, size = Kit.box, Kit.pair, Vector3.new
local hex = Color3.fromHex
local honey, ivory, mint = hex("FFBA44"), hex("FFF2C5"), hex("71FFE3")
local bloom: { [string]: (Ctx) -> () } = {}

local function part(ctx: Ctx, name: string, index: number?): BasePart
	local key = if index and index > 1 then name .. index else name
	return ctx.model:FindFirstChild(key) :: BasePart
end

-- Refold the current link around its socket so the skin, colour role and
-- joint assignment stay with it. Coordinates are relative to the host.
local function link(p: BasePart, host: CFrame, a: Vector3, b: Vector3, width: number, depth: number?)
	p.CFrame = host * Kit.alongY((a + b) * 0.5, b - a)
	p.Size = size(width, (a - b).Magnitude + width * 0.32, depth or width)
end

-- An amber dragon's long forked feelers sweep down, away from the horns.
function bloom.amberheart_wyrm(ctx: Ctx)
	local h = part(ctx, "Head").CFrame
	pair(function(s)
		local n = if s < 0 then 0 else 2
		local bend = V(s * 1.69, 0.18, 0.99)
		Kit.seg(ctx, "Barbel", honey, h * V(s * 0.72, -0.19, 0.65), h * bend, 0.19)
		Kit.seg(ctx, "BarbelLight", ivory, h * bend, h * V(s * 2.36, -0.62, 0.59), 0.13, "neon")
		link(part(ctx, "Ruff", n + 1), h, V(s * 0.66, 0.18, -0.25), V(s * 1.63, 1.27, -0.8), 0.4, 0.44)
		link(part(ctx, "Ruff", n + 2), h, V(s * 0.69, -0.09, -0.23), V(s * 1.88, 0.45, -0.71), 0.28, 0.38)
	end)
end

-- Open the gill fans like an oyster and grow two streaming ventral fins.
function bloom.pearl_leviathan(ctx: Ctx)
	local h = part(ctx, "Head").CFrame
	pair(function(s)
		local n = if s < 0 then 0 else 3
		for i, endPoint in { V(s * 1.55, 1.86, -1.05), V(s * 2.39, 0.98, -1.25), V(s * 2.53, -0.09, -1.4) } do
			local fin = part(ctx, "HeadFin", n + i)
			link(fin, h, V(s * 0.7, 0.38 - i * 0.16, -0.27), endPoint, 0.46, 0.19)
			fin.Color = if i == 2 then hex("B478EE") else hex("B8F2EC")
		end
		Kit.spikeAt(ctx, "SeaSilk", ivory, h * V(s * 0.69, -0.31, -0.2), V(s, -0.53, -1.27).Unit, h, 2.35, 0.38, "neon")
	end)
end

function bloom.nightveil_kitsune(ctx: Ctx)
	-- Side brushes taper to an upswept point. The central brush keeps
	-- a flat top for its star. Only the outer pair grows a second flame.
	local h = part(ctx, "Head").CFrame
	for _, rec in ctx.recs do
		local p = rec.part
		if string.match(p.Name, "^Tail%d*$") then
			p.Size *= size(1.28, 1, 1.23)
		elseif string.match(p.Name, "^TailTip%d*$") then
			local s = math.sign(p.CFrame.X)
			if s == 0 then
				p.Size *= size(1.16, 1.09, 1.22)
			else
				rec.shape = "wedge"
				local brush = p :: Part
				brush.Shape = Enum.PartType.Wedge
				local inner = p.Name == "TailTip2" or p.Name == "TailTip4"
				if inner then
					p.CFrame += V(s * 0.14, 0.07, 0)
					p.Size *= size(1.08, 1, 1.18)
				else
					p.Size *= size(1.27, 1, 1.35)
				end
				p.CFrame *= R(0, -s * 90, 0)
			end
		end
	end
	pair(function(s)
		local tip = part(ctx, "TailTip", if s < 0 then 1 else 5)
		local n = if s < 0 then 0 else 2
		local at = tip.CFrame * T(0, -0.52, 0.18)
		Kit.wedge(ctx, "Foxfire", hex("D797FF"), at * R(-37, 0, 0) * T(0, 0.57, 0), size(0.45, 1.46, 0.39), "neon")
		link(part(ctx, "Whisker", n + 1), h, V(s * 0.67, -0.16, 0.22), V(s * 1.42, 0.5, -0.29), 0.27, 0.31)
		link(part(ctx, "Whisker", n + 2), h, V(s * 0.72, -0.29, 0.2), V(s * 1.41, -0.14, -0.29), 0.23, 0.24)
	end)
end

-- Replace the upright prongs with wide, swept ember horns. The long
-- terminal spike sits past the tail's last joint, clear of the wing beat.
function bloom.obsidian_drake(ctx: Ctx)
	local h = part(ctx, "Head").CFrame
	pair(function(s)
		local n = if s < 0 then 0 else 2
		local bend = V(s * 1.58, 1.03, 0.05)
		link(part(ctx, "Horn", n + 1), h, V(s * 0.37, 0.48, 0.02), bend, 0.48, 0.57)
		link(part(ctx, "Horn", n + 2), h, bend, V(s * 1.85, 2.13, -0.37), 0.31, 0.39)
	end)
	local tail = part(ctx, "Tail", 2)
	Kit.spikeAt(
		ctx,
		"Cinder",
		hex("FF5628"),
		tail.CFrame.Position,
		V(0, 0.6, -1).Unit,
		CFrame.identity,
		1.45,
		0.59,
		"neon"
	)
end

-- Three-piece hooked horns draw a broad anvil silhouette.
function bloom.anvil_bull(ctx: Ctx)
	local h = part(ctx, "Head").CFrame
	pair(function(s)
		local n = if s < 0 then 0 else 2
		local bend = V(s * 1.98, 0.54, 0.24)
		local top = V(s * 2.39, 1.62, 0.21)
		link(part(ctx, "Horn", n + 1), h, V(s * 0.52, 0.26, 0.08), bend, 0.63, 0.74)
		link(part(ctx, "Horn", n + 2), h, bend, top, 0.49)
		Kit.spikeAt(ctx, "GildedHook", honey, h * top, V(-s, 0.52, 0.19).Unit, h, 1.13, 0.42, "neon")
	end)
end

-- Glowing spore pods on a fully unfurled, scalloped fungal hood.
function bloom.myco_basilisk(ctx: Ctx)
	local h = part(ctx, "Head").CFrame
	pair(function(s)
		local n = if s < 0 then 0 else 3
		for i, v in { V(s * 1.46, 1.66, -0.66), V(s * 2.15, 0.72, -0.59), V(s * 1.93, -0.45, -0.6) } do
			link(part(ctx, "Frill", n + i), h, V(s * 0.58, 0.24 - 0.1 * i, -0.31), v, 0.55, 0.3)
			local pod = part(ctx, "Spore", n + i)
			pod.CFrame = h * CFrame.new(v) * R(0, 0, 45)
			pod.Size = size(0.36, 0.36, 0.39)
		end
		Kit.wedge(ctx, "Gill", hex("C45CCC"), h * T(s * 1.22, 0.43, -0.74) * R(0, 0, -s * 24), size(0.97, 1.58, 0.41))
	end)
end

-- A fruiting pair of large toadstools, with one shared gill shelf.
function bloom.spore_dragon(ctx: Ctx)
	local h = part(ctx, "Head").CFrame
	pair(function(s)
		local i = if s < 0 then 1 else 2
		local cap = V(s * 0.97, 1.69, 0.04)
		link(part(ctx, "Horn", i), h, V(s * 0.32, 0.38, 0.05), cap, 0.38, 0.41)
		local at = h * CFrame.new(cap) * R(6, 0, -s * 20)
		local brim, crown = part(ctx, "MushroomCap", i), part(ctx, "MushroomCapCore", i)
		brim.CFrame, brim.Size = at, size(1.72, 0.39, 1.44)
		crown.CFrame, crown.Size = at * T(0, 0.24, 0), size(1.07, 0.74, 1.12)
	end)
	box(ctx, "GillShelf", ivory, h * T(0, 0.8, 0.03), size(1.72, 0.24, 0.84), "neon")
end

-- Aurora rays branch from low, widely bowed antlers.
function bloom.aurora_reindeer(ctx: Ctx)
	local h = part(ctx, "Head").CFrame
	pair(function(s)
		local n = if s < 0 then 0 else 2
		local bend = V(s * 1.37, 1.64, -0.23)
		link(part(ctx, "Antler", n + 1), h, V(s * 0.34, 0.43, -0.21), bend, 0.37)
		link(part(ctx, "Antler", n + 2), h, bend, V(s * 2.31, 2.13, -0.43), 0.28)
		link(part(ctx, "AntlerTine", n + 1), h, V(s * 0.91, 1.12, -0.24), V(s * 0.55, 2.62, 0.23), 0.23)
		link(part(ctx, "AntlerTine", n + 2), h, bend, V(s * 1.35, 3.25, -0.01), 0.24)
		Kit.spikeAt(
			ctx,
			"Aurora",
			hex("FFA0EC"),
			h * V(s * 2.21, 2.07, -0.42),
			V(s * 0.43, 1, -0.13).Unit,
			h,
			1.05,
			0.28,
			"neon"
		)
	end)
end
-- Glacial horns curl out and away from the eyes, with blades of hoarfrost
-- along the jaw. The gems on the back stay clear of the rising wing arms.
function bloom.ice_wyvern(ctx: Ctx)
	local h = part(ctx, "Head").CFrame
	pair(function(s)
		local n = if s < 0 then 0 else 2
		local bend = V(s * 0.86, 0.91, -0.14)
		link(part(ctx, "Horn", n + 1), h, V(s * 0.23, 0.31, -0.07), bend, 0.31, 0.37)
		link(part(ctx, "Horn", n + 2), h, bend, V(s * 0.69, 1.95, -0.21), 0.21, 0.31)
		Kit.spikeAt(ctx, "RimeFin", mint, h * V(s * 0.46, -0.02, -0.11), V(s, 0.28, -0.47).Unit, h, 1.08, 0.34, "neon")
	end)
end

-- The saddle unfolds into two dark starry sails, with long pink streamers.
function bloom.dream_tapir(ctx: Ctx)
	local saddle = part(ctx, "Saddle").CFrame
	pair(function(s)
		local i = if s < 0 then 1 else 2
		local n = (i - 1) * 2
		local panel = part(ctx, "NightSky", i)
		local at = saddle * T(s * 1.38, 1.04, 0) * R(15, 0, -s * 34)
		panel.CFrame, panel.Size = at, size(0.42, 2.52, 1.42)
		for j = 1, 2 do
			local star = part(ctx, "Star", n + j)
			star.CFrame = at * T(s * 0.22, if j == 1 then 0.53 else -0.23, if j == 1 then 0.16 else -0.33) * R(45, 0, 0)
			star.Size *= 1.52
			local tassel = part(ctx, "Tassel", n + j)
			tassel.CFrame = at * T(0, 0.44 - j * 0.55, -1.05) * R(-28, 0, 0)
			tassel.Size = size(0.24, 0.26, 1.21)
		end
		box(ctx, "MoonEdge", hex("FFA3D5"), at * T(0, 0, 0.7), size(0.46, 2.63, 0.19), "neon")
	end)
end

-- Curling sun ribbons rise behind the sitter's ears and frame its face.
function bloom.golden_monkey(ctx: Ctx)
	local b = part(ctx, "Body").CFrame
	local h = part(ctx, "Head").CFrame
	pair(function(s)
		local i = if s < 0 then 1 else 2
		local elbow = V(s * 1.81, 1.46, -0.44)
		Kit.seg(ctx, "Sunray", hex("15568B"), b * V(s * 0.5, 0.31, -0.38), b * elbow, 0.35)
		Kit.seg(ctx, "Sunray", honey, b * elbow, b * V(s * 2.1, 2.65, -0.17), 0.26, "neon")
		link(part(ctx, "Plume", i), h, V(s * 0.26, 0.76, 0), V(s * 0.74, 1.88, -0.29), 0.34, 0.42)
		link(part(ctx, "PlumeTip", i), h, V(s * 0.74, 1.88, -0.29), V(s * 1.3, 2.24, -0.54), 0.24, 0.28)
	end)
	box(ctx, "SunHeart", ivory, b * T(0, 0.08, 0.94) * R(0, 0, 45), size(0.21, 0.21, 0.11), "neon")
end

-- A high flared mantle rises up beside the crown. Its lower folds frame
-- the eyes and keep the original clasps on the front of the fabric.
function bloom.crowned_slime(ctx: Ctx)
	local b = part(ctx, "Body").CFrame
	pair(function(s)
		local i = if s < 0 then 1 else 2
		local robe = part(ctx, "Mantle", i)
		local at = b * T(s * 1.54, 0.46, -0.04) * R(0, 0, -s * 27)
		robe.CFrame, robe.Size = at, size(0.58, 2.35, 1.96)
		local clasp = part(ctx, "Clasp", i)
		clasp.CFrame = at * T(0, 0.22, 0.99) * R(0, 0, 45)
		clasp.Size *= 1.34
		Kit.wedge(ctx, "RoyalFold", honey, at * T(0, 1.35, 0) * R(0, s * 90, 0), size(1.75, 1.1, 0.61), "shiny")
	end)
end

-- Wind-up key with two opposed lobes and an exposed, luminous flywheel.
function bloom.clockwork_centipede(ctx: Ctx)
	local b = part(ctx, "Body").CFrame
	local h = part(ctx, "Head").CFrame
	local shaft = part(ctx, "KeyShaft")
	shaft.CFrame, shaft.Size = b * T(0, 0.89, 0), size(0.29, 1.22, 0.31)
	pair(function(s)
		local i = if s < 0 then 1 else 2
		local lobe = part(ctx, "KeyBow", i)
		lobe.CFrame = b * T(s * 0.56, 1.59, 0) * R(0, 0, 45)
		lobe.Size = size(0.92, 0.92, 0.38)
		local endPoint = V(s * 1.47, 1.03, -0.06)
		link(part(ctx, "Antenna", i), h, V(s * 0.29, 0.29, 0.28), endPoint, 0.19)
		local light = part(ctx, "AntennaTip", i)
		light.CFrame = h * CFrame.new(endPoint) * R(0, 0, 45)
		light.Size = size(0.57, 0.57, 0.36)
	end)
	box(ctx, "Flywheel", hex("282045"), b * T(0, 0.91, 0) * R(45, 0, 0), size(0.79, 0.63, 0.63), "shiny")
	if #ctx.recs < 40 then
		box(ctx, "FlywheelHub", mint, b * T(0, 0.91, 0), size(0.99, 0.37, 0.37), "neon")
	end
end

-- The tiny sapling becomes a spreading autumn canopy, its lower boughs
-- carrying a second tier of illuminated foliage.
function bloom.lumenbark_bear(ctx: Ctx)
	local b = part(ctx, "Body").CFrame
	pair(function(s)
		local i = if s < 0 then 1 else 2
		link(part(ctx, "Branch", i), b, V(0, 2.67, -0.78), V(s * 1.68, 3.3, -0.68), 0.34, 0.43)
		local canopy = b * T(s * 1.65, 3.43, -0.68) * R(0, 0, s * 24)
		local leaf = part(ctx, "Leaf", i + 1)
		leaf.CFrame, leaf.Size = canopy, size(1.71, 1.41, 1.51)
		local light = part(ctx, "LeafTip", i + 1)
		light.CFrame = canopy * T(s * 0.55, 0.75, 0) * R(0, 0, 45)
		box(ctx, "Sap", hex("53DCB2"), canopy * T(s * 0.11, -0.77, 0.19) * R(0, 0, 45), size(0.66, 0.66, 0.73), "neon")
	end)
end

return function(ctx: Ctx)
	local recipe = bloom[ctx.speciesId]
	if recipe then
		recipe(ctx)
	end
end
