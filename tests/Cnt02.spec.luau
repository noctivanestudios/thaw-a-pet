--!strict
-- CNT-02: variants (GAME_SPEC §3 Variants; spec rev 48). Offline in Lune with the DOM
-- (`lune run tools/sim/run_specs.luau Cnt02.spec`) and in Studio.
--   AC1 unit: a size 2.2 Golden ★3 pet has one look (Logic/PetLook) in the ice, card, exhibit,
--       follower and trade preview: the same palette and sparkle; the star badge in the card and the
--       trade preview only (rev 87); the world-size scale in every view but the exhibit's pedestal fit
--       (rev 38).
--   AC1 build: Shared/PetDisplay draws those looks: the same model size in the world views, the
--       palette, the sparkle (a world emitter, a UI twinkle in ViewportFrames), the drawn UI star badge.
--   Rev 87 (owner 2026-12-05: "why do you show the pet's evolution number next to its name?"): no star
--       badge or star count is ever built in the world, over a follower or on an exhibit.
--   Rev 48 (owner: "the pet's size inside the ice must match the size it will be after the thaw"):
--       every species in every block class it may hold, at both ends of the class's size range, stands
--       inside its block at its world size (true part boxes, the ice pose); the block grows only when
--       the zone's shape cannot hold it (spec rev 127: the block's pet is that model at every
--       distance, so there is no far silhouette to check).
--   The world effects budget (nearest first, caps, Low effects).
--   Bestiary looks (owner: "if you've caught a colour, you should be able to switch the Bestiary
--       preview to it"): swatch states and the default look; on the 13 HUD frames every swatch is a
--       48 px target (Codex audit B15a), 12 px apart, inside the entry's lines with its selected ring.
-- Engine only (skipped offline: Lune has no Model:GetBoundingBox): the trade preview viewport.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetsConfig = require(Shared.Config.Pets) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local Variants = require(Shared.Config.Variants) :: any
local UiText = require(Shared.Config.UiText) :: any
local PetLook = require(Shared.Logic.PetLook) :: any
local PetLogic = require(Shared.Logic.PetLogic) :: any
local PetInfo = require(Shared.Logic.PetInfo) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local IceLodLogic = require(Shared.Logic.IceLodLogic) :: any
local ExhibitLogic = require(Shared.Logic.ExhibitLogic) :: any
local ExhibitSize = require(Shared.Config.ExhibitSize) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local BestiaryLayout = require(Shared.Logic.BestiaryLayout) :: any
local PetBuilder = require(Shared.PetBuilder) :: any
local PetDisplay = require(Shared.PetDisplay) :: any

local EPS = 1e-6
local AC1 = { sp = "birch_fawn", sz = 2.2, va = "golden", stars = 3 }
local FIVE = { "ice", "card", "exhibit", "follower", "trade" }

-- HUD device frames (as tests/PetsPanel.spec)
local DEVICES: { any } = {
	{ name = "320 px safe width (small portrait phone)", w = 320, h = 548, touch = true },
	{ name = "667x375 phone", w = 666, h = 316, touch = true },
	{ name = "Galaxy A06 800x360", w = 705, h = 280, touch = true },
	{ name = "Galaxy A16", w = 685, h = 280, touch = true },
	{ name = "iPhone 17 Pro", w = 750, h = 323, touch = true },
	{ name = "iPhone 16 Pro Max", w = 832, h = 361, touch = true },
	{ name = "Fire HD 10", w = 959, h = 541, touch = true },
	{ name = "iPad 10th gen", w = 1179, h = 761, touch = true },
	{ name = "Average Windows", w = 1365, h = 710, touch = false },
	{ name = "HD 1080", w = 1919, h = 1021, touch = false },
	{ name = "Console 1080 (Large)", w = 1919, h = 1021, touch = false, large = true },
	{ name = "portrait phone 390x750", w = 390, h = 750, touch = true },
	{ name = "narrow desktop window 560x800", w = 560, h = 800, touch = false },
}

-- The panel body in logical px: HudLayout.card minus HudController's card insets (16 / 64 / 16 / 16).
local function bodyOf(dev: any): (number, number)
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
	local cw, ch = HudLayout.card(l)
	return cw - 32, ch - 80
end

local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-6)
end

local function sameColor(a: Color3, b: Color3): boolean
	return near(a.R, b.R, 1e-3) and near(a.G, b.G, 1e-3) and near(a.B, b.B, 1e-3)
end

local function inside(r: any, w: number, h: number): boolean
	return r.x >= -EPS and r.y >= -EPS and r.x + r.w <= w + EPS and r.y + r.h <= h + EPS and r.w > 0 and r.h > 0
end

local function parts(m: Instance): { BasePart }
	local out = {}
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(out, d)
		end
	end
	return out
end

local function emitterOf(m: Model): ParticleEmitter?
	for _, d in m:GetDescendants() do
		if d:IsA("ParticleEmitter") then
			return d
		end
	end
	return nil
end

local function countText(root: Instance): string?
	for _, d in root:GetDescendants() do
		if d:IsA("TextLabel") and d.Name == "Count" then
			return d.Text
		end
	end
	return nil
end

-- Problems with a swatch row of `content` px (BestiaryLayout.swatches): every target 48 px or more (the
-- §8 touch floor; 44 before Codex audit B15a),
-- each ring inside the row, neighbours in a row exactly GAP apart (rings never meet).
local function swatchProblems(S: any, content: number): { string }
	local bad = {}
	local R, G = BestiaryLayout.RING, BestiaryLayout.GAP
	for i, r in S.rects do
		if r.w < 48 or r.h < 48 then
			table.insert(bad, `swatch {i} under 48 px`)
		end
		if r.x - R < -EPS or r.x + r.w + R > content + EPS or r.y - R < -EPS or r.y + r.h + R > S.h + EPS then
			table.insert(bad, `swatch {i} ring outside the row`)
		end
		local nxt = S.rects[i + 1]
		if nxt and near(nxt.y, r.y) then
			if not near(nxt.x - (r.x + r.w), G) then
				table.insert(bad, `swatches {i}-{i + 1} not {G} px apart`)
			end
		elseif nxt and nxt.y < r.y + r.h + G - EPS then
			table.insert(bad, `row of swatch {i + 1} not {G} px below`)
		end
	end
	if 2 * R >= G then
		table.insert(bad, "rings meet inside the gap")
	end
	return bad
