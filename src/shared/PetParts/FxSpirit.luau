--!strict
-- Fx of rev 148 batch D (BST-05, the plants, the wisp and the mist steed: Sproutling, Will-o'-Wisp,
-- Capling, Snapbloom, Mist Steed; docs/notes/BESTIARY-148.md §3, docs/notes/BESTIARY-148-D.md). One
-- handler per fx id, as in PetParts/Fx (stages pre, shape, post); PetParts/Fx loads this table and
-- refuses an id it already has, so the ids here start with "mist_" or "soft_".
--
-- The plant and spirit bodies are whole plans (PetParts/PlansPlant, PlansSpirit); the fx here are the
-- Mist Steed's head and mist (a quad foal: a plain horse muzzle and slim ears; a fringe, a mane down
-- the back of the neck, a tail and ankle puffs of stepped white over dark hooves; an aurora-green
-- streak along the mane) and a soft blush under the eyes of the small faces. Every piece is mirrored
-- (Kit.pair) or on the centre line, and sunk into what it stands on.

local Kit = require(script.Parent.Kit)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy

local R = Kit.R
local box, pair = Kit.box, Kit.pair
local hex = Color3.fromHex

local handlers: { [string]: Kit.FxHandler } = {}

local BLUSH = hex("#F5A3B8")
-- the Mist Steed's mist and the aurora streak in its mane (fixed colours: the recipe's c is the coat,
-- the muzzle and belly, and the nose)
local MIST = hex("#FAFCFF")
-- mist is barely see-through: Kit's glass (0.35) vanished on the pale coat in the dev round, and 0.16
-- still read as pale grey cubes on the coat at card size (judge round 4)
local MIST_CLEAR = 0.06
-- the width of the mane's puffs (head factor k): a little wider than the neck, so the mist frames it
local MANE_W = 0.84

local function mist(ctx: Ctx, name: string, cf: CFrame, size: Vector3): BasePart
	local part = box(ctx, name, MIST, cf, size)
	part.Transparency = MIST_CLEAR
	part.Reflectance = 0.05
	return part
end

