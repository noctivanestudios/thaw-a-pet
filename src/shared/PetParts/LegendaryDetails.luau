--!strict
-- Existing Legendary species. Work in the local frames of the finished anatomy,
-- before variant paint, evolution and bounds. The common rig follows contact.
local Kit = require(script.Parent.Kit)

type Ctx = Kit.Ctx
local T, R, V = Kit.T, Kit.R, Kit.V
local box, seg, pair = Kit.box, Kit.seg, Kit.pair
local size, hex = Vector3.new, Color3.fromHex
local gold, honey, pearl = hex("FFB340"), hex("FFE28B"), hex("FFF1DB")
local glacial, sea, plum = hex("78EDFF"), hex("2694AD"), hex("652865")
local details: { [string]: (Ctx) -> () } = {}

local function anchor(ctx: Ctx, name: string): BasePart
	return ctx.model:FindFirstChild(name) :: BasePart
end

-- Open the folded crane wing and extend the full panel assembly about its
-- existing hinge, keeping the leading edge, primaries and accents together.
local function spread(ctx: Ctx, scale: number, yaw: number, lift: number)
	for _, rec in ctx.recs do
		local p = rec.part
		local group = p:GetAttribute(Kit.RIG)
		if group == "WingL" or group == "WingR" then
			local side = if group == "WingL" then -1 else 1
			local root = ctx.rigs[group]
			local turn = R(0, side * yaw, side * lift)
			local cf = p.CFrame
			p.Size *= scale
			p.CFrame = CFrame.new(root) * turn * CFrame.new((cf.Position - root) * scale) * cf.Rotation
		end
	end
end

-- A matching pair of short leaves emerging from the seed between the ears.
function details.elderbark_bear(ctx: Ctx)
	local crown = anchor(ctx, "HeadCore")
	local bud = crown.CFrame * T(0, crown.Size.Y / 2, 0.29)
	box(ctx, "Seed", gold, bud * R(0, 0, 45), size(0.35, 0.35, 0.34), "shiny")
	pair(function(s)
		box(ctx, "Sprout", "a", bud * T(s * 0.24, 0.22, 0) * R(0, 0, -s * 51), size(0.22, 0.55, 0.2))
	end)
end

-- Brass locking dogs run down the sides of the drill's armored saddle.
function details.drillhorn(ctx: Ctx)
	local p = anchor(ctx, "Shoulder")
	pair(function(s)
		box(ctx, "Clasp", "a", p.CFrame * T(s * p.Size.X / 2, 0, 0.4) * R(23, 0, 0), size(0.22, 0.55, 0.42), "shiny")
	end)
end

function details.tusk_narwhal(ctx: Ctx)
	local p = anchor(ctx, "BodyCore")
	local root = p.CFrame * T(0, p.Size.Y / 2, 0.96)
	-- A scalloped pearl setting at the front of the melon.
	box(ctx, "Pearl", pearl, root * R(0, 0, 45), size(0.34, 0.34, 0.36), "shiny")
	pair(function(s)
		box(ctx, "Shell", sea, root * T(s * 0.28, 0.05, 0) * R(0, 0, -s * 36), size(0.19, 0.42, 0.3), "shiny")
	end)
end

function details.highfin_orca(ctx: Ctx)
	local p = anchor(ctx, "Body")
	-- White wake flashes cut back toward the flukes below the sail.
	pair(function(s)
		box(ctx, "Wake", "s", p.CFrame * T(s * p.Size.X / 2, 0.2, -0.62) * R(-31, 0, 0), size(0.12, 0.23, 1.17), "mark")
	end)
end

function details.antler_moose(ctx: Ctx)
	if not ctx.has.dewlap then
		return
	end
	local p = anchor(ctx, "Dewlap")
	local at = CFrame.new(p.CFrame.Position) * T(0, -0.17, p.Size.Z / 2 + 0.04)
	box(ctx, "Bell", gold, at, size(0.36, 0.39, 0.32), "shiny")
	box(ctx, "BellLip", honey, at * T(0, -0.18, 0), size(0.45, 0.13, 0.39), "shiny")
end

function details.starback_boar(ctx: Ctx)
	local p = anchor(ctx, "HeadCore")
	local crest = p.CFrame * T(0, p.Size.Y / 2, 0.29)
	-- A second, smaller constellation starts at the brow.
	box(ctx, "NorthStar", gold, crest * R(0, 0, 45), size(0.41, 0.41, 0.18), "shiny")
	box(ctx, "StarLight", honey, crest, size(0.39, 0.39, 0.25), "neon")
end

function details.ember_ram(ctx: Ctx)
	local p = anchor(ctx, "HeadCore")
	local at = p.CFrame * T(0, p.Size.Y / 2, 0.18)
	box(ctx, "Ember", "a", at * T(0, 0.14, 0) * R(31, 0, 0), size(0.44, 0.62, 0.44))
	box(ctx, "CoalHeart", honey, at * T(0, 0.13, 0.22) * R(0, 0, 45), size(0.27, 0.27, 0.19), "neon")
end

function details.cinder_griffin(ctx: Ctx)
	spread(ctx, 1.48, 14, -9)
	local p = anchor(ctx, "HeadCore")
	local at = p.CFrame * T(0, p.Size.Y / 2, 0.27)
	-- Three staggered quills sweep back, clear of the wing hinges.
	Kit.spikeAt(ctx, "Crest", gold, at.Position, V(0, 1.24, -1).Unit, at, 0.92, 0.32)
	pair(function(s)
		Kit.spikeAt(ctx, "Crest", "a", (at * T(s * 0.24, 0, 0.11)).Position, V(s * 0.34, 0.78, -1).Unit, at, 0.64, 0.23)
	end)
