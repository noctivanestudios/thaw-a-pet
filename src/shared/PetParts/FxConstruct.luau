--!strict
-- Fx of rev 148 batch B1 (BST-02, the living objects and the centipede: Jarling, Mimic Crate,
-- Clockwork Centipede, Wandering Bellshrine; docs/notes/BESTIARY-148.md §3, docs/notes/BESTIARY-148-B1.md).
-- One handler per fx id, as in PetParts/Fx (stages pre, shape, post); PetParts/Fx loads this table and
-- refuses an id it already has.
--
-- The objects' extras stand on what PetParts/PlansObject records in ctx.flags (the lid: `objLid` /
-- `objLidSize`; the bell's hook under the roof: `bellHook`, `bellDrop`), the centipede's on its middle
-- segment (A.body / A.bodySize, Plans.serpent `p.centipede`). On another plan each falls back to the
-- head or the body. Every piece is mirrored or on the centre line.

local Kit = require(script.Parent.Kit)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy

local R = Kit.R
local box, pair = Kit.box, Kit.pair
local hex = Color3.fromHex

local handlers: { [string]: Kit.FxHandler } = {}

-- the lid the plan recorded, else the top of the head
local function lidOf(ctx: Ctx, A: Anatomy): (CFrame, Vector3)
	local cf, size = ctx.flags.objLid, ctx.flags.objLidSize
	if typeof(cf) == "CFrame" and typeof(size) == "Vector3" then
		return cf, size
	end
	return A.head * CFrame.new(0, A.headSize.Y / 2, 0), Vector3.new(A.headSize.X * 0.6, 0.2, A.headSize.Z * 0.6)
end

-- Jarling: the shiny pebbles it keeps under its lid, two amber bead cubes set on the lid either side
-- of its knob.
handlers.jar_beads = {
	post = function(ctx: Ctx, A: Anatomy)
		local lid, size = lidOf(ctx, A)
		local amber = hex("#FFC24A")
		pair(function(s: number)
			box(
				ctx,
				"Bead",
				amber,
				lid * CFrame.new(s * size.X * 0.32, size.Y / 2 + 0.08, 0),
				Vector3.new(0.24, 0.24, 0.24),
				"shiny"
			)
		end)
	end,
}

-- Mimic Crate: the soft pink lining under its open lid and a little tongue lolling out of the gap
-- over the box's front edge (no teeth).
handlers.mimic_tongue = {
	post = function(ctx: Ctx, A: Anatomy)
		local lid, size = lidOf(ctx, A)
		box(
			ctx,
			"LidLining",
			hex("#E88A9A"),
			lid * CFrame.new(0, -size.Y / 2, 0),
			Vector3.new(size.X - 0.26, 0.1, size.Z - 0.26)
		)
		-- the tongue lies on the pink inside, runs out over the box's front edge and its tip hangs down
		-- in front of the band (two pieces, so it never cuts into the front wall)
		local mouth = ctx.flags.objMouth
		local m: CFrame = if typeof(mouth) == "CFrame" then mouth else A.body * CFrame.new(0, A.bodySize.Y / 2, 0)
		local front = A.bodySize.Z / 2
		local tongue = hex("#DE6F86")
		box(ctx, "Tongue", tongue, m * CFrame.new(0, 0.12, -front + 0.15), Vector3.new(0.56, 0.1, 0.62))
		box(ctx, "TongueTip", tongue, m * CFrame.new(0, -0.03, -front - 0.15), Vector3.new(0.5, 0.36, 0.1))
	end,
}

-- Wandering Bellshrine: a bronze bell hanging from the roof between the pillars on a short cord, a
-- cap on its crown and a flared lip, the glowing clapper under the lip.
handlers.shrine_bell = {
	post = function(ctx: Ctx, A: Anatomy)
		local hook = ctx.flags.bellHook
		local h: CFrame = if typeof(hook) == "CFrame" then hook else A.body * CFrame.new(0, A.bodySize.Y / 2 + 1.2, 0)
		-- the stack (cord to clapper) is 1.09 k long and leaves 0.14 above the deck
		local room = tonumber(ctx.flags.bellDrop) or 1.2
		local k = math.clamp((room - 0.14) / 1.09, 0.6, 1.2)
		box(ctx, "BellCord", "a", h * CFrame.new(0, -0.12 * k, 0), Vector3.new(0.1, 0.3, 0.1) * k)
		box(ctx, "BellCap", "a", h * CFrame.new(0, -0.3 * k, 0), Vector3.new(0.36, 0.14, 0.36) * k, "shiny")
		local bell = h * CFrame.new(0, -0.62 * k, 0)
		Kit.mass(ctx, "Bell", "a", bell, Vector3.new(0.74, 0.56, 0.74) * k, "shiny", 0.16)
		box(ctx, "BellLip", "a", h * CFrame.new(0, -0.88 * k, 0), Vector3.new(0.9, 0.12, 0.9) * k, "shiny")
		box(ctx, "Clapper", hex("#FFF1B8"), h * CFrame.new(0, -0.98 * k, 0), Vector3.new(0.22, 0.22, 0.22) * k, "neon")
	end,
}

-- Clockwork Centipede: a wind-up key on the middle segment's back, a dark shaft and a two-lobed gold
-- bow standing along the body (each lobe a square turned 45 degrees), so the side and card views show
-- the key's shape.
handlers.wind_key = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		local top = A.body * CFrame.new(0, B.Y / 2, 0)
		box(ctx, "KeyShaft", "a", top * CFrame.new(0, 0.2, 0), Vector3.new(0.14, 0.5, 0.14))
		local gold = hex("#F2C14E")
		for _, f in { 1, -1 } do
			box(
				ctx,
				"KeyBow",
				gold,
				top * CFrame.new(0, 0.5, f * 0.2) * R(45, 0, 0),
				Vector3.new(0.1, 0.32, 0.32),
				"shiny"
			)
		end
	end,
}

-- Clockwork Centipede: a square gear plate on each flank of the middle segment, two copper squares
-- (one turned 45 degrees) making an eight-toothed gear.
handlers.gear_plates = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		local g = math.min(B.Y * 0.62, 0.52)
		-- Only the ends show through solid brass. The glass finish needs separate plates.
		local function gear(x: number, width: number)
			local at = A.body * CFrame.new(x, 0.02, 0)
			box(ctx, "Gear", "s", at, Vector3.new(width, g, g), "shiny")
			box(ctx, "Gear", "s", at * R(45, 0, 0), Vector3.new(width, g, g), "shiny")
		end
		if ctx.flags.translucentBody then
			pair(function(s: number)
				gear(s * (B.X / 2 + 0.02), 0.08)
			end)
		else
			gear(0, B.X + 0.12)
		end
	end,
}

return handlers
