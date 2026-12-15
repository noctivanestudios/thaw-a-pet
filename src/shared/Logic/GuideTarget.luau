--!strict
-- The guide is advisory. Rank the same box surfaces the player can tap,
-- except while they are already working on a block of their own choice.
local Biomes = require(script.Parent.Parent.Config.Biomes)
local CoThawLogic = require(script.Parent.CoThawLogic)
local EventIceLogic = require(script.Parent.EventIceLogic)
local IceLogic = require(script.Parent.IceLogic)
local ZoneLogic = require(script.Parent.ZoneLogic)
local GuideTarget = {}

-- A closer block can cover the projected centre of the suggested one.
-- Try points inside its rotated box, with room around the edge for a tap.
local tapOffsets = {
	Vector3.zero,
	Vector3.new(0, 0.32, 0),
	Vector3.new(0.32, 0, 0),
	Vector3.new(-0.32, 0, 0),
	Vector3.new(0, -0.32, 0),
	Vector3.new(0, 0, 0.32),
	Vector3.new(0, 0, -0.32),
	-- The local avatar can fill the middle of the ice in third person.
	-- Leave room for the finger below an exposed upper corner.
	Vector3.new(-0.32, 0.32, 0.32),
	Vector3.new(0.32, 0.32, -0.32),
	Vector3.new(0.32, 0.32, 0.32),
	Vector3.new(-0.32, 0.32, -0.32),
}

function GuideTarget.tapPoint(
	part: BasePart,
	camera: Camera,
	pick: (Vector2) -> BasePart?,
	covered: ((Vector2) -> boolean)?,
	clearRing: ((Vector2) -> boolean)?
): Vector2?
	local frame, size = part.CFrame, part.Size
	local fallback: Vector2? = nil
	local attempts = 0
	for _, offset in tapOffsets do
		local point, visible = camera:WorldToViewportPoint(frame * (size * offset))
		if visible then
			local screen = Vector2.new(point.X, point.Y)
			if not (covered and covered(screen)) and pick(screen) == part then
				if not clearRing or clearRing(screen) then
					return screen
				end
				-- Preserve the original valid pixel on small or partly hidden blocks.
				fallback = fallback or screen
				attempts += 1
				if attempts == 4 then
					break
				end
			end
		end
	end
	return fallback
end

-- The pulsing 34 px ring grows to 38 px plus its outline. Probe below
-- first, where the avatar's hair often grazes the mark on a phone.
local rim = { Vector2.new(0, 21), Vector2.new(21, 0), Vector2.new(-21, 0), Vector2.new(0, -21) }
function GuideTarget.ringFits(point: Vector2, view: Vector2, obscured: (Vector2) -> boolean): boolean
	if point.X < 21 or point.Y < 21 or point.X + 21 >= view.X or point.Y + 21 >= view.Y then
		return false
	end
	for _, offset in rim do
		if obscured(point + offset) then
			return false
		end
	end
	return true
end

-- A ray that hits a transparent root first would miss the visible head
-- behind it. Filter the cached rig once per hint frame, before probing.
function GuideTarget.updateCover(parts: { BasePart }, visible: { Instance }): boolean
	local n, changed = 0, false
	for _, part in parts do
		if part.Transparency < 1 and part.LocalTransparencyModifier < 1 then
			n += 1
			if visible[n] ~= part then
				visible[n] = part
				changed = true
			end
		end
	end
	while #visible > n do
		table.remove(visible)
		changed = true
	end
	return changed
end

-- Test the palm centre against the first stretch of the projected crack.
-- Both the crack and the actual touch point stay fixed when the palm moves.
function GuideTarget.coversStroke(palm: Vector2, start: Vector2, finish: Vector2): boolean
	local delta = finish - start
	local length2 = delta:Dot(delta)
	if length2 < 1 then
		return false
	end
	local along = math.clamp((palm - start):Dot(delta) / length2, 0, 1)
	return (palm - (start + delta * along)).Magnitude < 20
end

-- Keep the tip on the chosen pixel. Move only the hand when the head
-- would be under the palm. Zero is upright, +/-1 points from a side.
function GuideTarget.handSide(press: Vector2, viewport: Vector2, covered: ((Vector2) -> boolean)?): number?
	local bottom = press.Y + 45 > viewport.Y
	if not bottom and not (covered and covered(press + Vector2.new(0, 24))) then
		return 0
	end
	local dir = if press.X < viewport.X / 2 then 1 else -1
	if covered and covered(press + Vector2.new(24 * dir, 0)) then
		if math.min(press.X, viewport.X - press.X) >= 45 and not covered(press - Vector2.new(24 * dir, 0)) then
			return -dir
		end
		return nil -- only the ring fits
	end
	return dir
