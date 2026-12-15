--!strict
-- A sleeping follower uses the iris and catchlight (or pupil) as two
-- strokes of one relaxed lid. No new instances or changes to the recipe.
local PetAnim = require(script.Parent.PetAnim)
local SleepEyes = {}
function SleepEyes.closed(rt: PetAnim.Runtime): boolean
	return rt.ctx == "follower" and (rt.staticLids or rt.blink >= 0.53)
end
local INK = Color3.fromHex("#170F22")
local SOFT_INK = Color3.fromHex("#9989B7")
local extra = {
	EyeRim = true,
	EyeWhite = true,
	EyeWhiteSide = true,
	EyeWhiteEdge = true,
	Sclera = true,
	Lash = true,
	Pupil = true,
	EyeShine = true,
}

type Finish = { color: Color3, material: Enum.Material, transparency: number }
export type State = {
	saved: { [number]: Finish },
	pairs: { [number]: number },
}

local function close(parts: { BasePart }, rt: PetAnim.Runtime): State
	local state: State = { saved = {}, pairs = {} }
	local rig = rt.rig
	if rig.index.EyeLid then
		return state -- already drawn closed
	end
	local eyes, strokes = {}, {}
	-- The dark-face recipes have a cream frame while awake. A single
	-- muted lavender stroke keeps the sleeping expression readable there.
	local ink = if rig.index.EyeRim then SOFT_INK else INK
	for i, p in rig.parts do
		local name = string.gsub(p.name, "%d+$", "")
		local part = parts[i]
		if name == "Eye" or extra[name] or name == "EyeBall" then
			state.saved[i] = { color = part.Color, material = part.Material, transparency = part.Transparency }
			if name == "Eye" then
				table.insert(eyes, i)
			elseif name == "EyeBall" then
				-- The stalk's supporting cube becomes a skin-coloured eyelid.
				part.Color = parts[rig.index.EyeStalk or rig.index.Body].Color
			else
				if name == "EyeShine" or name == "Pupil" then
					strokes[i] = true
				end
				part.Transparency = 1
			end
		end
	end
	for _, i in eyes do
		local nearest, distance = i, math.huge
		for j in strokes do
			local d = (rt.rest[i].Position - rt.rest[j].Position).Magnitude
			if d < distance then
				nearest, distance = j, d
			end
		end
		strokes[nearest] = nil
		state.pairs[i] = nearest
		for _, j in { i, nearest } do
			local p = parts[j]
			p.Material = Enum.Material.SmoothPlastic
			p.Transparency = 0
			p.Color = ink
		end
	end
	return state
end

-- Runs between composition and the batched write. Colour and opacity change
-- only at the two edges, independently of camera fades (LocalTransparencyModifier).
function SleepEyes.apply(parts: { BasePart }, rt: PetAnim.Runtime, previous: State?, restore: boolean?): State?
	if restore or not SleepEyes.closed(rt) then
		if previous then
			for i, finish in previous.saved do
				local part = parts[i]
				part.Color = finish.color
				part.Material = finish.material
				part.Transparency = finish.transparency
			end
		end
		return nil
	end
	local state = previous or close(parts, rt)
	for i, j in state.pairs do
		local cf, size = rt.out[i], rt.size[i]
		local w = size.X
		local depth = size.Z
		if rt.rig.index.EyeWhite or rt.rig.index.Sclera then
			-- Reach through the hidden white to the face.
			depth *= 2
			w *= if rt.rig.index.Sclera then 1.55 else 1.32
			cf *= CFrame.new(0, 0, depth * 0.25)
		end
		if i == j then
			rt.outSize[i] = Vector3.new(w, w * 0.22, depth)
		else
			-- Ends rise ~13 degrees. A slight depth offset prevents a coplanar seam.
			local half = Vector3.new(0.57 * w, 0.21 * w, depth)
			rt.outSize[i], rt.outSize[j] = half, half
			rt.out[i] = cf * CFrame.new(-0.25 * w, -0.06 * w, 0) * CFrame.Angles(0, 0, -0.23)
			rt.out[j] = cf * CFrame.new(0.25 * w, -0.06 * w, depth * 0.04) * CFrame.Angles(0, 0, 0.23)
		end
	end
	return state
end
return SleepEyes
