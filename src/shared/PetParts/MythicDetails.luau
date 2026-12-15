--!strict
-- Mythic ornament follows the host part's frame before the common pivot,
-- variant and evolution passes. The two full dragon rigs retain their panels.
local Kit = require(script.Parent.Kit)
type Ctx = Kit.Ctx
type Rec = Kit.Rec
local T, R = Kit.T, Kit.R
local size = Vector3.new
local box, pair = Kit.box, Kit.pair
local hex = Color3.fromHex
local honey, ivory, midnight = hex("FFBA44"), hex("FFF2C5"), hex("282045")
local mint, sky, rose = hex("71FFE3"), hex("6CE9FF"), hex("FF7BB7")
local details: { [string]: (Ctx) -> () } = {}

local function part(ctx: Ctx, name: string): BasePart
	return ctx.model:FindFirstChild(name) :: BasePart
end

local function tint(r: Rec, c: Color3, glow: boolean?)
	r.part.Color = c
	if glow then
		r.finish = "neon"
		r.part.Material = Enum.Material.Neon
	end
end

local function kind(r: Rec): string
	return (string.gsub(r.part.Name, "%d+$", ""))
end

-- Set a jewel into a cheek or flank, with its thickness along the X axis.
local function inlay(ctx: Ctx, p: BasePart, name: string, c: Color3, y: number, f: number, d: number)
	pair(function(s)
		box(ctx, name, c, p.CFrame * T(p.Size.X * 0.5 * s, y, f) * R(45, 0, 0), size(0.13, d, d), "neon")
	end)
end

-- These plates must ride individual bends of the spine. As in the base
-- serpent plans, left and right are measured locally on the winding body.
local function scales(ctx: Ctx, c: Color3)
	for _, name in { "Seg2", "Body", "Seg6" } do
		local p = part(ctx, name)
		local d = p.Size.Y * 0.35
		pair(function(s)
			local plate =
				box(ctx, "Scale", c, p.CFrame * T(s * p.Size.X * 0.5, 0, 0) * R(45, 0, 0), size(0.125, d, d), "neon")
			Kit.oneSided("winding_body", { plate })
		end)
	end
end

function details.amberheart_wyrm(ctx: Ctx)
	local h = part(ctx, "Head")
	scales(ctx, honey)
	pair(function(s)
		for i = 1, 2 do
			box(
				ctx,
				"Ruff",
				if i == 1 then honey else ivory,
				h.CFrame * T(s * (0.87 + 0.08 * i), 0.48 - i * 0.33, -0.25) * R(18, 0, -s * (34 + 16 * i)),
				size(0.29, 0.92, 0.37)
			)
		end
	end)
	box(ctx, "Sunseal", ivory, h.CFrame * T(0, 0.44, 0.83) * R(0, 0, 45), size(0.32, 0.32, 0.14), "neon")
end

function details.pearl_leviathan(ctx: Ctx)
	scales(ctx, ivory)
	local cap = part(ctx, "HeadCap")
	pair(function(s)
		box(
			ctx,
			"Pearl",
			hex("B478EE"),
			cap.CFrame * T(s * 0.51, 0.18, 0.29) * R(0, 0, 45),
			size(0.3, 0.3, 0.34),
			"neon"
		)
	end)
	box(ctx, "Pearl", ivory, cap.CFrame * T(0, 0.34, 0.29) * R(0, 0, 45), size(0.53, 0.53, 0.46), "neon")
end

function details.nightveil_kitsune(ctx: Ctx)
	local h = part(ctx, "Head")
	pair(function(s)
		box(
			ctx,
			"Whisker",
			hex("D797FF"),
			h.CFrame * T(s * 0.91, -0.18, 0.18) * R(17, 0, s * 24),
			size(0.61, 0.15, 0.29),
			"neon"
		)
		box(ctx, "Whisker", "s", h.CFrame * T(s * 0.9, -0.38, 0.1) * R(17, 0, s * 6), size(0.51, 0.13, 0.31))
	end)
	for _, r in ctx.recs do
		if kind(r) == "TailTip" then
			local wide = r.part.Name == "TailTip" or r.part.Name == "TailTip5"
			tint(r, if wide then hex("8672FF") else hex("FFAFE2"), wide)
		end
	end