-- Two soft pink squares low beside the eyes, flat on the face (Sproutling, Capling, Will-o'-Wisp; the
-- wisp sets `ctx.flags.blushX` to put them under its eyes' outer halves).
handlers.soft_blush = {
	post = function(ctx: Ctx, A: Anatomy)
		if #A.eyes < 2 then
			return
		end
		pair(function(s: number)
			-- Features.eyes builds the left eye first (Kit.pair)
			local e = A.eyes[if s < 0 then 1 else 2]
			local d = e.d
			-- `blushX` / `blushY` (shares of the eye height) move it off the default spot under the eye
			local bx = tonumber(ctx.flags.blushX) or 0.46
			local by = tonumber(ctx.flags.blushY) or -0.8
			box(ctx, "Blush", BLUSH, e.cf * CFrame.new(s * bx * d, by * d, 0), Vector3.new(0.5 * d, 0.26 * d, 0.06))
		end)
	end,
}

-- Mist Steed: a foal's head. The kit's long snout (a narrow dog's snout with a dark nose at its end)
-- and pointy ears (a wolf's, big on the foal's big head) read as a wolf in the dev round, and a pale
-- muzzle end with two dark nostrils read as a pig's snout (judge round 3), so the recipe has no snout
-- or ears and this builds a foal's: a short plain muzzle in the coat colour, tapering in one step, and
-- two slim upright ears near the back of the crown.
handlers.mist_foal_head = {
	shape = function(ctx: Ctx, A: Anatomy)
		local H, S = A.head, A.headSize
		local e = math.min(S.X, S.Y) / 1.2
		local front = H * CFrame.new(0, 0, -S.Z / 2)
		-- the muzzle: its back sunk into the face, its top under the middle of the face
		local m = Vector3.new(0.66 * e, 0.58 * e, 0.48 * e)
		local sink = 0.14 * e
		local yc = -0.2 * S.Y
		box(ctx, "Muzzle", "b", front * CFrame.new(0, yc, -(m.Z / 2 - sink)), m)
		-- the tip: narrower and lower-topped, its foot a little above the muzzle's
		local tip = Vector3.new(m.X * 0.8, m.Y * 0.76, 0.24 * e)
		local tipZ = m.Z - sink + tip.Z / 2 - 0.08 * e
		local tipY = yc - (m.Y - tip.Y) / 2 + 0.03
		box(ctx, "Muzzle", "b", front * CFrame.new(0, tipY, -tipZ), tip)
		A.nose = (front * CFrame.new(0, tipY, -(tipZ + tip.Z / 2))).Position
		A.snoutTop = yc + m.Y / 2
		-- slim upright ears near the back corners of the crown
		pair(function(s: number)
			local h, w, t = 0.62 * e, 0.34 * e, 0.22 * e
			local root = H * Vector3.new(s * (S.X / 2 - Kit.stepOf(S) - w * 0.55), S.Y / 2 - 0.06 * e, 0.18 * S.Z)
			local frame = CFrame.new(root) * H.Rotation * R(10, -s * 6, -s * 14)
			box(ctx, "Ear", "b", frame * CFrame.new(0, h * 0.32, 0), Vector3.new(w, h * 0.64, t))
			-- the tip: a wedge turned so its triangle faces forwards, the point on the inner side
			Kit.wedge(
				ctx,
				"Ear",
				"b",
				frame * CFrame.new(0, h * 0.64 + h * 0.18 - 0.01, 0) * R(0, -s * 90, 0),
				Vector3.new(t, h * 0.36, w)
			)
		end)
	end,
}

-- Mist Steed: a mane of drifting mist down the back of its neck, the outline no other steed has. A
-- pony's fringe over the forehead (above the eyes, never over them), then three big puffs laid along
-- the line from the crown behind the ears to the withers, each standing out behind the neck so the
-- mane shows from the side and beside the neck from the front. Nothing rises far above
-- the head. (Judge rounds 3 to 5: a crest only behind the big head was hidden from the front; a bar
-- along the crest read as a folded wing, then as a glow stick; a tall two-step puff above the ears
-- with a band round it read from the front as a unicorn horn or a top hat, so the foal now has a neck
-- (recipe `neck`) for the mane to run along.)
handlers.mist_mane = {
	post = function(ctx: Ctx, A: Anatomy)
		local H, S = A.head, A.headSize
		local k = math.min(S.X, S.Y) / 1.2
		local top, back = S.Y / 2, S.Z / 2
		-- the fringe: on the front of the crown, its foot clear above the eyes
		local eye = A.eyes[1]
		local eyeTop = H:PointToObjectSpace(eye.cf.Position).Y + eye.d / 2
		local fh = top + 0.12 * k - (eyeTop + 0.05)
		local fd = 0.56 * k
		mist(
			ctx,
			"Mane",
			H * CFrame.new(0, eyeTop + 0.05 + fh / 2, -back + fd / 2 - 0.05),
			Vector3.new(0.62 * k, fh, fd)
		)
		-- the mane line: from the poll (the head's back-top corner, behind the ears) down the back of
		-- the neck to the withers. Three big puffs, square to the body, lie along it a little behind
		-- it (so they stand out behind the neck), each overlapping the next
		local B = A.bodySize
		local poll = H * Vector3.new(0, top - 0.08 * k, back - 0.22 * k)
		local withers = A.body * Vector3.new(0, B.Y / 2 + 0.04, -B.Z * 0.22)
		local behind = -A.body.LookVector
		local puffs = {
			{ t = 0.0, out = 0.12, size = Vector3.new(MANE_W, 0.9, 0.8) },
			{ t = 0.45, out = 0.3, size = Vector3.new(MANE_W, 1.1, 0.86) },
			{ t = 0.88, out = 0.2, size = Vector3.new(MANE_W, 0.9, 0.8) },
		}
		for _, q in puffs do
			local at = poll:Lerp(withers, q.t) + behind * (q.out * k)
			mist(ctx, "Mane", CFrame.new(at) * A.body.Rotation, q.size * k)
		end
		-- no aurora streak along the puffs any more (Codex pet review 2026-12-10): the lower two puffs
		-- as built are wider than the streak was, so they buried it, and only its top corner showed,
		-- as a mint fleck between the head and the first puff
	end,
}

-- Mist Steed: a big tail of drifting mist about the height of the body, three big stepped puffs
-- sweeping back and up from the rump, the top one curling forward, so it breaks the outline in the
-- card view (round 5: four smaller puffs were faint at phone size).
handlers.mist_tail = {
	post = function(ctx: Ctx, A: Anatomy)
		local t = A.tailScale
		local base = A.tailBase.Position
		local back = -A.body.LookVector
		local up = A.body.UpVector
		local puffs = {
			{ at = 0.22, rise = 0.12, size = Vector3.new(0.8, 0.76, 0.76) },
			{ at = 0.72, rise = 0.68, size = Vector3.new(1.0, 0.98, 0.92) },
			{ at = 0.62, rise = 1.38, size = Vector3.new(0.86, 0.82, 0.8) },
		}
		for _, q in puffs do
			local at = base + back * (q.at * t) + up * (q.rise * t)
			mist(ctx, "TailPlume", CFrame.new(at) * A.body.Rotation, q.size * t)
		end
		A.tailTip = base + back * (0.62 * t) + up * (1.38 * t)
	end,
}

-- Mist Steed: dark hooves fading into mist, a hoof block round the foot of each leg and a puff of mist
-- round the ankle above it (judge round 3: wide white slabs on the ground read as white shoes).
handlers.mist_hooves = {
	post = function(ctx: Ctx, _A: Anatomy)
		local legs: { BasePart } = {}
		for _, rec in ctx.recs do
			local part = rec.part
			if Kit.baseName(part.Name) == "Leg" and part.CFrame.Position.X < 0 then
				table.insert(legs, part)
			end
		end
		for _, leg in legs do
			local at = leg.CFrame.Position
			local d = math.min(leg.Size.X, leg.Size.Z)
			pair(function(s: number)
				local x = s * math.abs(at.X)
				box(ctx, "Foot", "a", CFrame.new(x, 0.11, at.Z), Vector3.new(d * 1.2, 0.22, d * 1.24))
				mist(ctx, "Foot", CFrame.new(x, 0.36, at.Z), Vector3.new(d * 1.62, 0.34, d * 1.58))
			end)
		end
	end,
}

return handlers
