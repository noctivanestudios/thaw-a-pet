--!strict
-- Keep the strips and their corner discs on the same two planes.
-- Only fresh cuts need frame updates. No extra parts or light sources.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Stroke = require(ReplicatedStorage:WaitForChild("Shared").Logic.ThawStroke)
local ThawGlaze = {}

ThawGlaze.WATER = Color3.fromHex("#135A82")
local RIME = Color3.fromHex("#83D8F6")
local CHANNEL = Color3.fromHex("#154D75")
ThawGlaze.CHANNEL = CHANNEL
ThawGlaze.RIME = RIME
ThawGlaze.CORE = Color3.fromHex("#9FDFF5")
ThawGlaze.FLASH = Color3.fromHex("#FFF7E6")
ThawGlaze.OUT_RIM = 0.05
ThawGlaze.OUT_CORE = 0.085

export type Piece = { rim: Part, core: Part, round: boolean }
export type Trail = { [Piece]: number }

-- The cylinder axis is X. The straight stroke runs along Z.
function ThawGlaze.setWidth(p: Part, round: boolean, width: number)
	if round then
		p.Size = Vector3.new(p.Size.X, width, width)
	else
		p.Size = Vector3.new(width, p.Size.Y, p.Size.Z)
	end
end

local function draw(st: Piece, width: number, age: number)
	local bed, shade, lip, alpha = Stroke.look(age)
	ThawGlaze.setWidth(st.rim, st.round, width * bed)
	ThawGlaze.setWidth(st.core, st.round, math.max(0.01, width * lip))
	st.rim.Transparency = shade
	st.core.Transparency = alpha
end

function ThawGlaze.cut(trail: Trail, st: Piece, w: number, now: number?)
	st.rim.Color = CHANNEL
	st.core.Material = Enum.Material.SmoothPlastic
	st.core.Color = RIME
	if now then
		trail[st] = now
	else
		trail[st] = nil
	end
	draw(st, w, if now then 0 else Stroke.LIFE)
end

function ThawGlaze.undo(trail: Trail, st: Piece, rim: Color3, core: Color3)
	trail[st] = nil
	st.rim.Color = rim
	st.core.Color = core
	st.core.Material = Enum.Material.Neon
end

function ThawGlaze.step(trail: Trail, w: number, now: number, quiet: boolean)
	local live = 0
	for st, start in trail do
		local age = if quiet or live >= Stroke.LIMIT then Stroke.LIFE else now - start
		if age >= Stroke.LIFE then
			trail[st] = nil
		else
			live += 1
		end
		if age > 0 then
			draw(st, w, age)
		end
	end
end

return ThawGlaze