end

-- Recut the two existing membrane bays around the original shoulder.
-- The leading spar runs to a point beyond the wrist. A diagonal strut
-- follows the pointed outer bay, leaving clear air under the tip.
local function flight(ctx: Ctx, ice: boolean)
	if not ctx.rigs.WingR then
		return
	end
	local span = if ice then 3.63 else 3.19
	local wrist = span * (if ice then 0.54 else 0.51)
	local depth = if ice then 1.65 else 1.82
	local frame =
		Kit.wingFrame(ctx.rigs.WingR, 1, if ice then Kit.spread(37, 28) else Kit.spread(22, 39), size(0, -0.8, 0.63))
	local function fit(p: BasePart, cf: CFrame, dimensions: Vector3)
		p.CFrame = if p:GetAttribute(Kit.RIG) == "WingR" then cf else Kit.mirror(cf)
		p.Size = dimensions
	end
	for _, rec in ctx.recs do
		local p = rec.part
		local k = kind(rec)
		local outside = string.match(p.Name, "[24]$") ~= nil
		if k == "WingArm" then
			fit(p, frame * T(span / 2, 0, 0), size(span + 0.22, 0.21, Kit.WING_BONE))
		elseif k == "WingSkin" and not outside then
			local inner = if ice then depth else depth * 0.66
			fit(p, frame * T(wrist / 2, -inner / 2, 0), size(wrist, inner, Kit.WING_PANEL))
		elseif k == "WingSkin" then
			local y, z = -frame.YVector, -frame.XVector
			local at = frame * Kit.V((wrist + span) / 2, -depth / 2, 0)
			rec.shape = "wedge"
			local panel = p :: Part
			panel.Shape = Enum.PartType.Wedge
			fit(p, CFrame.fromMatrix(at, y:Cross(z), y, z), size(Kit.WING_PANEL, depth, span - wrist))
		elseif k == "WingFinger" and not outside then
			fit(p, frame * T(wrist, -depth * 0.61, 0), size(0.16, depth * 1.25, Kit.WING_STRUT))
		elseif k == "WingFinger" then
			local d = Kit.V(span - wrist, depth, 0)
			local cf = Kit.alongY(Kit.V((wrist + span) / 2, -depth / 2, 0), d)
			fit(p, frame * cf, size(0.14, d.Magnitude + 0.08, 0.15))
		elseif k == "WingClaw" then
			local cf = frame * T(wrist, 0.23, 0) * R(0, 90, 0)
			fit(p, cf, size(0.24, 0.48, 0.37))
		end
	end
end

function details.obsidian_drake(ctx: Ctx)
	flight(ctx, false)
	for _, r in ctx.recs do
		local k, p = kind(r), r.part
		if k == "WingSkin" then
			tint(r, if r.shape == "wedge" then hex("FF5628") else hex("B02141"))
		elseif k == "Horn" then
			tint(r, if p.Size.X < 0.25 then ivory else honey, true)
			p.Size *= size(1.13, 1.13, 1.13)
		elseif k == "BackPlate" then
			p.Size *= size(1.36, 1.28, 1)
			tint(r, honey, true)
		elseif k == "WingClaw" then
			tint(r, ivory, true)
		end
	end
end

function details.anvil_bull(ctx: Ctx)
	local b = part(ctx, "Body")
	local bronze = hex("B76335")
	pair(function(s)
		box(ctx, "Pauldron", midnight, b.CFrame * T(s * 1.03, 0.37, 0.64) * R(0, 0, s * 8), size(0.45, 0.84, 1.17))
		box(ctx, "Rivet", honey, b.CFrame * T(s * 1.26, 0.38, 0.64) * R(45, 0, 0), size(0.14, 0.43, 0.43), "neon")
	end)
	for i = 1, #ctx.recs do
		local r = ctx.recs[i]
		if kind(r) == "Leg" then
			local p = r.part
			box(ctx, "Foot", bronze, p.CFrame * T(0, -p.Size.Y / 2 + 0.16, 0.04), size(0.78, 0.32, 0.82))
		end
	end
	box(ctx, "Yoke", bronze, b.CFrame * T(0, 0.87, 0.64), size(1.9, 0.27, 0.69))
	box(ctx, "Yoke", honey, b.CFrame * T(0, 1, 0.64), size(1.6, 0.1, 0.34), "neon")
