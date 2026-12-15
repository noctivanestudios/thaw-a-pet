--!strict
-- A pet's variant presentation (CNT-02, GAME_SPEC §3 Variants): the one description every view of a
-- pet draws from (PetDisplay builds it as Instances). For a record (species, size, variant, stars) and
-- a view it gives:
--   * scale: runners and previews use worldScale. Ice keeps the class scale during
--     confinement. Divine and Transcendent pets expand after thawing. The exhibit draws
--     ExhibitSize.baseScale of the world size (a flyer's
--     wingspan at least ExhibitSize.minFlyerSpan, Studio review 2, M01), capped only by the slot's room
--     (spec rev 130, owner 2026-12-06: real relative sizes; exhibitScale).
--     The follower is built at PetLogic.followScale (rev 65, owner: "Shrink while following"): at most
--     the Large class size, including pets that grow on thaw; rev 67: FollowerController
--     scales it back up to its world size while its owner stands (Logic/FollowSize).
--   * palette: Config/Variants (PetBuilder lerps the species' colours to it); inside an ice block one
--     flat dark tint of the variant instead (R2: a silhouette, its variant readable).
--   * sparkle: colour, rate and particle size (studs, from the scale) for every view; ViewportFrames
--     draw it as a UI twinkle because they render no particles.
--   * badge: the evolution stars on the star badge in the UI views (the Pets cards and detail, the
--     trade preview; 0 below ★2: every pet is ★1). Never in a world view (the ice, the runner, the
--     follower, the exhibit): spec rev 87, owner 2026-12-05, "why do you show the pet's evolution
--     number next to its name?". `stars` stays the true count in every view.
-- Pure: no Instances (PetLogic measures a species' box once by building it, lazily).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Variants = require(Shared.Config.Variants)
local PetsConfig = require(Shared.Config.Pets)
local Economy = require(Shared.Config.Economy)
local ExhibitSize = require(Shared.Config.ExhibitSize)
local PetLogic = require(Shared.Logic.PetLogic)
local ExhibitLogic = require(Shared.Logic.ExhibitLogic)

local PetLook = {}

export type View = "ice" | "runner" | "follower" | "exhibit" | "card" | "detail" | "trade" | "bestiary" | "reveal"
export type Sparkle = { color: Color3, rate: number, size: number }
export type Look = {
	sp: string,
	variant: string,
	sz: number,
	stars: number,
	view: View,
	scale: number, -- PetBuilder `scale` option for this view's model
	world: boolean, -- drawn in the 3D world (particle sparkle, the world FX budget)
	frame: boolean, -- drawn in a ViewportFrame, the camera fitted to it
	tint: Color3?, -- one flat colour for every part (the silhouette in an ice block)
	palette: Variants.Variant,
	sparkle: Sparkle?, -- nil: none (normal)
	badge: number, -- stars on the star badge; 0: no badge (always 0 in a world view, rev 87)
}
export type Record = { sp: string, sz: any, va: any, stars: any }

PetLook.VIEWS = { "ice", "runner", "follower", "exhibit", "card", "detail", "trade", "bestiary", "reveal" } :: { View }
local WORLD: { [string]: boolean } = { ice = true, runner = true, follower = true, exhibit = true }
local FRAME: { [string]: boolean } = { card = true, detail = true, trade = true, bestiary = true, reveal = true }

local function finite(x: any): boolean
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

-- A known variant id, "normal" otherwise.
function PetLook.variantOf(va: any): string
	return if type(va) == "string" and Variants.byId[va] then va else "normal"
end

-- Evolution stars as an integer 1..MAX_STAR (1 for anything else).
function PetLook.starsOf(stars: any): number
	if not finite(stars) then
		return 1
	end
	return math.clamp(math.floor(stars), 1, Economy.MAX_STAR)
end

-- Stars on the star badge: the count from ★2 (Variants.STAR.from), 0 below.
function PetLook.badge(stars: any): number
	local n = PetLook.starsOf(stars)
	return if n >= Variants.STAR.from then n else 0
end

-- Whether a species is a flyer on show: its wings spread flat (Pets `p.wings`), so its wingspan sets its
-- size and its body is a fraction of it (Config/ExhibitSize.minFlyerSpan).
function PetLook.isFlyer(speciesId: string): boolean
	local sp = PetsConfig.byId[speciesId]
	return sp ~= nil and type(sp.p) == "table" and sp.p.wings ~= nil
end

-- The PetBuilder scale of a pet on show on pedestal `slot` (spec rev 130): its world size times
-- ExhibitSize.baseScale (a flyer's wingspan at least ExhibitSize.minFlyerSpan), capped by the slot's
-- room (ExhibitLogic.slotRoom; any other `slot`: the tightest room). Returns the scale and whether the
-- room capped it.
function PetLook.exhibitScale(speciesId: string, sz: any, slot: any?): (number, boolean)
	local width, length = PetLogic.speciesFootprint(speciesId)
	local floor: number? = nil
	if PetLook.isFlyer(speciesId) and width and length then
		local span = math.max(width, length)
		if span > 0 then
			floor = ExhibitSize.minFlyerSpan / span
		end
	end
	return ExhibitLogic.showScale(
		PetLogic.worldScale(speciesId, sz),
		width,
		length,
		PetLogic.speciesTallest(speciesId),
		ExhibitLogic.slotRoom(slot),
		floor
	)
end

-- The PetBuilder scale of the model in `view` (`slot`: the exhibit's pedestal, exhibitScale).
function PetLook.scaleFor(view: View, speciesId: string, sz: any, slot: any?): number
	if view == "exhibit" then
		local s = PetLook.exhibitScale(speciesId, sz, slot)
		return s
	end
	if view == "ice" then
		return PetLogic.iceScale(speciesId, sz)
	end
	if view == "follower" then
		return PetLogic.followScale(speciesId, sz)
	end
	return PetLogic.worldScale(speciesId, sz)
end

-- The look of a record in a view; nil for an unknown species or view. `slot`: the exhibit's pedestal
-- (its room caps a big pet; nil: the tightest room).
function PetLook.describe(rec: Record, view: View, slot: number?): Look?
	local sp = if type(rec) == "table" then PetsConfig.byId[rec.sp] else nil
	if not sp or not (WORLD[view] or FRAME[view]) then
		return nil
	end
	local variant = PetLook.variantOf(rec.va)
	local palette = Variants.byId[variant]
	local sz = if finite(rec.sz) then rec.sz else 1
	local stars = PetLook.starsOf(rec.stars)
	local scale = PetLook.scaleFor(view, sp.id, sz, slot)
	local color = palette.sparkle
	local sparkle: Sparkle? = nil
	if color then
		-- PetBuilder's emitter: the recipe scale times the model scale
		local recipe = tonumber(sp.p.s) or 1
		sparkle = { color = color, rate = palette.rate, size = Variants.SPARKLE_SIZE * scale * recipe }
	end
	return {
		sp = sp.id,
		variant = variant,
		sz = sz,
		stars = stars,
		view = view,
		scale = scale,
		world = WORLD[view] == true,
		frame = FRAME[view] == true,
		tint = if view == "ice" then palette.ice else nil,
		palette = palette,
		sparkle = sparkle,
		badge = if WORLD[view] then 0 else PetLook.badge(stars),
	}
end

-- Star badge geometry for a plate `height` px tall: the icon side, and the plate's width for a count
-- `textWidth` px wide (pad, icon, gap, text, pad).
function PetLook.starIcon(height: number): number
	return math.floor(height * Variants.STAR.icon + 0.5)
end

function PetLook.starWidth(height: number, textWidth: number): number
	local S = Variants.STAR
	return S.pad + PetLook.starIcon(height) + S.gap + math.ceil(math.max(0, textWidth)) + S.pad
end

-- The px the Pets detail's stars chip needs besides its count (CollectionLayout.stats chipExtra).
function PetLook.starChipExtra(): number
	return Variants.STAR.chipIcon + Variants.STAR.chipGap
end

-- World effects budget (§13): which registered pets draw their sparkle, the nearest to `from` first
-- within FX.sparkleRange, at most FX.sparkleMax (Variants.FX), ties by key so every tick picks the same
-- set. Low effects: none. (Until rev 87 it also capped the follower star badges; none is drawn now.)
export type FxCandidate = { key: string, pos: Vector3 }

local function nearest(
	list: { FxCandidate },
	from: Vector3,
	low: boolean,
	cap: number,
	range: number
): { [string]: boolean }
	local out: { [string]: boolean } = {}
	if low then
		return out
	end
	local near: { { key: string, d: number } } = {}
	for _, c in list do
		local d = (c.pos - from).Magnitude
		if d == d and d <= range then
			table.insert(near, { key = c.key, d = d })
		end
	end
	table.sort(near, function(a, b)
		if a.d ~= b.d then
			return a.d < b.d
		end
		return a.key < b.key
	end)
	for i = 1, math.min(#near, cap) do
		out[near[i].key] = true
	end
	return out
end

function PetLook.fxPick(list: { FxCandidate }, from: Vector3, low: boolean): { [string]: boolean }
	return nearest(list, from, low, Variants.FX.sparkleMax, Variants.FX.sparkleRange)
end

-- Four pairs of short ribbons within 75 studs, independent of the variant budget.
function PetLook.auroraPick(list: { FxCandidate }, from: Vector3, low: boolean): { [string]: boolean }
	return nearest(list, from, low, 4, 75)
end

-- Bestiary looks (owner 2026-12-04: "if you've caught a colour, you should be able to switch the
-- Bestiary preview to it"): one swatch per variant in Variants order; a caught look is a button, an
-- uncaught one a "?" that takes no input.
export type Swatch = { id: string, caught: boolean, selected: boolean }

-- The look the preview opens with: normal when caught (always, once found: AlbumLogic.caughtLooks),
-- else the first caught look, else normal.
function PetLook.defaultLook(caught: { string }): string
	for _, id in Variants.ids do
		if table.find(caught, id) then
			return id
		end
	end
	return "normal"
end

-- The swatch states for the caught looks and the one shown; an uncaught `shown` falls back to
-- defaultLook (the preview never shows a look the player has not caught).
function PetLook.swatches(caught: { string }, shown: string?): ({ Swatch }, string)
	local pick = if shown and table.find(caught, shown) then shown else PetLook.defaultLook(caught)
	local out: { Swatch } = {}
	for _, id in Variants.ids do
		local has = table.find(caught, id) ~= nil
		table.insert(out, { id = id, caught = has, selected = has and id == pick })
	end
	return out, pick
end

return PetLook