end

function details.hypno_chameleon(ctx: Ctx)
	local p = anchor(ctx, "Body")
	pair(function(s)
		local side = p.CFrame * T(s * p.Size.X / 2, 0, 0.11) * R(45, 0, 0)
		box(ctx, "Ocellus", "a", side, size(0.16, 0.42, 0.42), "mark")
		box(ctx, "OcellusCore", "s", side * T(s * 0.09, 0, 0), size(0.13, 0.23, 0.23), "neon")
	end)
end

function details.gilled_hellbender(ctx: Ctx)
	local p = anchor(ctx, "Head")
	pair(function(s)
		-- Branchial fans begin on the skull behind the eyes.
		local root = p.CFrame * T(s * (p.Size.X / 2 - 0.07), 0.19, -0.31)
		local tip = (root * T(s * 0.44, 0.46, -0.57)).Position
		seg(ctx, "Gill", hex("F4624A"), root.Position, tip, 0.19)
		seg(ctx, "GillTip", "a", root.Position:Lerp(tip, 0.53), (root * T(s * 0.68, 0.17, -0.41)).Position, 0.15)
	end)
end

function details.polar_cub(ctx: Ctx)
	if not ctx.has.scarf then
		return
	end
	local p = anchor(ctx, "Scarf")
	pair(function(s)
		local clasp = p.CFrame * T(s * p.Size.X / 2, -0.08, 0) * R(45, 0, 0)
		box(ctx, "ScarfPin", glacial, clasp, size(0.19, 0.35, 0.35), "shiny")
	end)
end

function details.beluga(ctx: Ctx)
	local p = anchor(ctx, "BodyCore")
	local spout = p.CFrame * T(0, p.Size.Y / 2, 0.73)
	box(ctx, "Spout", sea, spout * T(0, 0.11, 0), size(0.23, 0.38, 0.25), "shiny")
	pair(function(s)
		seg(
			ctx,
			"Spray",
			glacial,
			(spout * T(0, 0.24, 0)).Position,
			(spout * T(s * 0.43, 0.54, -0.2)).Position,
			0.18,
			"shiny"
		)
	end)
end

function details.musk_ox(ctx: Ctx)
	if not ctx.has.horns_helmet then
		return
	end
	local p = anchor(ctx, "HornBoss")
	pair(function(s)
		box(ctx, "HornCuff", gold, p.CFrame * T(s * 0.45, 0, 0), size(0.17, p.Size.Y + 0.09, p.Size.Z + 0.1), "shiny")
	end)
end

function details.cloud_crane(ctx: Ctx)
	spread(ctx, 1.65, 68, 22)
	local p = anchor(ctx, "Head")
	pair(function(s)
		local root = p.CFrame * T(s * 0.19, 0.1, -p.Size.Z / 2 + 0.07)
		seg(ctx, "Streamer", "s", root.Position, (root * T(s * 0.18, -0.21, -0.91)).Position, 0.13)
	end)
end

function details.ironclad_golem(ctx: Ctx)
	if not ctx.has.ironclad_rivets then
		return
	end
	-- Crystal splits the shoulders. Reforge the two existing rivets into brass studs.
	for _, name in { "Rivet", "Rivet2" } do
		local stud = anchor(ctx, name)
		stud.CFrame *= R(0, 0, 45)
		stud.Size = size(0.24, 0.24, 0.16)
		stud.Color = gold
	end
end

function details.shieldhorn(ctx: Ctx)
	if not ctx.has.shieldhorn_frill then
		return
	end
	local p = anchor(ctx, "Frill2")
	pair(function(s)
		local at = p.CFrame * T(s * 0.71, p.Size.Y / 2 - 0.07, 0)
		Kit.spikeAt(
			ctx,
			"Battlement",
			"a",
			at.Position,
			at:VectorToWorldSpace(V(s * 0.51, 1, 0).Unit),
			at,
			0.73,
			0.34,
			"shiny"
		)
	end)
end

function details.mist_steed(ctx: Ctx)
	local p = anchor(ctx, "Neck")
	local collar = p.CFrame * T(0, -0.12, 0)
	box(ctx, "Collar", plum, collar, size(p.Size.X + 0.14, 0.28, p.Size.Z + 0.12), "solid")
	box(ctx, "Dew", glacial, collar * T(0, -0.07, p.Size.Z / 2 + 0.08) * R(0, 0, 45), size(0.32, 0.32, 0.2), "shiny")
end

-- At forty parts, tailor the existing sash into a flared bow and a jewel.
function details.sir_briar(ctx: Ctx)
	spread(ctx, 1.26, 0, 6)
	local knot = anchor(ctx, "Knot")
	knot.Size = size(0.33, 0.33, 0.23)
	knot.Color = honey
	pair(function(s)
		local bow = anchor(ctx, if s < 0 then "Bow" else "Bow2")
		bow.CFrame *= R(0, 0, s * 13)
		bow.Size = size(0.57, 0.38, 0.21)
		bow.Color = hex("FA4772")
	end)
end

return function(ctx: Ctx)
	local fn = details[ctx.speciesId]
	if fn then
		fn(ctx)
	end
end