end

function details.myco_basilisk(ctx: Ctx)
	local h = part(ctx, "Head")
	pair(function(s)
		for i = 1, 3 do
			local r = R(14, 0, -s * (22 + 26 * i))
			box(
				ctx,
				"Frill",
				if i == 2 then rose else hex("9044BC"),
				h.CFrame * T(s * 0.98, 0.4 - i * 0.17, -0.31) * r,
				size(0.31, 0.91, 0.24)
			)
			box(
				ctx,
				"Spore",
				if i == 2 then ivory else honey,
				h.CFrame * T(s * 0.98, 0.4 - i * 0.17, -0.31) * r * T(0, 0.46, 0),
				size(0.18, 0.21, 0.2),
				"neon"
			)
		end
	end)
end

function details.spore_dragon(ctx: Ctx)
	for _, r in ctx.recs do
		local k, p = kind(r), r.part
		-- Widen the opening between the fans. At full five-star lift the
		-- inside triangles otherwise meet during the celebration beat.
		local group = p:GetAttribute(Kit.RIG)
		if group == "WingL" or group == "WingR" then
			local pivot = CFrame.new(ctx.rigs[group])
			local sign = if group == "WingL" then -1 else 1
			local localCF = pivot:ToObjectSpace(p.CFrame)
			p.CFrame = pivot * R(0, -sign * 23, -sign * 4) * CFrame.new(localCF.Position * 1.21) * localCF.Rotation
			p.Size *= 1.21
		end
		if k == "CapSpot" or k == "WingCovert" then
			tint(r, ivory, true)
		elseif k == "MushroomCap" then
			p.Size *= size(1.13, 1.13, 1.23)
			tint(r, hex("E42D78"))
		elseif k == "MushroomCapCore" then
			p.Size *= size(1, 1.44, 1)
			tint(r, hex("FF8AA1"))
		elseif k == "WingSkin" then
			tint(r, if r.shape == "wedge" then hex("A83791") else rose)
		end
	end
end

function details.aurora_reindeer(ctx: Ctx)
	local b = part(ctx, "Body")
	for i, c in { sky, mint, hex("FFA0EC") } do
		inlay(ctx, b, "PolarStar", c, if i == 2 then 0.22 else -0.04, 0.57 - 0.56 * i, if i == 2 then 0.39 else 0.23)
	end
	local n = part(ctx, "Neck")
	box(ctx, "Collar", midnight, n.CFrame * T(0, -0.07, 0), size(0.89, 0.24, 0.89))
	box(ctx, "Bell", honey, n.CFrame * T(0, -0.19, 0.48) * R(0, 0, 45), size(0.34, 0.34, 0.24))
	box(ctx, "BellLight", mint, n.CFrame * T(0, -0.19, 0.61) * R(0, 0, 45), size(0.15, 0.15, 0.1), "neon")
end

function details.ice_wyvern(ctx: Ctx)
	flight(ctx, true)
	for _, r in ctx.recs do
		local k, p = kind(r), r.part
		if k == "WingSkin" then
			tint(r, if r.shape == "wedge" then hex("49CCFE") else hex("6477CE"))
		elseif k == "WingClaw" or k == "TailCrystal" then
			tint(r, mint, true)
		elseif k == "Horn" and p.Size.X < 0.18 then
			tint(r, sky, true)
			p.Size *= size(1.28, 1.24, 1.28)
		end
	end
	local h = part(ctx, "Head")
	box(ctx, "Rime", mint, h.CFrame * T(0, 0.33, 0.56) * R(0, 0, 45), size(0.22, 0.22, 0.16), "neon")
end

