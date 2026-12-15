--!strict
-- HTR-01-AC1 (unit half; the visual half is the 12-shot judge in docs/notes/HTR-01.md): every heater
-- builds within <= 60 parts; the beam colour differs per tier (pairwise CIE76 distance >= 30); the
-- tiers climb in size (bounding volume) and detail (part count) so they can be ordered by look; each
-- has its own silhouette signature; the grip is hand-sized at the origin with the nozzle tip in front
-- of it (identity Tool.Grip holds it forward); budget proxies (Ball parts, one shadowless light, no
-- collisions or queries); and the held Tool (Systems/HeaterTool) is the same model for every player.

local QaTarget = require(script.Parent.QaTarget) :: any
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyData = require(Shared.Config.EconomyData) :: any
local HeaterModels = require(Shared.HeaterModels) :: any

local MAX_PARTS = 60
local MAX_BALLS = 3 -- Ball parts are the densest primitive; a triangle-budget proxy
local MAX_EXTENT = 4.5 -- studs: no heater dwarfs a 5-stud character
local MIN_DELTA_E = 30

-- sRGB -> CIE Lab (D65)
local function lab(c: Color3): Vector3
	local function lin(v: number): number
		return if v <= 0.04045 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4
	end
	local r, g, b = lin(c.R), lin(c.G), lin(c.B)
	local x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
	local y = 0.2126 * r + 0.7152 * g + 0.0722 * b
	local z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
	local function f(v: number): number
		return if v > 216 / 24389 then v ^ (1 / 3) else (24389 / 27 * v + 16) / 116
	end
	return Vector3.new(116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)))
end

local function deltaE(a: Color3, b: Color3): number
	local la, lb = lab(a), lab(b)
	-- Vector3 is float32 in Roblox; compute in doubles
	return math.sqrt((la.X - lb.X) ^ 2 + (la.Y - lb.Y) ^ 2 + (la.Z - lb.Z) ^ 2)
end

type Stats = { parts: number, balls: number, neon: number, min: Vector3, max: Vector3, volume: number }

local function measure(model: Instance): Stats
	local parts, balls, neon = 0, 0, 0
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			if d:IsA("Part") and d.Shape == Enum.PartType.Ball then
				balls += 1
			end
			if d.Material == Enum.Material.Neon then
				neon += 1
			end
			local cf, s = d.CFrame, d.Size / 2
			local rx, ry, rz = cf.RightVector, cf.UpVector, cf.LookVector
			local ext = Vector3.new(
				math.abs(rx.X) * s.X + math.abs(ry.X) * s.Y + math.abs(rz.X) * s.Z,
				math.abs(rx.Y) * s.X + math.abs(ry.Y) * s.Y + math.abs(rz.Y) * s.Z,
				math.abs(rx.Z) * s.X + math.abs(ry.Z) * s.Y + math.abs(rz.Z) * s.Z
			)
			lo = lo:Min(cf.Position - ext)
			hi = hi:Max(cf.Position + ext)
		end
	end
	local size = hi - lo
	return { parts = parts, balls = balls, neon = neon, min = lo, max = hi, volume = size.X * size.Y * size.Z }
end

