--!strict
-- Server-only sculpture. Keep the primitives anonymous when in the world.
local HeartwoodAvatar = {}
local v, cf, hex = Vector3.new, CFrame.new, Color3.fromHex
-- GreatTree's pearl, bud and bark crest, with the darker furrows muted
-- toward taupe to retain the carved grain under the yellow canopy light.
local bark, cedar, sap = hex("655246"), hex("937962"), hex("B69B7D")
local crest, gold, ivory = hex("F7D99C"), hex("FFEDBE"), hex("FFF2C8")
local leaf = hex("FFD65A")
local glow, light = hex("FFE778"), hex("FFFFF5")

-- Optional server-side grouping during construction. All pivots are model
-- local. The anonymous preview needs no rig, tags, or group attributes.
function HeartwoodAvatar.build(group: ((number, Vector3, BasePart) -> ())?): Model
	local groupId = 0
	local joint = Vector3.zero
	local model = Instance.new("Model")
	local function part(c: Color3, frame: CFrame, size: Vector3, wedge: boolean?): Part
		local p = Instance.new("Part")
		p.Shape = if wedge then Enum.PartType.Wedge else Enum.PartType.Block
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = if c == glow or c == light then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Color = c
		p.Size = size
		p.CFrame = frame
		p.Parent = model
		if group and groupId ~= 0 then
			group(groupId, joint, p)
		end
		return p
	end
	local pivot = part(bark, CFrame.identity, v(0.25, 0.25, 0.25))
	pivot.Transparency = 1
	model.PrimaryPart = pivot

	local function box(c: Color3, at: Vector3, w: number, h: number, d: number, degrees: number?)
		part(c, cf(at) * CFrame.Angles(0, 0, math.rad(degrees or 0)), v(w, h, d))
	end
	-- The signed width chooses which side of the shaft the tapered vane occupies.
	local function stroke(c: Color3, a: Vector3, b: Vector3, width: number, depth: number, taper: boolean?)
		local back = (a - b).Unit
		local up = v(back.Y, -back.X, 0).Unit * math.sign(width)
		local mid = (a + b) * 0.5
		if taper then
			mid += up * (math.abs(width) * 0.5)
		end
		part(c, CFrame.fromMatrix(mid, up:Cross(back), up, back), v(depth, math.abs(width), (a - b).Magnitude), taper)
	end

	-- A continuous sun instead of intersecting panels. The solid heart and
	-- gilded rims remain in the inventory and at the lowest effect quality.
	local sun = cf(0, 16.54, -1.15)
	local function orb(color: Color3, diameter: number, fade: number): Part
		local sphere = part(color, sun, v(diameter, diameter, diameter))
		sphere.Shape = Enum.PartType.Ball
		sphere.Material = Enum.Material.Neon
		sphere.Transparency = fade
		return sphere
	end
	local core = orb(light, 5.28, 0)
	orb(hex("FFF4AC"), 5.77, 0.72)
	orb(hex("FFD464"), 6.56, 0.87)
	if group then
		-- Exactly one source, centred and locked to the moving sun. The
		-- quarter-life fades overlap to give steady radiance at four births/s.
		-- No camera offset or always-on-top plane through nearby geometry.
		local source = Instance.new("Attachment")
		source.Parent = core
		local aura = Instance.new("ParticleEmitter")
		aura.Texture = "rbxasset://textures/glow.png"
		aura.Color = ColorSequence.new(hex("FFDF76"))
		aura.LightInfluence = 0
		aura.LightEmission = 1
		aura.Brightness = 4
		aura.LockedToPart = true
		aura.Speed = NumberRange.new(0)
		aura.Size = NumberSequence.new(13)
		aura.Rate = 4
		aura.Lifetime = NumberRange.new(1)
		aura.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 0),
			NumberSequenceKeypoint.new(0.75, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		aura.Parent = source
	end
	local halo = v(0, 16.55, 1.24)
	for i = 0, 11 do
		local angle = math.rad(i * 30)
		local ray = v(math.sin(angle), math.cos(angle), 0)
		box(glow, halo + ray * 3.95, 2.18, 0.24, 0.32, -i * 30)
	end
	for i = 0, 9 do
		local length = if i == 0 then 11.8 elseif i % 2 == 0 then 10.6 else 9.25
		box(if i % 2 == 0 then light else glow, halo + v(0, 0, -0.18 + i * 0.038), 0.38, length, 0.33, i * 18)
	end
	for _, s in { -1, 1 } do
		local function pt(x: number, y: number, z: number): Vector3
			return v(x * s, y, z)
		end
		-- Broad shoulder coverts support three independent fans. Pinions turn
		-- outward along the leading edge, with a second rank folded over their roots.
		local function wing(
			index: number,
			root: Vector3,
			wrist: Vector3,
			tips: { Vector3 },
			width: number,
			curl: number
		)
			groupId, joint = s * index, root
			local crestLine = wrist - root
			local up = v(-crestLine.Y * s, crestLine.X * s, 0).Unit
			stroke(
				crest,
				root + up * (width * 0.4) + v(0, 0, 0.48),
				wrist + up * (width * 0.64) + v(0, 0, 0.57),
				-s * width * 1.36,
				1.08,
				true
			)
			for i, tip in tips do
				local t = (i - 1) / #tips
				local base = wrist:Lerp(root, t * 0.77) + up * (width * (0.52 - 0.82 * t))
				local color = if i == 1 then ivory elseif i % 2 == 0 then crest else gold
				stroke(color, base + v(0, 0, t * 0.65), tip, -width * s * 1.18, 0.88, true)
			end
			for i = 1, 4 do
				local t = (i - 1) / 4
				local base = root:Lerp(wrist, 0.67 - t * 0.73)
				local endPoint = wrist:Lerp(tips[i], 0.56 - t * 0.12)
				local layer = if i == 4 then v(0, 0, 0.93) else v(0, 0, -0.54 - t * 0.44)
				stroke(
					if i == 1 then gold elseif i == 2 then leaf elseif i == 3 then crest else ivory,
					base + layer + up * (width * (0.46 - 0.46 * t)),
					endPoint + layer - up * (curl * t),
					-s * width * 0.93,
					0.74,
					true
				)
			end
		end
		wing(1, pt(1.36, 12.42, 1.41), pt(7.93, 16.98, 2.82), {
			pt(10.87, 22.31, 4.33),
			pt(12.47, 20.83, 4.51),
			pt(12.74, 18.68, 4.42),
			pt(10.48, 15.91, 3.96),
			pt(8.55, 14.02, 3.42),
		}, 2.79, 1.36)
		wing(2, pt(1.12, 11.65, 1.68), pt(9.51, 12.65, 3.29), {
			pt(17.4, 15.72, 5.1),
			pt(16.86, 13.12, 4.88),
			pt(15.48, 10.98, 4.46),
			pt(13.66, 9.21, 4.08),
			pt(10.33, 8.33, 3.61),
		}, 2.84, 1.5)
		wing(3, pt(1.13, 10.56, 1.32), pt(7.16, 7.96, 2.42), {
			pt(14.24, 6.93, 3.71),
			pt(12.79, 4.95, 3.34),
			pt(10.56, 3.16, 3.13),
			pt(8.21, 2.41, 2.51),
			pt(6.16, 2.12, 1.74),
		}, 2.36, 1.22)

		groupId = 0
		stroke(crest, pt(-0.45, 18.54, 2.85), pt(0.71, 7.41, 3.71), 2.32 * s, 0.92, true)
		stroke(gold, pt(1.18, 17.87, 2.47), pt(4.35, 10.43, 3.81), 1.45 * s, 0.98, true)
		-- Trailing locks and split mantle, flaring away from the waist.
		stroke(cedar, pt(1.3, 16, 0.48), pt(3.4, 7.4, 1.2), 1.92 * s, 1.65, true)
		stroke(crest, pt(1.82, 16, 0.25), pt(4.65, 8.45, 0.35), 0.92 * s, 1.0, true)
		stroke(sap, pt(1.33, 9.18, 0), pt(1.92, 12.89, 0), 0.75, 2.22)
		-- Continuous, high-necked gown with an angled wrap on each side.
		part(
			cedar,
			cf(pt(0.83, 11.88, -1.31)) * CFrame.Angles(math.rad(12), math.rad(-s * 13), math.rad(-s * 6)),
			v(1.89, 1.65, 1.32)
		)
		stroke(gold, pt(0, 11.24, -2.28), pt(2.16, 12.82, -1.32), 0.43, 0.36)
		stroke(crest, pt(1.25, 15.82, -0.98), pt(3.42, 10.86, -1.2), 0.7 * s, 0.92, true)
	end
	part(sap, cf(0, 13.91, 2.07) * CFrame.Angles(math.rad(-7), 0, 0), v(4.23, 8.8, 2.64))
	box(crest, v(0, 18.79, 0.19), 4.66, 0.95, 4.25)
	box(sap, v(0, 17.81, 1.51), 4.91, 1.78, 2.62)
	for _, s in { -1, 1 } do
		stroke(leaf, v(0.04 * s, 18.59, 3.09), v(0.53 * s, 9.27, 4.15), 1.62 * s, 0.78, true)
		local at = v(2.02 * s, 19.21, -1.97)
		local tip = v(2.63 * s, 12.01, -1.59)
		local back = (at - tip).Unit
		local side = v(back.Y, -back.X, 0).Unit
		local up = side:Cross(back)
		part(
			gold,
			CFrame.fromMatrix((at + tip) / 2 + up * 1.82, -side, up, back),
			v(0.99, 3.64, (at - tip).Magnitude),
			true
		)
	end
	box(gold, v(0, 13.58, -0.14), 1.76, 1.72, 1.56)
	part(cedar, cf(0, 12.63, -1.14) * CFrame.Angles(math.rad(-27), 0, 0), v(3.35, 1.59, 1.3))
	part(cedar, cf(0, 10.67, -1.29) * CFrame.Angles(math.rad(20), 0, 0), v(3.18, 2.09, 0.94))
	box(bark, v(0, 11, 0), 3.09, 3.9, 2.35)
	box(gold, v(0, 9.28, 0), 3.76, 0.72, 3.48)
	box(crest, v(0, 11.37, -2.31), 1.19, 1.19, 0.28, 45)
	box(light, v(0, 11.37, -2.51), 0.74, 0.74, 0.22, 45)
	-- The hem spreads in every direction. Each panel starts inside the
	-- bodice and gathers down to a wider, slightly trailing bell at the floor.
	groupId, joint = 7, v(0, 9.18, 0)
	box(bark, v(0, 4.62, 0), 3.15, 9.24, 2.74)
	for i = 0, 9 do
		local a = math.rad(i * 36)
		local out = v(math.sin(a), 0, -math.cos(a))
		local tangent = v(-out.Z, 0, out.X)
		local radius = if i == 0 then 4.33 elseif i == 5 then 5.14 else 4.08
		local high = if i % 2 == 0 then 9.19 else 9.14
		local waist = if i == 0 or i == 5 then 1.47 else 0.83
		local height = high - 0.09
		local depth = radius - waist
		local frame =
			CFrame.fromMatrix(out * (waist + depth / 2) + v(0, high - height / 2, 0), tangent, v(0, 1, 0), -out)
		part(
			if i == 0 then ivory elseif i % 2 == 0 then bark else cedar,
			frame,
			v(if i == 0 then 2.63 else 2.44, height, depth),
			true
		)
		-- A softer raised fold on each seam, narrowing into the girdle.
		local hem = out * (radius + 0.33) + v(0, 0.3, 0)
		local neck = out * (waist + 0.13) + v(0, 8.89, 0)
		local back = (hem - neck).Unit
		local up = back:Cross(tangent)
		local fold = if i == 0 then leaf elseif i % 2 == 0 then sap else gold
		part(
			fold,
			CFrame.fromMatrix((hem + neck) / 2 + up * 0.34, tangent, up, back),
			v(if i == 0 then 0.51 else 1.02, 0.68, (hem - neck).Magnitude),
			true
		)
	end

	-- Relaxed arms. The sleeve narrows at the elbow and the forearm turns
	-- forward so each hand reads against the open space beside the gown.
	for _, s in { -1, 1 } do
		local shoulder = v(2.34 * s, 12.26, -0.88)
		local elbow = v(3.82 * s, 9.54, -1.42)
		local wrist = v(4.59 * s, 7.29, -2.82)
		local axis = (wrist - elbow).Unit
		local outer = v(-axis.Y * s, axis.X * s, 0).Unit
		groupId, joint = s * 4, shoulder
		stroke(cedar, shoulder, elbow, 1.36, 1.48)
		box(crest, shoulder, 1.65, 1.51, 1.7, s * 29)
		groupId, joint = s * 5, elbow
		box(bark, elbow, 1.13, 1.16, 1.21, s * 19)
		stroke(sap, elbow - axis * 0.15, wrist + axis * 0.24, 0.79, 0.93)
		stroke(sap, elbow + outer * 0.31, wrist + outer * 0.24, 0.39 * s, 0.96, true)
		stroke(gold, wrist - axis * 0.61, wrist - axis * 0.05, 1.07, 1.12)
		groupId, joint = s * 6, wrist
		local palm = wrist + v(-0.04 * s, -0.59, -0.31)
		local fingers = palm + v(-0.14 * s, -0.75, -0.075)
		stroke(sap, wrist - axis * 0.15, palm + v(0, -0.2, 0), 0.96, 0.77)
		stroke(cedar, palm + v(0, 0.06, 0), fingers + v(-0.12 * s, -0.17, 0.14), 0.8, 0.64)
		stroke(sap, palm + v(-0.28 * s, 0.23, -0.08), palm + v(-0.68 * s, -0.4, -0.25), 0.35, 0.43)
	end
	return model
end
return HeartwoodAvatar