end

-- A marker must not keep pointing to an unavailable block between server scans.
-- Only an explicit thaw action can join somebody else's shared block.
function GuideTarget.available(part: BasePart, uid: number, heat: number, allowHelp: boolean?): boolean
	if part.Parent == nil or part:GetAttribute("Cracked") == true then
		return false
	end
	local owner = part:GetAttribute("OwnerId")
	local reserved = part:GetAttribute("ReservedBy")
	local need = part:GetAttribute("Heat")
	if (owner ~= nil and owner ~= 0 and owner ~= uid) or type(need) ~= "number" or not (need <= heat) then
		return false
	end
	if reserved == nil or reserved == 0 or reserved == uid then
		return true
	end
	if not allowHelp then
		return false
	end
	if EventIceLogic.isEventKind(part:GetAttribute("Kind")) then
		return true
	end
	if part:GetAttribute("CoThaw") ~= true then
		return false
	end
	local ids = part:GetAttribute("HelperIds")
	local count, already = 0, false
	if type(ids) == "string" then
		for id in string.gmatch(ids, "[^,]+") do
			count += 1
			already = already or id == tostring(uid)
		end
	end
	return CoThawLogic.joinRefusal({
		eligible = true,
		helpersOn = true, -- only the server knows the holder's private preference
		count = count,
		already = already,
	}) == nil
end

local function eligible(
	part: BasePart,
	uid: number,
	heat: number,
	zones: { [string]: boolean }?,
	areas: { [string]: number }?
): boolean
	if not GuideTarget.available(part, uid, heat) then
		return false
	end
	local biome = part:GetAttribute("Biome")
	if
		biome ~= Biomes.starter.id
		and (
			type(biome) ~= "string"
			or not Biomes.byId[biome]
			or not zones
			or zones[biome] ~= true
			or not ZoneLogic.allowed(part.Position, zones, areas)
		)
	then
		return false
	end
	return true
end

-- Without a pointer, prefer the hand's block while it remains usable. Outside
-- guidance retain the forward bias. If nothing works, keep the original
-- candidate so enter() can still show the reason rather than silently failing.
function GuideTarget.nearby(
	blocks: { Instance },
	root: CFrame,
	uid: number,
	heat: number,
	marked: BasePart?,
	cooling: (BasePart) -> number?
): BasePart?
	local best: BasePart?, bestScore = nil, math.huge
	local fallback: BasePart?, fallbackScore = nil, math.huge
	for _, part in blocks do
		if not part:IsA("BasePart") or not part.Parent or part:GetAttribute("Cracked") == true then
			continue
		end
		if not IceLogic.inReach(part.CFrame, part.Size, root.Position, false) then
			continue
		end
		local delta = part.Position - root.Position
		local distance = delta.Magnitude
		local score = if distance > 0 then distance - 8 * root.LookVector:Dot(delta.Unit) else 0
		if score < fallbackScore then
			fallback, fallbackScore = part, score
		end
		if GuideTarget.available(part, uid, heat, true) and not cooling(part) then
			if part == marked then
				return part
			end
			if score < bestScore then
				best, bestScore = part, score
			end
		end
	end
	return best or fallback
end

function GuideTarget.pick(
	blocks: { Instance },
	from: Vector3,
	uid: number,
	heat: number,
	focused: string?,
	cooling: (BasePart) -> number?,
	zones: { [string]: boolean }?,
	areas: { [string]: number }?,
	sight: ((BasePart) -> boolean)?
): BasePart?
	local best: BasePart?, bestD, bestId = nil, math.huge, ""
	for _, part in blocks do
		if not part:IsA("BasePart") or not eligible(part, uid, heat, zones, areas) then
			continue
		end
		local id = part:GetAttribute("BlockId")
		if type(id) ~= "string" or id == "" or cooling(part) then
			continue
		end
		if focused then
			if id == focused then
				return part
			end
			continue
		end
		local d = IceLogic.surfaceDistance(part.CFrame, part.Size, from)
		if d < bestD or (d == bestD and id < bestId) then
			if sight and d <= IceLogic.REACH and not sight(part) then
				continue
			end
			best, bestD, bestId = part, d, id
		end
	end
	return best
end

return GuideTarget