function details.dream_tapir(ctx: Ctx)
	local saddle = ctx.model:FindFirstChild("Saddle") :: BasePart?
	if not saddle then
		return
	end
	pair(function(s)
		local at = saddle.CFrame * T(s * saddle.Size.X * 0.5, 0, 0)
		box(ctx, "NightSky", midnight, at, size(0.15, 0.98, 1.03))
		box(ctx, "Star", honey, at * T(s * 0.08, 0.14, 0.08) * R(45, 0, 0), size(0.13, 0.33, 0.33), "neon")
		box(ctx, "Star", rose, at * T(s * 0.08, -0.18, -0.27) * R(45, 0, 0), size(0.13, 0.16, 0.16), "neon")
		for _, f in { -0.4, 0.4 } do
			box(ctx, "Tassel", "a", at * T(s * 0.06, -0.52, f), size(0.14, 0.4, 0.17))
		end
	end)
end

function details.golden_monkey(ctx: Ctx)
	local h = part(ctx, "HeadCore")
	local azure = hex("15568B")
	box(ctx, "Circlet", azure, h.CFrame * T(0, h.Size.Y * 0.5 - 0.08, 0), size(1.66, 0.21, 1.43))
	box(ctx, "Sun", ivory, h.CFrame * T(0, 0.81, 0.7) * R(0, 0, 45), size(0.39, 0.39, 0.18), "neon")
	pair(function(s)
		box(ctx, "Plume", honey, h.CFrame * T(s * 0.42, 0.98, 0.11) * R(21, 0, -s * 22), size(0.31, 0.66, 0.4))
		box(
			ctx,
			"PlumeTip",
			sky,
			h.CFrame * T(s * 0.54, 1.27, -0.01) * R(21, 0, -s * 22),
			size(0.23, 0.28, 0.29),
			"neon"
		)
	end)
	local b = part(ctx, "Body")
	box(ctx, "Sash", azure, b.CFrame * T(0, 0.13, 0.69), size(0.83, 0.42, 0.27))
	box(ctx, "Seal", honey, b.CFrame * T(0, 0.1, 0.84) * R(0, 0, 45), size(0.37, 0.37, 0.17))
end

function details.crowned_slime(ctx: Ctx)
	for _, r in ctx.recs do
		local p = r.part
		if p.Name == "CrownPoint" then
			p.Size *= size(1.32, 1.32, 1)
			p.CFrame += Vector3.yAxis * 0.089
			tint(r, ivory, true)
		elseif kind(r) == "CrownGem" then
			tint(r, if p.Name == "CrownGem" then rose else mint, true)
		elseif kind(r) == "Mantle" then
			tint(r, hex("502584"))
		elseif kind(r) == "Clasp" then
			p.Size *= 1.21
			tint(r, ivory, true)
		end
	end
end

function details.clockwork_centipede(ctx: Ctx)
	for _, r in ctx.recs do
		local k = kind(r)
		if k == "AntennaTip" then
			tint(r, mint, true)
			r.part.Size *= 1.24
		elseif k == "Gear" then
			tint(r, if math.abs(r.part.CFrame.UpVector.Y) > 0.9 then midnight else honey)
		elseif k == "Joint" then
			tint(r, midnight)
		elseif k == "KeyBow" then
			r.part.Size *= 1.17
		end
	end
	-- Crystal uses split gears instead of a through-axle. Reserve the last slot for evolution.
	if #ctx.recs >= 39 then
		return
	end
	local h = part(ctx, "HeadCore")
	box(ctx, "PilotLamp", mint, h.CFrame * T(0, h.Size.Y * 0.5, 0) * R(0, 0, 45), size(0.35, 0.35, 0.3), "neon")
end

function details.lumenbark_bear(ctx: Ctx)
	for _, r in ctx.recs do
		local k, p = kind(r), r.part
		if k == "Leaf" then
			p.Size *= 1.16
			tint(r, if p.Name == "Leaf" then hex("EA7731") else honey)
		elseif k == "LeafTip" then
			tint(r, ivory, true)
		elseif k == "Trunk" or k == "Branch" or k == "Root" then
			tint(r, hex("754534"))
		elseif k == "ChestGem" then
			tint(r, hex("116F79"))
		elseif k == "ChestGemGlow" or k == "Claw" then
			tint(r, mint, true)
		end
	end
end

return function(ctx: Ctx)
	local detail = details[ctx.speciesId]
	if detail then
		detail(ctx)
	end
end