end

return function(t: any)
	t.test("CNT-02-AC1 unit: a size 2.2 Golden ★3 pet has one look in all five views", function()
		local looks = {}
		for _, view in FIVE do
			local look = PetLook.describe(AC1, view)
			t.expect(look ~= nil).toBe(true)
			looks[view] = look
		end
		local world = PetLogic.worldScale(AC1.sp, AC1.sz)
		t.expect(world > 0).toBe(true)
		local recipe = tonumber(PetsConfig.byId[AC1.sp].p.s) or 1
		for _, view in FIVE do
			local look = looks[view]
			t.expect(look.variant).toBe("golden")
			t.expect(look.palette).toBe(Variants.byId.golden)
			t.expect(look.stars).toBe(3)
			-- rev 87: the badge only in the UI views, never in the world
			t.expect(`{view} {look.badge}`).toBe(`{view} {if look.world then 0 else 3}`)
			t.expect(look.sparkle ~= nil).toBe(true)
			t.expect(sameColor(look.sparkle.color, Variants.byId.golden.sparkle)).toBe(true)
			t.expect(look.sparkle.rate).toBe(Variants.byId.golden.rate)
			-- the sparkle is sized to the model in every view
			t.expect(near(look.sparkle.size, Variants.SPARKLE_SIZE * look.scale * recipe)).toBe(true)
			if view == "exhibit" then
				-- its real relative size on show (spec rev 130): the shared base scale of the world size,
				-- capped only by the slot's room (no slot: the tightest room)
				local width, length = PetLogic.speciesFootprint(AC1.sp)
				local fit = ExhibitLogic.showScale(
					world,
					width,
					length,
					PetLogic.speciesTallest(AC1.sp),
					ExhibitLogic.slotRoom(nil)
				)
				t.expect(near(look.scale, fit)).toBe(true)
				t.expect(look.scale <= world * ExhibitSize.baseScale + 1e-9).toBe(true)
			else
				-- the ice, the follower (the runner's size; rev 65 shrinks only huge followers) and the
				-- framed views build the same model
				t.expect(near(look.scale, world)).toBe(true)
			end
		end
		-- inside the ice the pet is one flat tint of its variant (R2); everywhere else its palette
		t.expect(sameColor(looks.ice.tint, Variants.byId.golden.ice)).toBe(true)
		for _, view in { "card", "exhibit", "follower", "trade" } do
			t.expect(looks[view].tint == nil).toBe(true)
		end
		t.expect(looks.ice.world and looks.follower.world and looks.exhibit.world).toBe(true)
		t.expect(looks.card.frame and looks.trade.frame).toBe(true)
		-- bad input: unknown species or view, odd variants and stars
		t.expect(PetLook.describe({ sp = "nope", sz = 1 }, "card") == nil).toBe(true)
		t.expect(PetLook.describe(AC1, "nowhere") == nil).toBe(true)
		local odd = PetLook.describe({ sp = AC1.sp, sz = 0 / 0, va = "rainbow", stars = 99 }, "card")
		t.expect(odd.variant).toBe("normal")
		t.expect(odd.sparkle == nil).toBe(true)
		t.expect(odd.stars).toBe(5)
		t.expect(PetLook.badge(1)).toBe(0)
		t.expect(PetLook.badge(2)).toBe(2)
		t.expect(PetLook.badge(-3)).toBe(0)
	end)

	t.test("CNT-02-AC1 build: the views draw the same model size, palette, sparkle; the UI star badge", function()
		local looks = {}
		for _, view in FIVE do
			looks[view] = PetLook.describe(AC1, view)
		end
		local ice = PetDisplay.model(looks.ice)
		local follower = PetDisplay.model(looks.follower)
		local card = PetDisplay.model(looks.card)
		local trade = PetDisplay.model(looks.trade)
		local exhibit = PetDisplay.model(looks.exhibit)
		-- the same size in the ice and after the thaw (rev 48), and the same model in the framed views
		local hIce = ice:GetAttribute("Height") :: number
		for _, m in { follower, card, trade } do
			t.expect(near(m:GetAttribute("Height") :: number, hIce, 1e-4)).toBe(true)
			t.expect(near(m:GetAttribute("Length") :: number, ice:GetAttribute("Length") :: number, 1e-4)).toBe(true)
		end
		-- the palette: every non-ice view recolours the body the same way; the ice is the flat tint
		local duplicate = follower:Clone()
		t.expect(duplicate.PrimaryPart == duplicate:FindFirstChild("Body") and duplicate.PrimaryPart ~= nil).toBe(true)
		duplicate:Destroy()
		local body = (follower :: any).Body :: BasePart
		for _, m in { card, trade, exhibit } do
			t.expect(sameColor((m :: any).Body.Color, body.Color)).toBe(true)
		end
		local plain = PetBuilder.build(AC1.sp, "normal", { sparkle = false })
		t.expect(sameColor(body.Color, (plain :: any).Body.Color)).toBe(false)
		for _, p in parts(ice) do
			t.expect(sameColor(p.Color, Variants.byId.golden.ice)).toBe(true)
		end
		-- the sparkle: a tagged world emitter in the ice, follower and exhibit; none inside ViewportFrame
		-- models (they render no particles): a UI twinkle in the sparkle colour instead
		for _, m in { ice, follower, exhibit } do
			local e = emitterOf(m)
			t.expect(e ~= nil).toBe(true)
			local pe = e :: ParticleEmitter
			t.expect(sameColor(pe.Color.Keypoints[1].Value, Variants.byId.golden.sparkle)).toBe(true)
			t.expect(pe.Rate).toBe(Variants.byId.golden.rate)
			t.expect(pe:HasTag(PetDisplay.TAG_SPARKLE)).toBe(true)
		end
		t.expect(emitterOf(card) == nil and emitterOf(trade) == nil).toBe(true)
		local host = Instance.new("Frame")
		local overlay = PetDisplay.uiSparkle(host, looks.card)
		t.expect(overlay ~= nil).toBe(true)
		local bars = 0
		for _, d in (overlay :: Frame):GetDescendants() do
			if d:IsA("Frame") and d.BackgroundTransparency < 1 then
				bars += 1
				t.expect(sameColor(d.BackgroundColor3, Variants.byId.golden.sparkle)).toBe(true)
			end
		end
		t.expect(bars).toBe(2 * #PetDisplay.TWINKLES)
		t.expect(PetDisplay.uiSparkle(host, PetLook.describe({ sp = AC1.sp, sz = 1 }, "card")) == nil).toBe(true)
		-- the star badge: a drawn plate (a star and "3") on the Pets card and in the trade preview; never
		-- for a ★1 pet, never in the world (rev 87: no world or surface badge exists)
		local ui = PetDisplay.starBadge(host, 24)
		t.expect(PetDisplay.setStars(ui, 3)).toBe(36)
		t.expect(ui.frame.Visible).toBe(true)
		t.expect(ui.count.Text).toBe("3")
		t.expect(PetDisplay.setStars(ui, 1)).toBe(0)
		t.expect(ui.frame.Visible).toBe(false)
		-- drawn, never a glyph (Ui.spec lint: nothing above U+2000): badge texts, the detail chip's
		-- reference and the evolve line (no star text of its own since QA 2026-12-04: "N more like this")
		local texts = { ui.count.Text, UiText.collection.evolveMore }
		for _, c in PetInfo.reference().chips do
			table.insert(texts, c)
		end
		for _, s in texts do
			for _, cp in utf8.codes(s) do
				t.expect(cp <= 0x2000).toBe(true)
			end
		end
		for _, m in { ice, follower, card, trade, exhibit, plain } do
			m:Destroy()
		end
		host:Destroy()
	end)

	t.test("CNT-02 trade preview (TRD-01 seam): one call draws the trade look with its badge", function()
		local probe = Instance.new("Model")
		local ok = pcall(function()
			return (probe :: any):GetBoundingBox()
		end)
		probe:Destroy()
		if not ok then
			t.skip("needs the engine (Model:GetBoundingBox)")
		end
		local holder = PetDisplay.tradePreview(AC1, 1)
		t.expect(holder ~= nil).toBe(true)
		local h = holder :: Frame
		local found = h:FindFirstChildWhichIsA("ViewportFrame")
		t.expect(found ~= nil).toBe(true)
		local v = found :: ViewportFrame
		t.expect((v.CurrentCamera :: any) ~= nil).toBe(true)
		-- Studio 2026-12-05: a ViewportFrame does not render GuiObjects nested in it (the badge read as
		-- an empty gold plate), so nothing 2D sits inside it; the marks are its siblings, above it
		for _, d in v:GetDescendants() do
			t.expect(`{d.Name} in the viewport {d:IsA("GuiObject")}`).toBe(`{d.Name} in the viewport false`)
		end
		local model = v:FindFirstChildWhichIsA("Model")
		t.expect(model ~= nil).toBe(true)
		local m = model :: Model
		t.expect(m:GetAttribute("LookView")).toBe("trade")
		t.expect(m:GetAttribute("Variant")).toBe("golden")
		t.expect(m:GetAttribute("Stars")).toBe(3)
		t.expect(
			near(
				m:GetAttribute("Height") :: number,
				PetDisplay.model(PetLook.describe(AC1, "follower")):GetAttribute("Height") :: number,
				1e-4
			)
		).toBe(true)
		local sparkle = h:FindFirstChild("Sparkle") :: Frame?
		t.expect(sparkle ~= nil and (sparkle :: Frame).ZIndex > v.ZIndex).toBe(true)
		local stars = h:FindFirstChild("Stars") :: Frame?
		t.expect(stars ~= nil and (stars :: Frame).ZIndex > v.ZIndex).toBe(true)
		t.expect(countText(h)).toBe("3")
		t.expect(PetDisplay.tradePreview({ sp = "nope" }, 1) == nil).toBe(true)
		h:Destroy()
	end)

	-- Studio 2026-12-05 (main 14678a3): the trade preview's star badge read as an empty gold plate. The
	-- badge sat inside the ViewportFrame, which does not render nested GuiObjects (Roblox docs); now
	-- `dress` draws it beside the viewport. Offline: the marks never go inside a viewport, the star
	-- and the count draw above the plate, and both read on it (WCAG 7:1 or more).
	t.test("CNT-02 trade preview badge: beside the viewport, star and count over the plate, 7:1", function()
		local function lum(c: Color3): number
			local function lin(x: number): number
				return if x <= 0.04045 then x / 12.92 else ((x + 0.055) / 1.055) ^ 2.4
			end
			return 0.2126 * lin(c.R) + 0.7152 * lin(c.G) + 0.0722 * lin(c.B)
		end
		local function contrast(a: Color3, b: Color3): number
			local la, lb = lum(a), lum(b)
			return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
		end
		local host = Instance.new("Frame")
		local vp = Instance.new("ViewportFrame")
		vp.ZIndex = 1
		vp.Parent = host
		local badge = PetDisplay.dress(host, vp, PetLook.describe(AC1, "trade"), 24)
		t.expect(badge ~= nil).toBe(true)
		local b = badge :: any
		t.expect(#vp:GetChildren()).toBe(0) -- nothing drawn inside the viewport
		t.expect(b.frame.Parent).toBe(host)
		t.expect(b.frame.Visible).toBe(true)
		t.expect(b.count.Text).toBe("3")
		t.expect(b.frame.ZIndex > vp.ZIndex).toBe(true)
		t.expect(b.count.ZIndex > b.frame.ZIndex).toBe(true)
		-- G2 judge 2026-12-10 (the eight-point star read as a dark cog): a four-point star, one filled square
		-- in the ink with its four corners cut by discs in the plate's own colour, drawn above it, clipped
		local fills, cuts = 0, 0
		local fillZ = 0
		for _, piece in b.icon:GetChildren() do
			if piece:IsA("Frame") then
				t.expect(piece.ZIndex > b.frame.ZIndex).toBe(true)
				if piece.Name == "StarFill" then
					fills += 1
					fillZ = piece.ZIndex
					t.expect(contrast(piece.BackgroundColor3, b.frame.BackgroundColor3) >= 7).toBe(true)
				else
					cuts += 1
					t.expect(sameColor(piece.BackgroundColor3, b.frame.BackgroundColor3)).toBe(true)
					local corner = piece:FindFirstChildOfClass("UICorner")
					t.expect(corner ~= nil and (corner :: UICorner).CornerRadius.Scale == 0.5).toBe(true)
				end
			end
		end
		t.expect(`{fills} {cuts}`).toBe("1 4")
		for _, piece in b.icon:GetChildren() do
			if piece:IsA("Frame") and piece.Name ~= "StarFill" then
				t.expect(piece.ZIndex > fillZ).toBe(true)
			end
		end
		t.expect(b.icon.ClipsDescendants).toBe(true)
		-- the points stay sharp but firm: the discs leave a sliver at each edge's middle
		t.expect(PetDisplay.STAR_CUT > 0.75 and PetDisplay.STAR_CUT < 1).toBe(true)
		t.expect(b.count.TextTransparency).toBe(0)
		t.expect(contrast(b.count.TextColor3, b.frame.BackgroundColor3) >= 7).toBe(true)
		-- the twinkle (a golden look) sits beside the viewport too, above it
		local twinkle = host:FindFirstChild("Sparkle") :: Frame?
		t.expect(twinkle ~= nil and (twinkle :: Frame).ZIndex > vp.ZIndex).toBe(true)
		-- a ★1 pet gets no badge
		local plain = Instance.new("Frame")
		local pvp = Instance.new("ViewportFrame")
		pvp.Parent = plain
		t.expect(PetDisplay.dress(plain, pvp, PetLook.describe({ sp = AC1.sp, sz = 1 }, "trade")) == nil).toBe(true)
		t.expect(plain:FindFirstChild("Stars")).toBe(nil)
		plain:Destroy()
		host:Destroy()
	end)

	t.test("rev 48: every species stands inside every eligible block at its frozen size", function()
		local cases, grown, worst = 0, 0, 1
		local bad: { string } = {}
		for _, sp in PetsConfig.list do
			-- the true part boxes at PetBuilder scale 1, in the pet's pivot space
			local m = PetBuilder.build(sp.id, "normal", { sparkle = false })
			local boxes = {}
			for _, p in parts(m) do
				table.insert(boxes, { cf = p.CFrame, size = p.Size })
			end
			m:Destroy()
			local lo, hi = IceLodLogic.bounds(boxes, CFrame.identity)
			for _, cls in IceClasses.list do
				if not IceLogic.holds(cls.id, sp.id) then
					continue
				end
				for _, sz in { cls.size[1], cls.size[2] } do
					cases += 1
					local s = PetLogic.iceScale(sp.id, sz)
					local pet = PetLogic.iceBox(sp.id, sz)
					local shape = IceLogic.shapeSize(sp.biome, sz)
					local size = IceLogic.blockFor(sp.biome, { sp = sp.id, sz = sz })
					t.expect(IceLogic.fits(size, pet)).toBe(true)
					-- the block grows only when the zone's shape cannot hold the pet, and only as far as needed
					if IceLogic.fits(shape, pet) then
						t.expect(size == shape).toBe(true)
					else
						grown += 1
						for _, axis in { "X", "Y", "Z" } do
							local a = (size :: any)[axis]
							local need = (pet :: any)[axis] / (IceLogic.HOLD :: any)[axis]
							t.expect(near(a, math.max((shape :: any)[axis], need), 1e-4)).toBe(true)
							worst = math.max(worst, a / (shape :: any)[axis])
						end
					end
					-- every corner of every part box at the ice pose lies inside the block
					-- (at the lift the ice draws it with: a moth hangs mid-block, IceLogic.MIDAIR)
					local pose = IceLodLogic.face(CFrame.identity, size, IceLogic.petLift(sp.id, sz, size))
					local half = size / 2
					for _, sx in { lo.X, hi.X } do
						for _, sy in { lo.Y, hi.Y } do
							for _, sz2 in { lo.Z, hi.Z } do
								local c = pose:PointToWorldSpace(Vector3.new(sx, sy, sz2) * s)
								if
									math.abs(c.X) > half.X + EPS
									or math.abs(c.Y) > half.Y + EPS
									or math.abs(c.Z) > half.Z + EPS
								then
									table.insert(bad, `{sp.id} in {cls.id} at {sz}`)
								end
							end
						end
					end
				end
			end
		end
		if #bad > 0 then
			error(`{#bad} corners outside their block: {table.concat(bad, ", ", 1, math.min(#bad, 8))}`)
		end
		-- Count independently of IceLogic.holds. The early large species moved
		-- out of the smaller classes. Each new guardian fits Titan and Core ice.
		-- 43 tiny, 37 small, 31 medium, 28 large and 30 huge at both size limits.
		t.expect(cases).toBe(2 * ((43 + 37) * 5 + 31 * 4 + 28 * 3 + 30 * 2))
		-- Preserve the 3x bound relative to a pet's pre-enlargement proportions.
		-- The block grows around the frozen animal, including the manta's wide fins.
		t.expect(grown > 0).toBe(true)
		t.expect(worst <= 3.0 * PetLogic.WORLD_SCALE).toBe(true)
		-- without a pet the block is the shape (World, IceSpread and FocusFrame specs read this)
		t.expect(IceLogic.blockSize("birch", 1) == IceLogic.shapeSize("birch", 1)).toBe(true)
	end)

	t.test("rev 48: the ice pose", function()
		local block = CFrame.new(10, 4, -3) * CFrame.Angles(0, 0.7, 0)
		local size = Vector3.new(6, 5, 4)
		local face = IceLodLogic.face(block, size, IceLogic.PET_LIFT)
		local local0 = block:PointToObjectSpace(face.Position)
		t.expect(near(local0.Y, -size.Y / 2 + size.Y * IceLogic.PET_LIFT, 1e-5)).toBe(true)
		t.expect(near(local0.X, 0, 1e-5) and near(local0.Z, 0, 1e-5)).toBe(true)
		-- side-on: the pet's facing (-Z) runs along the block's width (X)
		t.expect(face.LookVector:Dot(block.RightVector) > 0.999).toBe(true)
		-- spec rev 127: the block's pet is the species' own shape at every distance (no far generic
		-- silhouette any more; IceSilhouette.spec), so the corner check above covers what the ice draws
	end)

	t.test("both moths and Kilncoil float at the centre of their ice", function()
		-- Studio QA 2026-12-09: the Night Moth lay at the floor of the Pine Gorge's tall block
		t.expect(IceLogic.MIDAIR.night_moth and IceLogic.MIDAIR.starlight_moth).toBe(true)
		t.expect(IceLogic.MIDAIR.kilncoil).toBe(true)
		local n = 0
		for id in IceLogic.MIDAIR do
			n += 1
			local sp = PetsConfig.byId[id]
			t.expect(sp ~= nil).toBe(true)
			for _, sz in { 0.8, 1, 2.6 } do
				local size = IceLogic.blockFor(sp.biome, { sp = id, sz = sz })
				local pet = PetLogic.iceBox(id, sz)
				local lift = IceLogic.petLift(id, sz, size)
				-- the free ice under its feet equals the free ice over its head
				local under = size.Y * lift
				t.expect(near(under, size.Y - under - pet.Y, 1e-5)).toBe(true)
				t.expect(lift >= IceLogic.PET_LIFT).toBe(true)
			end
		end
		t.expect(n).toBe(3)
		-- the rest keep PET_LIFT, and a missing species too
		local size = Vector3.new(3.91, 6.21, 3.91)
		t.expect(IceLogic.petLift("pine_bat", 1, size)).toBe(IceLogic.PET_LIFT)
		t.expect(IceLogic.petLift(nil, 1, size)).toBe(IceLogic.PET_LIFT)
		-- a pet nearly as tall as its block never sinks under PET_LIFT
		t.expect(IceLogic.petLift("night_moth", 1, Vector3.new(4, 1.2, 4))).toBe(IceLogic.PET_LIFT)
	end)

	t.test("CNT-02 world effects budget: nearest first, capped, no sparkles with Low effects", function()
		local list = {}
		for i = 1, 60 do
			table.insert(list, { key = string.format("%03d", i), pos = Vector3.new(i * 3, 0, 0) })
		end
		local FX = Variants.FX
		local sparkles = PetLook.fxPick(list, Vector3.zero, false)
		local ns, far = 0, 0
		for key in sparkles do
			ns += 1
			far = math.max(far, tonumber(key) or 0)
		end
		t.expect(ns).toBe(FX.sparkleMax)
		-- the 24 nearest: keys 1 .. 24
		t.expect(far).toBe(FX.sparkleMax)
		t.expect(next(PetLook.fxPick(list, Vector3.zero, true)) == nil).toBe(true)
		-- out of range or NaN: none
		local farOnly = { { key = "x", pos = Vector3.new(FX.sparkleRange + 1, 0, 0) } }
		t.expect(next(PetLook.fxPick(farOnly, Vector3.zero, false)) == nil).toBe(true)
		local nan = { { key = "n", pos = Vector3.new(0 / 0, 0, 0) } }
		t.expect(next(PetLook.fxPick(nan, Vector3.zero, false)) == nil).toBe(true)
		-- ties pick by key, the same set every tick
		local tie = {
			{ key = "b", pos = Vector3.new(5, 0, 0) },
			{ key = "a", pos = Vector3.new(-5, 0, 0) },
		}
		local saved = FX.sparkleMax
		FX.sparkleMax = 1
		local one = PetLook.fxPick(tie, Vector3.zero, false)
		FX.sparkleMax = saved
		t.expect(one.a == true and one.b == nil).toBe(true)
		-- rev 87: no star badge budget (none is drawn in the world)
		t.expect(FX.starsMax == nil and FX.starsRange == nil).toBe(true)
	end)

	t.test("Aurora ribbons have their own four-pet range and honor the effects switch", function()
		local list = {}
		for i = 6, 1, -1 do
			table.insert(list, { key = tostring(i), pos = Vector3.new(i, 0, 0) })
		end
		local picks = PetLook.auroraPick(list, Vector3.zero, false)
		for i = 1, 6 do
			t.expect(picks[tostring(i)] == true).toBe(i <= 4)
		end
		t.expect(next(PetLook.auroraPick(list, Vector3.zero, true)) == nil).toBe(true)
		local atRange = PetLook.auroraPick({
			{ key = "edge", pos = Vector3.new(0, 75, 0) },
			{ key = "far", pos = Vector3.new(0, 76, 0) },
		}, Vector3.zero, false)
		t.expect(atRange.edge == true and atRange.far == nil).toBe(true)
	end)

	t.test("only thawed Aurora world models carry two disabled wing ribbons, including with a variant", function()
		for _, id in { "moon_maid", "cloud_courier", "aurora_princess", "sir_briar" } do
			for _, variant in { "normal", "crystal" } do
				for _, view in PetLook.VIEWS do
					local look = PetLook.describe({ sp = id, sz = 1.5, va = variant, stars = 1 }, view)
					local model: Model = PetDisplay.model(look)
					local body = assert(model.PrimaryPart, "missing pet body")
					local want = id == "aurora_princess"
						and (view == "runner" or view == "follower" or view == "exhibit")
					t.expect(body:HasTag(PetDisplay.TAG_AURORA)).toBe(want)
					local count = 0
					for _, child in model:GetDescendants() do
						if child:IsA("Trail") then
							count += 1
							local a = assert(child.Attachment0, "missing tip")
							local b = assert(child.Attachment1, "missing edge")
							local wing = assert(a.Parent, "missing wing")
							assert(
								wing == b.Parent and (wing.Name == "FairyWing" or wing.Name == "FairyWing2"),
								"wrong anchors"
							)
							assert(
								child.Parent == body and child.Name == "Aurora" .. wing.Name and not child.Enabled,
								"unbudgeted ribbon"
							)
						end
					end
					t.expect(count).toBe(if want then 2 else 0)
					if want then
						t.expect(body:FindFirstChildOfClass("ParticleEmitter") ~= nil).toBe(variant == "crystal")
					end
					model:Destroy()
				end
			end
		end
	end)

	t.test("CNT-02 rev 87: no world star badge is ever built for followers or exhibits", function()
		-- the owner (2026-12-05): "why do you show the pet's evolution number next to its name?"
		-- 1. the look: no badge in any world view, for every star count and variant; the UI views keep it
		for _, va in Variants.ids do
			for stars = 1, 5 do
				local rec = { sp = AC1.sp, sz = 1.4, va = va, stars = stars }
				for _, view in PetLook.VIEWS do
					local look = PetLook.describe(rec, view)
					t.expect(look ~= nil).toBe(true)
					if look.world then
						t.expect(`{view} {va} {stars}: {look.badge}`).toBe(`{view} {va} {stars}: 0`)
					elseif view == "card" or view == "trade" then
						t.expect(look.badge).toBe(PetLook.badge(stars))
					end
				end
			end
		end
		-- 2. the builder: no world or surface badge function, no badge tag, no exhibit star text
		t.expect(PetDisplay.worldStars == nil and PetDisplay.surfaceStars == nil).toBe(true)
		t.expect(PetDisplay.TAG_STARS == nil).toBe(true)
		t.expect(UiText.exhibit.stars == nil).toBe(true)
		-- 3. a ★5 follower and exhibit model carry no GUI at all (no badge, no count)
		local five = { sp = AC1.sp, sz = AC1.sz, va = "golden", stars = 5 }
		for _, view in { "follower", "exhibit" } do
			local m = PetDisplay.model(PetLook.describe(five, view))
			t.expect(m:GetAttribute("Stars")).toBe(5)
			local gui = 0
			for _, d in m:GetDescendants() do
				if d:IsA("LayerCollector") or d:IsA("GuiObject") or d.Name == "Stars" then
					gui += 1
				end
			end
			t.expect(`{view} gui {gui}`).toBe(`{view} gui 0`)
			m:Destroy()
		end
		-- 4. the controllers that dress followers and exhibits never build a star badge or count
		local function read(file: string): string?
			local ok, text = pcall(function()
				local fs = (require :: any)("@lune/fs")
				return fs.readFile(file)
			end)
			return if ok and type(text) == "string" then text else nil
		end
		local follower = read("src/client/Controllers/FollowerController.luau")
		local exhibit = read("src/client/Controllers/ExhibitController.luau")
		if not follower or not exhibit then
			t.skip("needs the sources (the offline runner)")
		end
		local function code(text: string): string
			return (string.gsub(string.gsub(text, "%-%-%[(=*)%[.-%]%1%]", ""), "%-%-[^\n]*", ""))
		end
		local sources: { [string]: string } =
			{ FollowerController = follower :: string, ExhibitController = exhibit :: string }
		for name, text in sources do
			local c = code(text)
			for _, banned in
				{
					"worldStars",
					"surfaceStars",
					"starBadge",
					"setStars",
					"drawStar",
					"TAG_STARS",
					'"Stars"',
					"T.stars",
					"look.badge",
				}
			do
				t.expect(`{name} {banned} {string.find(c, banned, 1, true) == nil}`).toBe(`{name} {banned} true`)
			end
		end
	end)

	t.test("Bestiary looks: caught looks switch the preview, uncaught stay '?'; the default look", function()
		local states, pick = PetLook.swatches({ "normal", "golden" }, "golden")
		t.expect(pick).toBe("golden")
		t.expect(#states).toBe(#Variants.ids) -- rev 110: Starfall; rev 147: six looks (Radiant)
		t.expect(#Variants.ids).toBe(6)
		for i, st in states do
			t.expect(st.id).toBe(Variants.ids[i])
			t.expect(st.caught).toBe(st.id == "normal" or st.id == "golden")
			t.expect(st.selected).toBe(st.id == "golden")
		end
		-- a look not caught can never be shown or selected
		local _, fallback = PetLook.swatches({ "normal", "golden" }, "crystal")
		t.expect(fallback).toBe("normal")
		local _, first = PetLook.swatches({ "frost" }, nil)
		t.expect(first).toBe("frost")
		t.expect(PetLook.defaultLook({})).toBe("normal")
		for _, st in (PetLook.swatches({ "frost" }, "normal")) do
			t.expect(st.selected).toBe(st.id == "frost")
		end
	end)

	t.test("Bestiary swatches on the 13 HUD frames: 48 px targets, 12 px apart, inside the lines", function()
		t.expect(BestiaryLayout.SWATCH >= 48).toBe(true)
		t.expect(BestiaryLayout.GAP >= 12).toBe(true)
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local L = BestiaryLayout.compute(w, h)
			local where = `{dev.name} {if L.wide then "pane" else "page"}`
			t.expect(inside(L.list, w, h)).toBe(true)
			t.expect(inside(L.detail, w, h)).toBe(true)
			t.expect(L.list.x + L.list.w + BestiaryLayout.GAP <= L.detail.x).toBe(true)
			t.expect(L.list.w >= 60 + BestiaryLayout.SCROLLBAR + 4 and L.list.h >= 60).toBe(true)
			local S = BestiaryLayout.swatches(L.detail.w, #Variants.ids)
			local bad = swatchProblems(S, L.detail.w)
			if #bad > 0 then
				error(`{where}: {table.concat(bad, "; ")}`)
			end
			t.expect(#S.rects).toBe(#Variants.ids)
		end
		-- the check bites: a swatch 4 px too close, one under 48 px (a 44 px one), a ring out of the row
		local good = BestiaryLayout.swatches(400, 4)
		local close: { any } = table.clone(good.rects)
		close[2] = { x = close[2].x - 4, y = close[2].y, w = 48, h = 48 }
		t.expect(#swatchProblems({ rects = close, h = good.h }, 400) > 0).toBe(true)
		local small: { any } = table.clone(good.rects)
		small[3] = { x = small[3].x, y = small[3].y, w = 44, h = 44 }
		t.expect(#swatchProblems({ rects = small, h = good.h }, 400) > 0).toBe(true)
		t.expect(#swatchProblems(good, good.rects[4].x + 48) > 0).toBe(true)
		-- a narrow strip wraps to more rows instead of shrinking the targets
		local narrow = BestiaryLayout.swatches(110, 4)
		t.expect(#swatchProblems(narrow, 110)).toBe(0)
		t.expect(narrow.h > good.h).toBe(true)
	end)

	-- Studio 2026-12-05 (main 14678a3): on the 667x375 phone the completion bar ran over "+2% income".
	-- The header's parts come from BestiaryLayout.headerParts with the bonus text's measured width.
	t.test("Bestiary header on the 13 HUD frames: the bar never runs over the count or bonus text", function()
		local function overlaps(a: any, b: any): boolean
			return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
		end
		local function apartX(a: any, b: any): number
			return math.max(b.x - (a.x + a.w), a.x - (b.x + b.w))
		end
		local function problems(H: any, w: number, bonusW: number): { string }
			local bad = {}
			local pieces: { [string]: any } = { count = H.count, bonus = H.bonus, bar = H.bar }
			for name, r in pieces do
				if not (name == "bonus" and r.w == 0) and not inside(r, w, H.h) then
					table.insert(bad, `{name} outside the header`)
				end
			end
			if overlaps(H.bar, H.count) then
				table.insert(bad, "bar over the count")
			end
			if H.bonus.w > 0 and overlaps(H.bar, H.bonus) then
				table.insert(bad, "bar over the bonus text")
			end
			if H.bonus.w > 0 and H.bar.y < H.bonus.y + H.bonus.h and apartX(H.bar, H.bonus) < 12 - 1e-6 then
				table.insert(bad, "bar under 12 px from the bonus text")
			end
			if overlaps(H.count, H.bonus) then
				table.insert(bad, "count over the bonus text")
			end
			-- the bonus text gets its measured width wherever the row can hold it
			if bonusW > 0 and bonusW <= w - BestiaryLayout.COUNT_W - 12 and H.bonus.w < bonusW - 1e-6 then
				table.insert(bad, "bonus text squeezed")
			end
			return bad
		end
		-- "+2% income" (~90 px at 18 px), with research's Heat (~190), longer, and wider than any row
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			for _, bonusW in { 0, 90, 190, 260, 900 } do
				local L = BestiaryLayout.compute(w, h, bonusW)
				local H = L.head
				local where = `{dev.name} {if L.wide then "wide" else "narrow"} bonus {bonusW}`
				local bad = problems(H, L.headerWidth, bonusW)
				if #bad > 0 then
					error(`{where}: {table.concat(bad, "; ")}`)
				end
				t.expect(`{where} header {H.h == L.header}`).toBe(`{where} header true`)
				t.expect(`{where} list below {L.inline or L.list.y >= L.header * L.headerScale}`)
					.toBe(`{where} list below true`)
			end
		end
		-- the 667x375 phone with "+2% income  Heat +5%": the bar fits beside the text, clear of it
		local pw, ph = bodyOf(DEVICES[2])
		local phone = BestiaryLayout.compute(pw, ph, 190).head
		t.expect(phone.bar.y < phone.bonus.y + phone.bonus.h).toBe(true)
		t.expect(apartX(phone.bar, phone.bonus) >= 12).toBe(true)
		-- the check bites: the old narrow geometry (bar 170 .. w - 130, the text right-aligned) overlaps
		local old = {
			h = 30,
			count = { x = 0, y = 0, w = 170, h = 26 },
			bonus = { x = pw - 190, y = 0, w = 190, h = 26 },
			bar = { x = 170, y = 12, w = pw - 300, h = 6 },
		}
		t.expect(#problems(old, pw, 190) > 0).toBe(true)
		-- a row too short for a bar beside the text puts it under the row
		local tight = BestiaryLayout.headerParts(300, false, 100)
		t.expect(tight.bar.y >= tight.count.y + tight.count.h).toBe(true)
		t.expect(#problems(tight, 300, 100)).toBe(0)
	end)

	t.test("golden reads gold: warm and saturated, clear of Coins, frost and crystal (QA 2026-12-04)", function()
		-- QA 2026-12-04 (Bestiary golden swatch): the golden fawn read beige. The colour distance is
		-- CIE76 delta E in CIELAB (sRGB, D65); about 2 is a just-visible step, 10+ reads as another colour.
		local function lab(c: Color3): (number, number, number)
			local function lin(v: number): number
				return if v <= 0.04045 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4
			end
			local r, g, b = lin(c.R), lin(c.G), lin(c.B)
			local function f(v: number): number
				return if v > 0.008856 then v ^ (1 / 3) else 7.787 * v + 16 / 116
			end
			local fx = f((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047)
			local fy = f(0.2126 * r + 0.7152 * g + 0.0722 * b)
			local fz = f((0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883)
			return 116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)
		end
		local function dE(a: Color3, b: Color3): number
			local l1, a1, b1 = lab(a)
			local l2, a2, b2 = lab(b)
			return math.sqrt((l1 - l2) ^ 2 + (a1 - a2) ^ 2 + (b1 - b2) ^ 2)
		end
		-- gold: a warm yellow hue (not lemon, not orange), saturated and bright
		local function readsGold(c: Color3, minS: number): boolean
			local h, s, v = c:ToHSV()
			return h * 360 >= 34 and h * 360 <= 52 and s >= minS and v >= 0.7
		end
		local Theme = require(Shared.Theme) :: any
		local coins = Theme.palette.coins
		local gold, frost, crystal = Variants.byId.golden, Variants.byId.frost, Variants.byId.crystal
		-- the check bites: the beige the QA saw and the old pale tint
		t.expect(readsGold(Color3.fromRGB(205, 187, 148), 0.55)).toBe(false)
		t.expect(dE(Color3.fromHex("#F2C440"), coins) < 15).toBe(true)

		-- the Bestiary swatch and the tint: deep warm gold, clear of the Coins yellow and the other looks
		for _, c in { gold.swatch, gold.tint } do
			t.expect(readsGold(c, 0.8)).toBe(true)
			t.expect(dE(c, coins) >= 15).toBe(true)
			t.expect(dE(c, frost.swatch) >= 40 and dE(c, crystal.swatch) >= 40).toBe(true)
		end
		-- the bright highlight is lighter and paler than the deep tint (a two-tone metal)
		local _, sHi, vHi = gold.highlight:ToHSV()
		local _, sDeep, vDeep = gold.tint:ToHSV()
		t.expect(vHi > vDeep and sHi < sDeep and readsGold(gold.highlight, 0.6)).toBe(true)
		-- no reflectance: in a ViewportFrame it washed the colour out to beige
		t.expect(gold.reflect).toBe(0)
		-- inside the ice the golden silhouette stays apart from the other variants' tints
		for _, id in Variants.ids do
			if id ~= "golden" then
				t.expect(`{id} ice {dE(gold.ice, Variants.byId[id].ice) >= 15}`).toBe(`{id} ice true`)
			end
		end

		-- every species colour turns gold (the card, Bestiary, exhibit and follower models all come from
		-- PetBuilder), keeps light / dark shades, and stays far from the same colour in frost or crystal
		local bad = {}
		for _, sp in PetsConfig.list do
			local shades = {}
			for i, hex in sp.c do
				local c = Color3.fromHex(hex)
				local g = PetBuilder.variantColor(c, "golden")
				if not readsGold(g, 0.55) then
					table.insert(bad, `{sp.id} {hex} -> #{g:ToHex()}`)
				end
				local apart =
					math.min(dE(g, PetBuilder.variantColor(c, "frost")), dE(g, PetBuilder.variantColor(c, "crystal")))
				if apart < 30 then
					table.insert(bad, `{sp.id} {hex} near frost / crystal ({math.floor(apart)})`)
				end
				shades[i] = select(3, g:ToHSV())
			end
			-- the darkest and lightest palette colours stay apart as shades of gold
			local _, _, v1 = Color3.fromHex(sp.c[1]):ToHSV()
			local _, _, v2 = Color3.fromHex(sp.c[2]):ToHSV()
			if math.abs(v1 - v2) > 0.3 and math.abs(shades[1] - shades[2]) < 0.04 then
				table.insert(bad, `{sp.id} body and secondary merge`)
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
		-- a fixed paint moves less, an unknown variant not at all
		local brown = Color3.fromHex("#6B4A2E")
		t.expect(dE(PetBuilder.variantColor(brown, "golden", "fixed"), brown) > 0).toBe(true)
		t.expect(sameColor(PetBuilder.variantColor(brown, "normal"), brown)).toBe(true)
		t.expect(sameColor(PetBuilder.variantColor(brown, "nope"), brown)).toBe(true)
	end)

	-- Integration pass 3 (Studio queue, CNT-02): the Pets cards, the Pets detail and the Bestiary preview
	-- put their variant twinkle inside the ViewportFrame, which draws no nested GuiObjects, so it never
	-- showed (the trade star badge had the same cause). Now it is drawn beside the viewport, over it.
	t.test("CNT-02 twinkle beside the viewport, never inside it: Pets cards, Pets detail, Bestiary preview", function()
		local look = PetLook.describe(AC1, "card")
		local ok, fs = pcall(function()
			return (require :: any)("@lune/fs")
		end)
		if ok and fs then
			local function code(path: string): string
				return (string.gsub(fs.readFile(path), "%-%-[^\n]*", ""))
			end
			local function count(text: string, needle: string): number
				local n, at = 0, 1
				while true do
					local i = string.find(text, needle, at, true)
					if not i then
						return n
					end
					n += 1
					at = i + #needle
				end
			end
			-- the cards and the detail preview, and the Bestiary preview, draw it with twinkleBeside
			local collection = code("src/client/Controllers/CollectionController.luau")
			local bestiary = code("src/client/Controllers/BestiaryController.luau")
			t.expect(count(collection, "PetDisplay.twinkleBeside(card.art, vp, look)")).toBe(1)
			t.expect(count(collection, "PetDisplay.twinkleBeside(previewHolder, vp, look)")).toBe(1)
			t.expect(count(bestiary, "PetDisplay.twinkleBeside(previewHolder, vp, look)")).toBe(1)
			-- and nothing outside PetDisplay calls uiSparkle (it would take a ViewportFrame again)
			local direct: { string } = {}
			local function scan(dir: string)
				for _, name in fs.readDir(dir) do
					local path = `{dir}/{name}`
					if fs.isDir(path) then
						scan(path)
					elseif string.sub(name, -5) == ".luau" and name ~= "PetDisplay.luau" then
						if string.find(code(path), "uiSparkle(", 1, true) then
							table.insert(direct, path)
						end
					end
				end
			end
			scan("src")
			t.expect(table.concat(direct, ", ")).toBe("")
			-- PetDisplay.viewport itself puts nothing but the camera and the model inside
			local pd = code("src/shared/PetDisplay.luau")
			local from = string.find(pd, "function PetDisplay.viewport(", 1, true)
			local to = from and string.find(pd, "\nend\n", from, true)
			t.expect(from ~= nil and to ~= nil).toBe(true)
			t.expect(string.find(string.sub(pd, from :: number, to :: number), "uiSparkle", 1, true)).toBe(nil)
		end
		local holder = Instance.new("Frame")
		-- the real viewport needs the engine (Model:GetBoundingBox frames it); Lune's DOM takes a bare one
		local built, real = pcall(PetDisplay.viewport, look, 1)
		local vp: ViewportFrame = if built then real else Instance.new("ViewportFrame")
		vp.Size = UDim2.fromScale(1, 1)
		vp.ZIndex = 2
		vp.Parent = holder
		local twinkle = PetDisplay.twinkleBeside(holder, vp, look)
		local nested = 0
		for _, d in vp:GetDescendants() do
			if d:IsA("GuiObject") then
				nested += 1
			end
		end
		t.expect(nested).toBe(0)
		t.expect(twinkle ~= nil).toBe(true)
		local tw = twinkle :: Frame
		t.expect(tw.Parent).toBe(holder)
		t.expect(tw.ZIndex > vp.ZIndex).toBe(true)
		local marks = 0
		for _, d in tw:GetDescendants() do
			if d:IsA("Frame") then
				marks += 1
				t.expect(d.ZIndex > vp.ZIndex).toBe(true)
			end
		end
		t.expect(marks).toBe(3 * #PetDisplay.TWINKLES) -- each mark and its two bars
		-- a ViewportFrame is refused as the twinkle's parent; a plain look has no twinkle
		t.expect((pcall(PetDisplay.uiSparkle, vp, look))).toBe(false)
		t.expect(PetDisplay.twinkleBeside(holder, vp, PetLook.describe({ sp = AC1.sp, sz = 1 }, "card")) == nil)
			.toBe(true)
		holder:Destroy()
	end)
end