return function(t: any)
	t.test("HTR-01-AC1 every heater: <= 60 parts, grip, tip, light, budget proxies", function()
		for tier, h in EconomyData.heaters do
			local model = Instance.new("Model")
			local handle = HeaterModels.build(tier, model)
			local st = measure(model)
			t.expect(st.parts >= 6 and st.parts <= MAX_PARTS).toBe(true)
			t.expect(st.balls <= MAX_BALLS).toBe(true)
			local size = st.max - st.min
			t.expect(math.max(size.X, size.Y, size.Z) <= MAX_EXTENT).toBe(true)
			-- grip: the same small invisible Handle at the origin for every tier (the visible grip is the
			-- raked Grip, its plate and the guard: the fist test below)
			t.expect(handle.Name).toBe("Handle")
			t.expect((handle.Size - Vector3.one * 0.2).Magnitude < 1e-4).toBe(true)
			t.expect(handle.Transparency).toBe(1)
			t.expect(handle.CFrame.Position.Magnitude < 1e-6).toBe(true)
			t.expect(handle.CFrame.LookVector:Dot(Vector3.new(0, 0, -1)) > 0.9999).toBe(true)
			-- the tip: under the Handle, above the grip, in front of the hand and of every part
			local tips = 0
			for _, d in model:GetDescendants() do
				if d:IsA("Attachment") and d.Name == "Tip" then
					tips += 1
				end
			end
			t.expect(tips).toBe(1)
			local found = handle:FindFirstChild("Tip")
			t.expect(found ~= nil and found:IsA("Attachment")).toBe(true)
			local tip = found :: Attachment
			t.expect(tip.Position.Y > 0.3).toBe(true)
			t.expect(tip.Position.Z < -0.4).toBe(true)
			if tip.Position.Z > st.min.Z + 0.06 then
				error(`{h.id}: a part reaches {tip.Position.Z - st.min.Z} studs past the tip`, 0)
			end
			-- one shadowless light at the mouth
			local lights = {}
			for _, d in model:GetDescendants() do
				if d:IsA("Light") then
					table.insert(lights, d)
				end
			end
			t.expect(#lights).toBe(1)
			local light = lights[1] :: PointLight
			t.expect(light:IsA("PointLight")).toBe(true)
			t.expect(light.Shadows).toBe(false)
			t.expect(light.Range <= 8).toBe(true)
			t.expect(light.Color).toBe(HeaterModels.recipe(tier).glow)
			-- no collisions, queries, touches, shadows or mass; everything welded to the Handle
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					t.expect(d.CanCollide).toBe(false)
					t.expect(d.CanQuery).toBe(false)
					t.expect(d.CanTouch).toBe(false)
					t.expect(d.CastShadow).toBe(false)
					t.expect(d.Massless).toBe(true)
					t.expect(d.Anchored).toBe(false)
					if d ~= handle then
						local weld = d:FindFirstChildOfClass("WeldConstraint")
						t.expect(weld ~= nil and weld.Part0 == handle and weld.Part1 == d).toBe(true)
					end
				end
			end
			-- the attributes the beam and the UI read
			t.expect(model:GetAttribute("HeaterTier")).toBe(tier)
			t.expect(model:GetAttribute("HeaterId")).toBe(h.id)
			t.expect(model:GetAttribute("HeaterName")).toBe(h.name)
			t.expect(model:GetAttribute("BeamColor")).toBe(HeaterModels.recipe(tier).glow)
			t.expect(model:GetAttribute("BeamCore")).toBe(HeaterModels.recipe(tier).core)
			model:Destroy()
		end
	end)

	t.test("HTR-01 the fist grips a raked handle (owner screenshots 2026-12-04, five rounds)", function()
		local fist = HeaterModels.FIST
		local grip = HeaterModels.GRIP
		local fingers = HeaterModels.FINGERS
		-- the owner's fist measured in grip space (raycasts on the real RightHand): underside -0.34..-0.372,
		-- fingers' top 0.28
		t.expect(fist.min.Y <= -0.34 + 1e-3 and fist.min.Y >= -0.372 - 1e-3).toBe(true)
		t.expect(math.abs(fist.max.Y - fingers.top) < 1e-3).toBe(true)
		-- raked like a pistol's (owner brief: 15-20 degrees back), as deep as a grip, side faces clear of
		-- the finger surfaces: the right one inside the finger backs, the left one outside the fingertips
		-- (faces near the fingers flickered in patches)
		t.expect(grip.rake >= 15 and grip.rake <= 20).toBe(true)
		t.expect(grip.depth >= 0.3 and grip.right - grip.left >= 0.24).toBe(true)
		t.expect(grip.left <= fingers.tipsX - 0.015).toBe(true)
		t.expect(grip.right <= fingers.backsX - 0.015).toBe(true)
		-- from the palm side the panel shows as a strip between the fingertips and the palm: its front
		-- takes at most the fingertips' last 0.1, its back runs into the palm
		t.expect(grip.panelFront >= fingers.tipsEnd - 0.1 and grip.panelFront <= fingers.palmEdge - 0.08).toBe(true)
		t.expect(grip.panelBack > fingers.palmEdge + 0.03).toBe(true)
		-- the frame stops just above the index finger, which sits inside the trigger guard
		t.expect(HeaterModels.FRAME_Y - fingers.top >= 0.015 and HeaterModels.FRAME_Y - fingers.top <= 0.05).toBe(true)
		t.expect(HeaterModels.STUB <= 0.17).toBe(true)
		-- a part's box in grip space
		local function box(d: BasePart): (Vector3, Vector3)
			local cf, half = d.CFrame, d.Size / 2
			local rx, ry, rz = cf.RightVector, cf.UpVector, cf.LookVector
			local ext = Vector3.new(
				math.abs(rx.X) * half.X + math.abs(ry.X) * half.Y + math.abs(rz.X) * half.Z,
				math.abs(rx.Y) * half.X + math.abs(ry.Y) * half.Y + math.abs(rz.Y) * half.Z,
				math.abs(rx.Z) * half.X + math.abs(ry.Z) * half.Y + math.abs(rz.Z) * half.Z
			)
			return cf.Position - ext, cf.Position + ext
		end
		local function part(model: Instance, name: string, id: string): BasePart
			local found = model:FindFirstChild(name)
			if not found or not found:IsA("BasePart") then
				error(`{id}: no {name}`, 0)
			end
			return found
		end
		local function contains(d: BasePart, p: Vector3): boolean
			local q = d.CFrame:PointToObjectSpace(p)
			local s = d.Size / 2 + Vector3.one * 1e-3
			return math.abs(q.X) <= s.X and math.abs(q.Y) <= s.Y and math.abs(q.Z) <= s.Z
		end
		local handleParts = { GripStrap = true, Grip = true, GripEnd = true }
		for tier, h in EconomyData.heaters do
			local r = HeaterModels.recipe(tier)
			local model = Instance.new("Model")
			local handle = HeaterModels.build(tier, model)
			for _, gone in { "GripPost", "GripButt", "GripLow", "GripCap" } do
				t.expect(model:FindFirstChild(gone)).toBe(nil)
			end
			local strap = part(model, "GripStrap", h.id)
			local panel = part(model, "Grip", h.id)
			local gEnd = part(model, "GripEnd", h.id)
			local base = part(model, "GripBase", h.id)
			-- one object with the body: the handle in the body's colour (a glass orb's in its metal accent)
			for _, p in { strap, panel, gEnd } do
				t.expect(p.Color).toBe(if r.body == "orb" then r.accent else r.color)
			end
			-- strap and end raked by GRIP.rake with the top leaning forward; the panel upright
			for _, p in { strap, gEnd } do
				local up = p.CFrame.UpVector
				t.expect(up.Z < 0).toBe(true)
				t.expect(math.abs(math.deg(math.acos(math.clamp(up.Y, -1, 1))) - grip.rake) < 0.5).toBe(true)
			end
			t.expect(panel.CFrame.UpVector.Y > 0.9999).toBe(true)
			-- the strap runs from inside the hand up into the frame or body, the panel through the whole
			-- fist, the end from inside the fist to a short end under it
			local slo, shi = box(strap)
			t.expect(slo.Y < fingers.top and shi.Y >= HeaterModels.FRAME_Y + 0.05).toBe(true)
			local plo, phi = box(panel)
			t.expect(plo.Y <= fist.min.Y + 1e-3 and phi.Y > HeaterModels.FRAME_Y).toBe(true)
			local elo, ehi = box(gEnd)
			t.expect(ehi.Y > fist.min.Y and elo.Y < fist.min.Y - 0.08).toBe(true)
			t.expect(math.abs(base.CFrame.UpVector:Dot(gEnd.CFrame.UpVector) - 1) < 1e-3).toBe(true) -- square to it
			t.expect(base.Color).toBe(r.accent)
			-- the frame (an orb's mount) covers the handle's top and the guard post
			local seat = model:FindFirstChild("Frame") or model:FindFirstChild("Mount")
			t.expect(seat ~= nil).toBe(true)
			local f = seat :: BasePart
			local flo, fhi = box(f)
			t.expect(math.abs(flo.Y - HeaterModels.FRAME_Y) < 1e-3).toBe(true)
			t.expect(fhi.Y >= 0.34).toBe(true) -- reaches the body's bottom: no gap under the body
			-- and covers the handle's top across its width and back over the strap (a narrow frame left the
			-- handle's top showing in steps under the slide, round-3 review 2026-12-04)
			local strapBackAtFrame = grip.front
				- HeaterModels.FRAME_Y * math.tan(math.rad(grip.rake))
				+ grip.depth / math.cos(math.rad(grip.rake))
			if flo.X > grip.left + 1e-3 or fhi.X < grip.right - 1e-3 or fhi.Z < strapBackAtFrame - 0.02 then
				error(`{h.id}: the {f.Name} does not cover the handle's top`, 0)
			end
			local lowest, lowestName = math.huge, ""
			for _, d in model:GetDescendants() do
				if not d:IsA("BasePart") or d == handle then
					continue
				end
				local lo, hi = box(d)
				if lo.Y < lowest then
					lowest, lowestName = lo.Y, d.Name
				end
				-- only the handle reaches into the fist; nothing but its lower pieces hangs below the index
				-- finger (a guard under the fist read as a broken bracket)
				local inside = lo.X < fist.max.X
					and hi.X > fist.min.X
					and lo.Y < fist.max.Y - 1e-3
					and hi.Y > fist.min.Y + 1e-3
					and lo.Z < fist.max.Z
					and hi.Z > fist.min.Z
				if inside and not handleParts[d.Name] then
					error(`{h.id}: {d.Name} reaches into the fist`, 0)
				end
				if d ~= panel and d ~= gEnd and d ~= base and lo.Y < fist.min.Y + 0.3 then
					error(`{h.id}: {d.Name} hangs down to {lo.Y}, below the index finger`, 0)
				end
			end
			-- what shows below the fist is the handle's slanted end and its plate, at most STUB
			t.expect(lowestName == "GripBase" or lowestName == "GripEnd").toBe(true)
			if fist.min.Y - lowest > HeaterModels.STUB + 1e-3 then
				error(`{h.id}: shows {fist.min.Y - lowest} studs below the fist (max {HeaterModels.STUB})`, 0)
			end
			-- the trigger guard is a square ring in the frame's colour hanging from the frame in front of the
			-- knuckles: both posts rise into the frame and stand on the bar's ends; a thin trigger at its
			-- back leaves the front of the opening clear; nothing of it in the fist
			local gd = HeaterModels.GUARD
			t.expect(model:FindFirstChild("GuardCorner")).toBe(nil) -- a chamfer read as a zigzag
			local post = part(model, "GuardPost", h.id)
			local bar = part(model, "Guard", h.id)
			local backPost = part(model, "GuardBack", h.id)
			local trigger = part(model, "Trigger", h.id)
			for _, p in { post, bar, backPost } do
				t.expect(p.Color).toBe(f.Color)
				local _, phi2 = box(p)
				if p ~= bar then
					t.expect(
						phi2.Y > HeaterModels.FRAME_Y and contains(f, Vector3.new(0, phi2.Y - 0.005, p.Position.Z))
					)
						.toBe(true)
				end
			end
			local blo, bhi = box(bar)
			t.expect(contains(post, Vector3.new(0, gd.y, blo.Z + 0.005))).toBe(true)
			t.expect(contains(backPost, Vector3.new(0, gd.y, bhi.Z - 0.005))).toBe(true)
			t.expect(blo.Y >= fist.min.Y + 0.3).toBe(true)
			local _, backhi = box(backPost)
			t.expect(backhi.Z < fist.min.Z).toBe(true)
			local tlo, thi = box(trigger)
			local _, posthi = box(post)
			local backlo = box(backPost)
			t.expect(tlo.Y > bhi.Y and thi.Z < backlo.Z and tlo.Z - posthi.Z >= 0.05).toBe(true)
			model:Destroy()
		end
	end)

	t.test("HTR-01 the Pocket Heater's sight is a small dull rear sight (owner 2026-12-04: a lamp)", function()
		local r = HeaterModels.recipe(1)
		local model = Instance.new("Model")
		HeaterModels.build(1, model)
		t.expect(model:FindFirstChild("SightLens")).toBe(nil)
		local backZ = 0.22 -- the box body's back end (HeaterModels.build)
		for _, name in { "RearSightL", "RearSightR" } do
			local found = model:FindFirstChild(name)
			if not found or not found:IsA("BasePart") then
				error(`no {name}`, 0)
			end
			local s = found
			t.expect(s.Material ~= Enum.Material.Neon).toBe(true)
			t.expect(s.Color).toBe(r.accent)
			t.expect(math.max(s.Size.X, s.Size.Y, s.Size.Z) <= 0.08).toBe(true)
			t.expect(s.Position.Z > backZ - r.len * 0.2).toBe(true) -- on the back fifth of the slide
		end
		model:Destroy()
	end)

	t.test("HTR-01 the owner's raised view sees the fingers on every tier (tier review 2026-12-04)", function()
		-- real raycasts on each heater (anchored, queryable copies far above the map) from the owner's
		-- raised view to the curled fingers: only the handle, frame and guard may stand in between (side
		-- pods and tanks, ribs hanging below the body and a wide box's flank hid the fist)
		local view = HeaterModels.OWNER_VIEW
		local allowed = {
			GripStrap = true,
			Grip = true,
			GripEnd = true,
			GripBase = true,
			Frame = true,
			Mount = true,
			GuardPost = true,
			Guard = true,
			GuardBack = true,
			Trigger = true,
			Handle = true, -- the invisible weld root
		}
		local origin = CFrame.new(0, 5000, 0)
		for tier, h in EconomyData.heaters do
			local model = Instance.new("Model")
			HeaterModels.build(tier, model, origin, true) -- grip space at `origin`, anchored
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					d.CanQuery = true
				end
			end
			model.Parent = workspace
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances = { model }
			local blocked: string? = nil
			for _, finger in view.fingers do
				local from = origin:PointToWorldSpace(view.camera)
				local to = origin:PointToWorldSpace(finger)
				local hit = workspace:Raycast(from, to - from, params)
				if hit and not allowed[hit.Instance.Name] then
					blocked = `{hit.Instance.Name} hides the fingers at {finger}`
					break
				end
			end
			model:Destroy()
			if blocked then
				error(`{h.id}: {blocked}`, 0)
			end
		end
	end)

	t.test("HTR-01-AC1 the beam colour differs per tier (CIE76 >= 30 between any two)", function()
		local list = HeaterModels.recipes
		local worst, pair = math.huge, ""
		for i = 1, #list do
			for j = i + 1, #list do
				local d = deltaE(list[i].glow, list[j].glow)
				if d < worst then
					worst, pair = d, `{list[i].id}/{list[j].id}`
				end
			end
		end
		if worst < MIN_DELTA_E then
			error(`beam colours too close: {pair} dE {worst}`, 0)
		end
		-- the Pocket Heater keeps the beam colour players saw before HTR-01
		t.expect(list[1].glow).toBe(Color3.fromHex("#FF9A3C"))
	end)

	t.test("HTR-01-AC1 the tiers climb: bigger and more detailed each tier, distinct silhouettes", function()
		local prev: Stats? = nil
		local seen: { [string]: string } = {}
		for tier, h in EconomyData.heaters do
			local r = HeaterModels.recipe(tier)
			local model = Instance.new("Model")
			HeaterModels.build(tier, model)
			local st = measure(model)
			model:Destroy()
			if prev then
				if st.parts <= prev.parts then
					error(`{h.id}: {st.parts} parts, not more than tier {tier - 1} ({prev.parts})`, 0)
				end
				if st.volume <= prev.volume then
					error(`{h.id}: bounding volume {st.volume} not above tier {tier - 1} ({prev.volume})`, 0)
				end
			end
			prev = st
			-- silhouette: body, nozzle, signature piece and the big add-ons together are unique
			local sig = `{r.body}|{r.nozzle}|{r.crest}|{r.tanks}|{r.pods}|{r.stock}|{r.sight}|{r.spikes > 0}`
			if seen[sig] then
				error(`{h.id} has the same silhouette signature as {seen[sig]}`, 0)
			end
			seen[sig] = h.id
		end
	end)

	t.test("HTR-01 the held Tool is the shared model (what every player sees)", function()
		if not RunService:IsRunning() then
			t.skip("needs Play (requires the server's HeaterTool and PlayerData)")
		end
		local HeaterTool = require(ServerScriptService:WaitForChild("Server").Systems.HeaterTool) :: any
		for _, tier in { 1, 6, 12 } do
			local tool = HeaterTool.make(tier)
			local model = Instance.new("Model")
			HeaterModels.build(tier, model)
			t.expect(tool:IsA("Tool")).toBe(true)
			t.expect(tool.RequiresHandle).toBe(true)
			t.expect(tool.CanBeDropped).toBe(false)
			t.expect(tool.Grip).toBe(CFrame.identity)
			t.expect(tool:GetAttribute("HeaterTier")).toBe(tier)
			t.expect(tool:GetAttribute("BeamColor")).toBe(model:GetAttribute("BeamColor"))
			t.expect(measure(tool).parts).toBe(measure(model).parts)
			t.expect((tool:FindFirstChild("Handle") :: Instance):FindFirstChild("Tip") ~= nil).toBe(true)
			tool:Destroy()
			model:Destroy()
		end
	end)

	t.test("HTR-01 the grip weld sits on the hand's RightGripAttachment (where the post was fitted)", function()
		if not RunService:IsRunning() then
			t.skip("needs Play (requires the server's HeaterTool and PlayerData)")
		end
		local HeaterTool = require(ServerScriptService:WaitForChild("Server").Systems.HeaterTool) :: any
		-- a stand-in character with the owner's mesh-hand attachment and the legacy weld seen at spawn
		local character = Instance.new("Model")
		local hand = Instance.new("Part")
		hand.Name = "RightHand"
		hand.Parent = character
		local att = Instance.new("Attachment")
		att.Name = "RightGripAttachment"
		att.CFrame = CFrame.new(0.117, -0.0585, -0.002) * CFrame.Angles(-math.pi / 2, 0, 0)
		att.Parent = hand
		local tool = HeaterTool.make(6)
		tool.Parent = character
		local weld = Instance.new("Weld")
		weld.Name = "RightGrip"
		weld.Part0 = hand
		weld.Part1 = tool:FindFirstChild("Handle") :: BasePart
		weld.C0 = CFrame.new(0, -0.2, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
		weld.Parent = hand
		t.expect(HeaterTool.seat(character, tool)).toBe(true)
		t.expect(weld.C0).toBe(att.CFrame)
		-- an arm without the attachment (R6) keeps the engine's weld
		att:Destroy()
		weld.C0 = CFrame.new(0, -1, 0)
		t.expect(HeaterTool.seat(character, tool)).toBe(false)
		t.expect(weld.C0).toBe(CFrame.new(0, -1, 0))
		character:Destroy()
		-- an unequipped heater comes back from the Backpack, seated; one left outside the Backpack (an old
		-- character after a respawn) stays there, so two heaters never unequip each other in a loop
		local p = QaTarget.player()
		local c = p and p.Character
		local hum = c and c:FindFirstChildOfClass("Humanoid")
		local held = p and HeaterTool.equip(p)
		if p and c and hum and held then
			hum:UnequipTools()
			local deadline = os.clock() + 2
			while held.Parent ~= c and os.clock() < deadline do
				task.wait(0.05)
			end
			t.expect(held.Parent).toBe(c)
			task.wait(0.3)
			local rh = c:FindFirstChild("RightHand")
			local ra = rh and rh:FindFirstChild("RightGripAttachment")
			local rw = rh and rh:FindFirstChild("RightGrip")
			if ra and rw and rw:IsA("Weld") then
				t.expect((rw.C0.Position - (ra :: Attachment).CFrame.Position).Magnitude < 1e-3).toBe(true)
			end
			local old = Instance.new("Model")
			held.Parent = old
			task.wait(0.3)
			t.expect(held.Parent).toBe(old)
			old:Destroy()
			local fresh = HeaterTool.equip(p)
			t.expect(fresh ~= nil and fresh.Parent == c).toBe(true)
			local count = 0
			for _, holder in { c, p:FindFirstChildOfClass("Backpack") } do
				for _, child in (holder :: Instance):GetChildren() do
					if child:IsA("Tool") and child:GetAttribute("HeaterTier") ~= nil then
						count += 1
					end
				end
			end
			t.expect(count).toBe(1)
		end
		-- every player in the session holds the heater on the attachment
		for _, player in Players:GetPlayers() do
			local pc = player.Character
			local h = pc and pc:FindFirstChild("RightHand")
			local tool2 = HeaterTool.find(player)
			local a = h and h:FindFirstChild("RightGripAttachment")
			local w = h and h:FindFirstChild("RightGrip")
			if a and w and w:IsA("Weld") and tool2 and tool2.Parent == pc then
				t.expect((w.C0.Position - (a :: Attachment).CFrame.Position).Magnitude < 1e-3).toBe(true)
			end
		end
	end)
end
