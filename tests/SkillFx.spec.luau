--!strict
-- Follower skill visuals (Logic/SkillFxLogic; GAME_SPEC §8 "Skill visuals", SKL-01-AC5/AC6/AC7; Studio
-- QA 2026-12-05 petmeta-qa). Pure: runs offline (lune run tools/sim/run_specs.luau SkillFx.spec) and
-- in Studio.
-- * Keen nose: a colour that stands off every zone's ice and accent, every rarity colour and the Hearth
--   glow; a slow pulse that never fades the outline out; steady with Low effects; hidden in focus.
-- * Hearth: the reach ring is the server's radius (EconomyData.skills.hearth.radius, 20 studs), not
--   the pet's size; the nearest owners only.
-- * Wide net: a rim only while a Wide net line counts.
-- * Magnet (no toast, SKL-01-AC6): tests/Feedback.spec.
-- * Iteration 3 (petmeta-final 2026-12-05, 667 x 375 phone): the mark back on the first frame after
--   Thaw focus, the target sent to its owner only, and Sure-foot footprints (contrast on every ground,
--   on-screen size, the pool cap, fade, landing).
-- * Spec rev 87 (owner 2026-12-05, "What is this thing? Remove it."): no Keen nose screen pin and no
--   other screen marker; the pulsing outline on the block stays.
-- * Spec rev 89 (owner 2026-12-05, "let it be above the block, just don't stuff it into the UI"): a
--   small blocky 3D arrow of parts over the block (shared/KeenMarker, SkillFxLogic.keenMarkerFrame):
--   its on-screen size at 20-150 studs, its place over the block and its chip, no GUI, the parts'
--   properties, the pool, Low effects, the focus hide, its colours.
-- * Codex P3 (2026-12-05): the Hearth glow resolves its follower only on a roster or model change.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SkillFxLogic = require(Shared.Logic.SkillFxLogic) :: any
local BonusLogic = require(Shared.Logic.BonusLogic) :: any
local FeedbackLogic = require(Shared.Logic.FeedbackLogic) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any
local Net = require(Shared.Net) :: any
local Theme = require(Shared.Theme) :: any

-- The 667 x 375 phone of the QA runs (no notch: the viewport is the screen) and Roblox's default
-- vertical field of view.
local PHONE = Vector2.new(667, 375)
local FOV = 70

-- Camera:WorldToViewportPoint for a camera `cam` (x, y px from the top-left, z the depth in studs).
local function project(cam: CFrame, p: Vector3): Vector3
	local l = cam:PointToObjectSpace(p)
	local depth = -l.Z
	local k = PHONE.Y / (2 * math.tan(math.rad(FOV) / 2) * depth)
	return Vector3.new(PHONE.X / 2 + l.X * k, PHONE.Y / 2 - l.Y * k, depth)
end

-- The default follow camera: 12.5 studs (Roblox's default zoom) behind the head of a player standing
-- at the origin facing -Z, looking at the head from `pitch` degrees above (QA: -15 by default).
local HEAD = Vector3.new(0, 4.5, 0)
local function followCam(pitch: number): CFrame
	local a = math.rad(pitch)
	local at = HEAD + Vector3.new(0, 12.5 * math.sin(a), 12.5 * math.cos(a))
	return CFrame.lookAt(at, HEAD)
end

-- Reads a source file (Studio: the ModuleScript's Source in plugin context; offline: the file), or nil.
local function source(instancePath: { string }, file: string): string?
	local okStudio, fromStudio = pcall(function()
		local node: Instance = game
		for _, name in instancePath do
			local child = node:FindFirstChild(name)
			if not child then
				return nil
			end
			node = child
		end
		return (node :: any).Source
	end)
	if okStudio and type(fromStudio) == "string" then
		return fromStudio
	end
	local okFile, fromFile = pcall(function()
		local fs = (require :: any)("@lune/fs")
		return fs.readFile(file)
	end)
	return if okFile and type(fromFile) == "string" then fromFile else nil
end

local function code(text: string): string
	return (string.gsub(string.gsub(text, "%-%-%[(=*)%[.-%]%1%]", ""), "%-%-[^\n]*", ""))
end

local CONTROLLER_PATH = { "StarterPlayer", "StarterPlayerScripts", "Client", "Controllers", "SkillFxController" }
local CONTROLLER_FILE = "src/client/Controllers/SkillFxController.luau"

local function count(text: string, needle: string): number
	local n, from = 0, 1
	while true do
		local at = string.find(text, needle, from, true)
		if not at then
			return n
		end
		n += 1
		from = at + #needle
	end
end

-- The block's rarity chip as IceController draws it (read from its source when available; the
-- numbers the controller hands SkillFxLogic, SkillFxController.CHIP).
local function chipOf(): { lift: number, px: number, range: number }
	local chip = { lift = 0.8, px = 70, range = 70 }
	local src = source(
		{ "StarterPlayer", "StarterPlayerScripts", "Client", "Controllers", "IceController" },
		"src/client/Controllers/IceController.luau"
	)
	if src then
		chip.lift = tonumber(string.match(src, "CHIP_LIFT = ([%d%.]+)")) or chip.lift
		chip.px = tonumber(string.match(src, "CHIP_H = ([%d%.]+)")) or chip.px
		chip.range = tonumber(string.match(src, "CHIP_DISTANCE = ([%d%.]+)")) or chip.range
	end
	return chip
end

-- One Keen marker frame for a block `h` studs tall (a cube standing on the ground) `dist` studs from
-- the player, `side` degrees off straight ahead, on the default phone camera: the marker state, the
-- block's top centre and the marker's base (its bottom point, before the bob).
local function keenAt(dist: number, side: number, h: number, now: number, lowFx: boolean, st: any?): any
	local cam = followCam(15)
	local a = math.rad(side)
	local block = CFrame.new(dist * math.sin(a), h / 2, -dist * math.cos(a))
	local marker = st or SkillFxLogic.newKeenMarker()
	SkillFxLogic.keenMarkerFrame(marker, block, Vector3.new(h, h, h), cam, PHONE.Y, FOV, now, lowFx, chipOf())
	local base = marker.cframes[1] * marker.offsets[1]:Inverse()
	return { st = marker, cam = cam, top = Vector3.new(block.X, h, block.Z), base = base }
end

return function(t: any)
	t.test("SKL-01 Keen nose colour stands off every zone's ice, every rarity and the Hearth glow", function()
		local keen = SkillFxLogic.KEEN_COLOR
		for _, b in Biomes.list do
			for _, c in { b.ice.color, b.ice.accent } do
				local d = SkillFxLogic.deltaE(keen, c)
				t.expect(`{b.id} ice {d >= 50}`).toBe(`{b.id} ice true`)
			end
		end
		for _, r in Rarities.list do
			local d = SkillFxLogic.deltaE(keen, r.color)
			t.expect(`{r.id} {d >= 30}`).toBe(`{r.id} true`)
		end
		t.expect(SkillFxLogic.deltaE(keen, SkillFxLogic.HEARTH_COLOR) >= 30).toBe(true)
		-- the old white outline was within reach of the snow and Sanctuary ice (the QA defect)
		local white = Color3.new(1, 1, 1)
		local sanctum = Biomes.byId.sanctum or Biomes.list[#Biomes.list]
		t.expect(SkillFxLogic.deltaE(white, sanctum.ice.color) < 10).toBe(true)
	end)

	t.test("SKL-01 Keen nose pulse is slow and calm, the outline never fades out, Low effects steady", function()
		t.expect(SkillFxLogic.KEEN_PERIOD >= 1.5).toBe(true) -- at most 0.67 pulses a second
		local lo, hi = math.huge, -math.huge
		for i = 0, 200 do
			local look = SkillFxLogic.keenPulse(i * 0.01, false)
			t.expect(look.outline >= 0 and look.outline <= 0.35 + 1e-9).toBe(true)
			t.expect(look.fill >= 0.6 and look.fill < 1).toBe(true) -- a faint tint, never opaque
			lo, hi = math.min(lo, look.outline), math.max(hi, look.outline)
		end
		t.expect(hi - lo > 0.3).toBe(true) -- it does pulse
		-- smooth: no jump between two 60 Hz frames larger than 0.03
		for i = 0, 240 do
			local a = SkillFxLogic.keenPulse(i / 60, false)
			local b = SkillFxLogic.keenPulse((i + 1) / 60, false)
			t.expect(math.abs(a.outline - b.outline) < 0.03).toBe(true)
		end
		local s1 = SkillFxLogic.keenPulse(0, true)
		local s2 = SkillFxLogic.keenPulse(0.7, true)
		t.expect(s1.outline).toBe(s2.outline)
		t.expect(s1.fill).toBe(s2.fill)
	end)

	t.test("SKL-01-AC5 Keen nose shows only with a target and never during Thaw focus", function()
		t.expect(SkillFxLogic.keenShown("b12", nil)).toBe(true)
		t.expect(SkillFxLogic.keenShown("b12", "b12")).toBe(false)
		t.expect(SkillFxLogic.keenShown("b12", "b7")).toBe(false)
		t.expect(SkillFxLogic.keenShown("", nil)).toBe(false)
		t.expect(SkillFxLogic.keenShown(nil, nil)).toBe(false)
		t.expect(SkillFxLogic.keenShown(12, nil)).toBe(false)
	end)

	t.test("SKL-01-AC5 Keen nose mark returns within 0.2 s of leaving Thaw focus (first frame)", function()
		for _, hz in { 60, 30, 20 } do
			local dt = 1 / hz
			local tr = SkillFxLogic.newKeenTracker()
			local shown = false
			local clock = 0
			local function frame(sense: string, focus: string?, found: boolean): boolean
				clock += dt
				if SkillFxLogic.keenFrame(tr, sense, focus, dt, found) then
					shown = SkillFxLogic.keenShown(sense, focus) -- the controller looks the block up
				end
				return shown
			end
			t.expect(frame("b1", nil, false)).toBe(true) -- a new target: drawn on its first frame
			for _ = 1, hz * 3 do
				frame("b1", nil, true)
			end
			t.expect(frame("b1", "b9", true)).toBe(false) -- focus begins: hidden that frame
			for _ = 1, hz * 3 do
				t.expect(frame("b1", "b9", false)).toBe(false)
			end
			local left = clock
			local back: number? = nil
			for _ = 1, hz do
				if frame("b1", nil, shown) and not back then
					back = clock - left
				end
			end
			t.expect(back ~= nil).toBe(true)
			t.expect(`{hz} Hz {(back :: number) <= 0.2}`).toBe(`{hz} Hz true`)
			t.expect((back :: number) <= dt + 1e-9).toBe(true) -- the first frame after it
			-- a target that has not streamed in is looked up again every KEEN_RETRY s, not every frame
			local tr2 = SkillFxLogic.newKeenTracker()
			local looks = 0
			for _ = 1, hz * 3 do
				if SkillFxLogic.keenFrame(tr2, "far", nil, dt, false) then
					looks += 1
				end
			end
			t.expect(looks >= 3 and looks <= 4).toBe(true) -- the first frame, then once a second
		end
	end)

	t.test("SKL-01-AC5 Keen nose target goes to its owner only (KeenNose remote, no replicated attribute)", function()
		-- the id on the wire: a string of 1..64 bytes, else none
		t.expect(BonusLogic.senseId("b12")).toBe("b12")
		t.expect(BonusLogic.senseId("")).toBe("")
		t.expect(BonusLogic.senseId(nil)).toBe("")
		t.expect(BonusLogic.senseId(12)).toBe("")
		t.expect(BonusLogic.senseId({})).toBe("")
		t.expect(BonusLogic.senseId(string.rep("x", 64))).toBe(string.rep("x", 64))
		t.expect(BonusLogic.senseId(string.rep("x", 65))).toBe("")
		t.expect(table.find(Net.EVENTS, "KeenNose") ~= nil).toBe(true)
		local server =
			source({ "ServerScriptService", "Server", "Systems", "Bonuses" }, "src/server/Systems/Bonuses.luau")
		local client = source({
			"StarterPlayer",
			"StarterPlayerScripts",
			"Client",
			"Controllers",
			"SkillFxController",
		}, "src/client/Controllers/SkillFxController.luau")
		if not server or not client then
			t.skip("needs the sources (Studio plugin context or the offline runner)")
		end
		local s, c = code(server :: string), code(client :: string)
		t.expect(#s > 1000 and #c > 1000).toBe(true)
		-- every client could read the old attribute; the target now goes to one player
		t.expect(string.find(s, '"Sense"', 1, true) ~= nil).toBe(false)
		t.expect(string.find(s, 'Net.event("KeenNose"):FireClient(player, id)', 1, true) ~= nil).toBe(true)
		t.expect(string.find(s, "FireAllClients", 1, true) ~= nil).toBe(false)
		t.expect(string.find(c, '"Sense"', 1, true) ~= nil).toBe(false)
		t.expect(string.find(c, 'Net.event("KeenNose").OnClientEvent', 1, true) ~= nil).toBe(true)
		t.expect(string.find(c, "BonusLogic.senseId(id)", 1, true) ~= nil).toBe(true)
	end)

	t.test("SKL-01-AC5/AC7 rev 87: Keen nose draws the block outline only, never a screen pin", function()
		-- the owner on the iteration 3 pin (2026-12-05): "What is this thing? Remove it." (rev 89 brings
		-- pxPerStud back, for the world marker's size; the pin's API stays gone)
		for _, key in
			{
				"keenPin",
				"pinSize",
				"PIN_W",
				"PIN_H",
				"PIN_GAP",
				"PIN_EDGE",
				"PIN_SOFT",
				"PIN_SLIDE",
				"KEEN_HALO",
			}
		do
			t.expect(`{key} {SkillFxLogic[key] == nil}`).toBe(`{key} true`)
		end
		-- the outline's look has no pin halo, with or without Low effects
		for _, lowFx in { false, true } do
			local look = SkillFxLogic.keenPulse(0.3, lowFx)
			t.expect(look.halo == nil and SkillFxLogic.KEEN_LOW.halo == nil).toBe(true)
		end
		local client = source({
			"StarterPlayer",
			"StarterPlayerScripts",
			"Client",
			"Controllers",
			"SkillFxController",
		}, "src/client/Controllers/SkillFxController.luau")
		if not client then
			t.skip("needs the sources (Studio plugin context or the offline runner)")
		end
		local c = code(client :: string)
		-- the mark is the local Highlight on the block, pulsing, owner only
		t.expect(string.find(c, 'Instance.new("Highlight")', 1, true) ~= nil).toBe(true)
		t.expect(string.find(c, "SkillFxLogic.keenPulse(", 1, true) ~= nil).toBe(true)
		-- and nothing on the screen: no ScreenGui, no screen projection, no pin, no billboard marker
		for _, banned in
			{
				"KeenNosePin",
				'Instance.new("ScreenGui")',
				'Instance.new("BillboardGui")',
				"WorldToViewportPoint",
				"WorldToScreenPoint",
				"keenPin",
				"placePin",
				"keepOut",
				"labelBoxes",
			}
		do
			t.expect(`{banned} {string.find(c, banned, 1, true) == nil}`).toBe(`{banned} true`)
		end
	end)

	t.test("SKL-01-AC7 rev 89 Keen nose marker reads on a 667 x 375 phone at 20, 50, 90 and 150 studs", function()
		local chip = chipOf()
		-- block heights in studs: the zones' smallest (3.1) to the Pine Core's tallest (16.1)
		for _, h in { 3, 5, 8, 16 } do
			for _, side in { 0, 25 } do -- degrees off straight ahead
				for _, dist in { 20, 50, 90, 150 } do
					local k = keenAt(dist, side, h, 0, true)
					local bottom = project(k.cam, k.base.Position)
					local top = project(k.cam, (k.base * CFrame.new(0, k.st.height, 0)).Position)
					local px = bottom.Y - top.Y
					local tag = `{h}-stud block at {dist} studs, {side} deg`
					-- at least about 12 px (KEEN_PX 16 on the reference phone), never huge
					t.expect(`{tag}: {px >= 12 and px <= 40}`).toBe(`{tag}: true`)
					t.expect(bottom.Z > 0 and top.Z > 0).toBe(true) -- in front of the camera
					-- over the block's top with a gap
					local blockTop = project(k.cam, k.top)
					local gap = blockTop.Y - bottom.Y
					t.expect(`{tag} gap {gap >= SkillFxLogic.KEEN_GAP.px - 0.5}`).toBe(`{tag} gap true`)
					if (k.cam.Position - k.top).Magnitude <= chip.range then
						-- the rarity chip shows (a box chip.px tall standing on its anchor over the block's
						-- top): the marker sits over it, near the chip's centre line (the world vertical leans
						-- a few px off the screen's at a side angle)
						local anchor = project(k.cam, k.top + Vector3.new(0, chip.lift, 0))
						local clear = (anchor.Y - chip.px) - bottom.Y
						t.expect(`{tag} over the chip {clear >= 1}`).toBe(`{tag} over the chip true`)
						local dx = math.abs(bottom.X - anchor.X)
						t.expect(`{tag} on the chip's line {dx <= 12}`).toBe(`{tag} on the chip's line true`)
					else
						-- no chip: its bottom point within the block's top on screen
						local a = math.rad(side)
						local half = Vector3.new(h / 2 * math.cos(a), 0, h / 2 * math.sin(a))
						local x0, x1 = project(k.cam, k.top - half).X, project(k.cam, k.top + half).X
						local inside = bottom.X >= math.min(x0, x1) and bottom.X <= math.max(x0, x1)
						t.expect(`{tag} over the block {inside}`).toBe(`{tag} over the block true`)
						-- no chip: close over the block (not floating far above it), and on the screen for
						-- every block height (inside the chip's range a block over 5 studs puts the chip and
						-- the marker over it near the top edge at the default pitch: PET-META rev 89)
						t.expect(`{tag} close {gap <= 12}`).toBe(`{tag} close true`)
						t.expect(`{tag} on screen {top.Y >= 0}`).toBe(`{tag} on screen true`)
					end
					if h <= 5 then
						t.expect(`{tag} on screen {top.Y >= 0}`).toBe(`{tag} on screen true`)
					end
				end
			end
		end
		-- never huge up close: the near size holds until the floor needs more (about 37 studs from the
		-- camera), and the largest marker is KEEN_H[2] studs (beyond the skill's 200-stud reach)
		t.expect(SkillFxLogic.KEEN_H[1] <= 2.5 and SkillFxLogic.KEEN_H[2] <= 15).toBe(true)
		for _, dist in { 0, 5, 10, 20 } do
			t.expect(keenAt(dist, 0, 5, 0, true).st.height).toBe(SkillFxLogic.KEEN_H[1])
		end
		local far = keenAt(200, 0, 5, 0, true)
		t.expect(far.st.height < SkillFxLogic.KEEN_H[2]).toBe(true)
		-- the size comes from SkillFxLogic.pxPerStud on the reference phone
		local pps = SkillFxLogic.pxPerStud(10, 375, 70)
		t.expect(math.abs(pps - 375 / (2 * math.tan(math.rad(35)) * 10)) < 1e-9).toBe(true)
		t.expect(SkillFxLogic.pxPerStud(0, 375, 70)).toBe(0)
		t.expect(SkillFxLogic.pxPerStud(10, 0, 70)).toBe(0)
		t.expect(SkillFxLogic.pxPerStud(-5, 375, 70)).toBe(0)
		-- no jump when walking away: the chip's range passes without the marker dropping at once
		local last: number? = nil
		local worst = 0
		for i = 0, 760 do
			local k = keenAt(10 + i * 0.25, 0, 5, 0, true)
			local y = k.base.Position.Y
			if last then
				worst = math.max(worst, math.abs(y - last))
			end
			last = y
		end
		t.expect(worst < 0.6).toBe(true) -- studs per 0.25-stud step
	end)

	-- B68 D3 (the phone audit: at 150 studs the arrow landed on the chip's "Common"). The engine judges the
	-- chip's MaxDistance from nearer than the camera (round 6 S4: drawn 76 studs from the camera, 60 from
	-- Camera.Focus), so with the camera zoomed out and the player near the block the chip shows although
	-- the camera is far past its range. The marker must still sit over it.
	t.test("B68 D3 Keen marker clears the rarity chip with the camera far out and the player near", function()
		local chip = chipOf()
		local function at(h: number, zoom: number, near: number, focus: boolean): (string, number?)
			local a = math.rad(15)
			local cam = CFrame.lookAt(HEAD + Vector3.new(0, zoom * math.sin(a), zoom * math.cos(a)), HEAD)
			local block = CFrame.new(0, h / 2, -near)
			local marker = SkillFxLogic.newKeenMarker()
			SkillFxLogic.keenMarkerFrame(
				marker,
				block,
				Vector3.new(h, h, h),
				cam,
				PHONE.Y,
				FOV,
				0,
				true,
				chip,
				if focus then HEAD else nil
			)
			local base = (marker.cframes[1] * marker.offsets[1]:Inverse()).Position
			local top = Vector3.new(0, h, -near)
			local bottom = project(cam, base)
			local anchor = project(cam, top + Vector3.new(0, chip.lift, 0))
			local dist = (cam.Position - top).Magnitude
			local tag = `{h}-stud block {near} studs ahead, camera {math.floor(dist)} studs out`
			if bottom.Z <= 0 or anchor.Z <= 0 then
				return tag, nil
			end
			return tag, (anchor.Y - chip.px) - bottom.Y -- px from the marker's bottom up to the chip's top
		end
		local checked = 0
		for _, h in { 3, 5, 8 } do
			for _, zoom in { 60, 90, 110 } do
				for _, near in { 20, 40, 60 } do
					local tag, clear = at(h, zoom, near, true)
					-- the chip shows from the focus (the head) at these distances
					if clear and (HEAD - Vector3.new(0, h, -near)).Magnitude <= chip.range then
						checked += 1
						t.expect(`{tag} over the chip {clear >= 1}`).toBe(`{tag} over the chip true`)
					end
				end
			end
		end
		t.expect(checked >= 20).toBe(true)
		-- the audit's case (about 150 studs from the camera): without the focus the marker sat on the chip
		local tag, before = at(5, 110, 40, false)
		t.expect(`{tag} before the fix {before ~= nil and before < 0}`).toBe(`{tag} before the fix true`)
		-- no jump as the player walks off with the camera out: the chip's range passes smoothly
		local last: number? = nil
		local worst = 0
		for i = 0, 200 do
			local near = 50 + i * 0.25
			local a = math.rad(15)
			local cam = CFrame.lookAt(HEAD + Vector3.new(0, 90 * math.sin(a), 90 * math.cos(a)), HEAD)
			local marker = SkillFxLogic.newKeenMarker()
			SkillFxLogic.keenMarkerFrame(
				marker,
				CFrame.new(0, 2.5, -near),
				Vector3.new(5, 5, 5),
				cam,
				PHONE.Y,
				FOV,
				0,
				true,
				chip,
				HEAD
			)
			local y = (marker.cframes[1] * marker.offsets[1]:Inverse()).Position.Y
			if last then
				worst = math.max(worst, math.abs(y - last))
			end
			last = y
		end
		t.expect(`worst step {math.floor(worst * 100) / 100} < 3: {worst < 3}`)
			.toBe(`worst step {math.floor(worst * 100) / 100} < 3: true`)
	end)

	t.test(
		"SKL-01-AC5/AC7 rev 89 Keen nose marker is parts in the world: no GUI, quiet physics, a 4-part pool",
		function()
			local KeenMarker = require(Shared.KeenMarker) :: any
			local model, parts = KeenMarker.build()
			t.expect(model:IsA("Model")).toBe(true)
			t.expect(#parts).toBe(SkillFxLogic.KEEN_PARTS)
			t.expect(SkillFxLogic.KEEN_PARTS <= 4 and #SkillFxLogic.KEEN_PIECES == SkillFxLogic.KEEN_PARTS).toBe(true)
			local all = model:GetDescendants()
			t.expect(#all).toBe(#parts) -- the parts and nothing else (no GUI, no Highlight, no light)
			local pink, plum = 0, 0
			for i, p in parts do
				local piece = SkillFxLogic.KEEN_PIECES[i]
				t.expect(p:IsA("BasePart") and not p:IsA("GuiBase")).toBe(true)
				t.expect(p.Parent).toBe(model)
				t.expect(p.Name).toBe(piece.name)
				t.expect(`{p.Name} {p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery}`)
					.toBe(`{p.Name} true`)
				t.expect(`{p.Name} shadow {p.CastShadow}`).toBe(`{p.Name} shadow false`)
				t.expect(p.Transparency).toBe(0)
				if piece.rim then
					plum += 1
					t.expect(p.Color:ToHex()).toBe(SkillFxLogic.KEEN_RIM:ToHex())
					t.expect(p.Material).toBe(Enum.Material.SmoothPlastic)
				else
					pink += 1
					t.expect(p.Color:ToHex()).toBe(SkillFxLogic.KEEN_COLOR:ToHex())
					t.expect(p.Material).toBe(Enum.Material.Neon) -- self-lit: the same pink by day and night
				end
			end
			t.expect(pink == 2 and plum == 2).toBe(true)
			for _, inst in all do
				for _, banned in { "GuiBase", "LayerCollector", "Highlight", "Light", "ParticleEmitter" } do
					t.expect(`{inst.Name} {banned} {inst:IsA(banned)}`).toBe(`{inst.Name} {banned} false`)
				end
			end
			-- the sources: parts only, made once, moved in one BulkMoveTo, Size only on a band change
			local client = source(CONTROLLER_PATH, CONTROLLER_FILE)
			local builder = source({ "ReplicatedStorage", "Shared", "KeenMarker" }, "src/shared/KeenMarker.luau")
			if not client or not builder then
				t.skip("needs the sources (Studio plugin context or the offline runner)")
			end
			local c, b = code(client :: string), code(builder :: string)
			for _, text in { c, b } do
				for _, gui in { "ScreenGui", "BillboardGui", "SurfaceGui", "TextLabel", "ImageLabel", "Frame" } do
					t.expect(`{gui} {string.find(text, `Instance.new("{gui}")`, 1, true) == nil}`).toBe(`{gui} true`)
				end
			end
			t.expect(count(b, 'Instance.new("Part")')).toBe(1) -- inside the one loop over KEEN_PIECES
			t.expect(count(c, "KeenMarker.build()")).toBe(1)
			t.expect(string.find(c, "if m then\n\t\treturn m", 1, true) ~= nil).toBe(true) -- the pool guard
			t.expect(count(c, "Workspace:BulkMoveTo(markerParts, marker.cframes")).toBe(1)
			t.expect(count(c, "SkillFxLogic.keenMarkerFrame(")).toBe(1)
			t.expect(string.find(c, "if resized then", 1, true) ~= nil).toBe(true)
			-- the chip numbers come from IceController (one source of truth)
			for _, k in { "IceController.CHIP_LIFT", "IceController.CHIP_H", "IceController.CHIP_DISTANCE" } do
				t.expect(`{k} {string.find(c, k, 1, true) ~= nil}`).toBe(`{k} true`)
			end
		end
	)

	t.test(
		"SKL-01 rev 89 Keen nose marker frame: tables reused, Size per band, calm motion, Low effects steady",
		function()
			local st = SkillFxLogic.newKeenMarker()
			local cframes = st.cframes
			t.expect(#cframes).toBe(SkillFxLogic.KEEN_PARTS)
			-- 10 s standing still at 60 Hz, 90 studs away: one resize (the first frame), the same table
			for i = 0, 600 do
				keenAt(90, 10, 5, i / 60, false, st)
			end
			t.expect(st.cframes).toBe(cframes)
			t.expect(st.resizes).toBe(1)
			-- walking from 150 to 20 studs: Size is written once per band crossed, never per frame
			local walk = SkillFxLogic.newKeenMarker()
			local frames = 0
			for i = 0, 130 * 60 / 8 do -- 8 studs/s
				keenAt(150 - i * 8 / 60, 0, 5, i / 60, false, walk)
				frames += 1
			end
			t.expect(walk.cframes ~= nil and walk.resizes <= math.ceil(130 / SkillFxLogic.KEEN_BAND) + 2).toBe(true)
			t.expect(walk.resizes < frames / 20).toBe(true)
			-- jitter at a band edge (a player rocking on the spot) keeps the band
			local edge = SkillFxLogic.newKeenMarker()
			for i = 0, 300 do
				keenAt(60 + 0.6 * math.sin(i), 0, 5, i / 60, false, edge)
			end
			t.expect(edge.resizes <= 2).toBe(true)
			t.expect(SkillFxLogic.keenBand(10, 49.5)).toBe(10)
			t.expect(SkillFxLogic.keenBand(10, 55.9)).toBe(10)
			t.expect(SkillFxLogic.keenBand(10, 56.5)).toBe(11)
			t.expect(SkillFxLogic.keenBand(nil, 0 / 0)).toBe(0)
			-- motion: a bob of KEEN_BOB x height upward only, a sway within KEEN_SWAY, on the 2 s pulse
			local lowY = keenAt(90, 0, 5, 0, true).base.Position.Y
			local lo, hi = math.huge, -math.huge
			local lastYaw: number? = nil
			local maxStep = 0
			local h = 0
			for i = 0, 240 do
				local k = keenAt(90, 0, 5, i / 60, false)
				h = k.st.height
				local y = k.base.Position.Y
				lo, hi = math.min(lo, y), math.max(hi, y)
				local front = k.base.ZVector -- the marker's face (+Z) turns about facing the camera (yaw 0 here)
				local yaw = math.deg(math.atan2(front.X, front.Z))
				t.expect(math.abs(yaw) <= SkillFxLogic.KEEN_SWAY + 1e-6).toBe(true)
				if lastYaw then
					maxStep = math.max(maxStep, math.abs(yaw - lastYaw))
				end
				lastYaw = yaw
			end
			t.expect(math.abs(lo - lowY) < 1e-6).toBe(true) -- never below its rest
			t.expect(math.abs((hi - lo) - SkillFxLogic.KEEN_BOB * h) < 1e-3).toBe(true)
			t.expect(maxStep < 2).toBe(true) -- degrees between two 60 Hz frames: a calm turn
			t.expect(SkillFxLogic.KEEN_PERIOD >= 1.5).toBe(true)
			local a0 = keenAt(90, 0, 5, 0.3, false).st.cframes[3]
			local a1 = keenAt(90, 0, 5, 0.3 + SkillFxLogic.KEEN_PERIOD, false).st.cframes[3]
			t.expect((a0.Position - a1.Position).Magnitude < 1e-4).toBe(true) -- one cycle per KEEN_PERIOD
			-- Low effects: still (no bob, no sway) at any clock, facing the camera
			local first = keenAt(90, 15, 5, 0, true).st.cframes
			for _, now in { 0.25, 0.5, 1, 1.7, 3.3 } do
				local again = keenAt(90, 15, 5, now, true).st.cframes
				for i = 1, #first do
					t.expect((again[i].Position - first[i].Position).Magnitude < 1e-9).toBe(true)
					t.expect(again[i].LookVector:Dot(first[i].LookVector) > 1 - 1e-9).toBe(true)
				end
			end
			local k = keenAt(90, 15, 5, 0, true)
			local toCam = (k.cam.Position - k.base.Position) * Vector3.new(1, 0, 1)
			t.expect(k.base.LookVector:Dot(toCam.Unit) < -0.999).toBe(true) -- its +Z (front) faces the camera
		end
	)

	t.test(
		"SKL-01-AC5 rev 89 Keen nose marker hides in Thaw focus, is back on the first frame, goes with the target",
		function()
			-- the marker shows exactly when the outline does (the controller's `keenPart`): emulate its frame
			local tr = SkillFxLogic.newKeenTracker()
			local part: string? = nil
			local function frame(sense: string, focus: string?): boolean
				if SkillFxLogic.keenFrame(tr, sense, focus, 1 / 60, part ~= nil) then
					part = if SkillFxLogic.keenShown(sense, focus) then sense else nil
				end
				return part ~= nil
			end
			t.expect(frame("b1", nil)).toBe(true)
			t.expect(frame("b1", "b1")).toBe(false) -- Thaw focus: hidden that frame
			for _ = 1, 120 do
				t.expect(frame("b1", "b1")).toBe(false)
			end
			t.expect(frame("b1", nil)).toBe(true) -- the first frame after focus
			t.expect(frame("b2", nil)).toBe(true) -- a new target: moved that frame
			t.expect(part).toBe("b2")
			t.expect(frame("", nil)).toBe(false) -- the follower stored: the server sends "" (within 1 s)
			local client = source(CONTROLLER_PATH, CONTROLLER_FILE)
			if not client then
				t.skip("needs the sources (Studio plugin context or the offline runner)")
			end
			local c = code(client :: string)
			-- one decision for both: updateSense sets keenPart and hides the marker with the outline; the
			-- frame draws the marker only for keenPart; the remote handler re-decides at once
			local sense = string.match(c, "local function updateSense%(%)(.-)\nend") or ""
			t.expect(string.find(sense, "keenShown(senseId, BeamController.current())", 1, true) ~= nil).toBe(true)
			t.expect(string.find(sense, "keenPart = part", 1, true) ~= nil).toBe(true)
			t.expect(string.find(sense, "hideMarker()", 1, true) ~= nil).toBe(true)
			local step = string.match(c, "local function stepKeen%(.-%)(.-)\nend") or ""
			t.expect(string.find(step, "placeMarker(part, now)", 1, true) ~= nil).toBe(true)
			t.expect(string.find(step, "if not part or not h then\n\t\thideMarker()", 1, true) ~= nil).toBe(true)
			t.expect(count(c, "placeMarker(")).toBe(2) -- its definition and the one call in stepKeen
			local remote = string.match(
				c,
				'Net.event%("KeenNose"%).OnClientEvent:Connect%(function%(id: any%)(.-)end%)'
			) or ""
			t.expect(string.find(remote, "updateSense()", 1, true) ~= nil).toBe(true)
		end
	)

	t.test("SKL-01 rev 89 Keen nose marker colours: pink on dark ground and sky, a plum rim on snow", function()
		local pink, rim = SkillFxLogic.KEEN_COLOR, SkillFxLogic.KEEN_RIM
		-- the rim outlines the pink (the arrow's shape reads at any size)
		t.expect(SkillFxLogic.contrast(pink, rim) >= 3).toBe(true)
		-- white snow and near-white ice: the plum rim stands far off it
		t.expect(SkillFxLogic.contrast(rim, Color3.new(1, 1, 1)) >= 7).toBe(true)
		t.expect(SkillFxLogic.contrast(rim, Theme.ICE_WHITE) >= 7).toBe(true)
		-- every ground a player walks on, the ice, the night and a day sky: one of the two tones stands
		-- >= 3:1 off it, or (mid-dark green, grey and violet grounds, where no pink and dark pair reaches
		-- 3:1) the pink is far off it in colour (delta E >= 70); the pink is never close (>= 60)
		local grounds: { { name: string, color: Color3 } } = {}
		for _, b in Biomes.list do
			table.insert(grounds, { name = `{b.id} snow`, color = Biomes.FROZEN_GROUND[b.id].color })
			table.insert(grounds, { name = `{b.id} ground`, color = b.palette.ground })
			table.insert(grounds, { name = `{b.id} ground2`, color = b.palette.ground2 })
			table.insert(grounds, { name = `{b.id} ice`, color = b.ice.color })
		end
		for _, key in { "snow", "frost", "lobbyGrass", "lobbyStone" } do
			table.insert(grounds, { name = `lobby {key}`, color = Theme.world[key] })
		end
		table.insert(grounds, { name = "night", color = Color3.fromRGB(12, 16, 34) })
		table.insert(grounds, { name = "day sky", color = Color3.fromRGB(150, 200, 245) })
		local byHue = 0
		for _, g in grounds do
			local best = math.max(SkillFxLogic.contrast(pink, g.color), SkillFxLogic.contrast(rim, g.color))
			local dE = SkillFxLogic.deltaE(pink, g.color)
			t.expect(`{g.name} {best >= 3 or dE >= 70}`).toBe(`{g.name} true`)
			t.expect(`{g.name} dE {dE >= 60}`).toBe(`{g.name} dE true`)
			if best < 3 then
				byHue += 1
			end
		end
		t.expect(byHue <= 8).toBe(true) -- the hue-only grounds stay the exception
		-- its own colour: off the Hearth glow and the Sure-foot prints
		t.expect(SkillFxLogic.deltaE(rim, SkillFxLogic.PRINT_RIM) >= 20).toBe(true)
		t.expect(SkillFxLogic.deltaE(rim, SkillFxLogic.HEARTH_COLOR) >= 30).toBe(true)
	end)

	t.test("SKL-01 Codex P3: Hearth glow steady state does no per-frame decode, scan or measure", function()
		-- three owners: A has a Hearth follower drawn, B has no Hearth, C's model is not drawn yet
		local models = { A = { id = "mA" }, A2 = { id = "mA2" }, C = { id = "mC" } }
		local roster: { [string]: number? } = { A = 7, C = 3 }
		local drawn = { A = true, C = false }
		local io = {
			on = function(p: string): boolean
				return roster[p] ~= nil
			end,
			pick = function(p: string): number?
				return roster[p]
			end,
			find = function(p: string, key: number): any
				if p == "A" then
					return if key == 7 then models.A else models.A2
				end
				return if drawn[p] then models[p] else nil
			end,
			measure = function(_m: any): (number, Vector3, number)
				return 4.4, Vector3.new(0.1, -1.2, 0), 1
			end,
		}
		local cache = SkillFxLogic.newHearthCache()
		for _, p in { "A", "B", "C" } do
			SkillFxLogic.hearthRoster(cache, p)
		end
		local function frames(n: number)
			for _ = 1, n do
				for p in cache.entries do
					SkillFxLogic.hearthEntry(cache, p, io)
				end
			end
		end
		frames(1)
		t.expect(`{cache.picks} {cache.finds} {cache.measures}`).toBe("2 2 1") -- A and C; B has no Hearth
		frames(600) -- 10 s at 60 Hz, nothing changes
		t.expect(`{cache.picks} {cache.finds} {cache.measures}`).toBe("2 2 1")
		local a = SkillFxLogic.hearthEntry(cache, "A", io) :: any
		t.expect(a.model).toBe(models.A)
		t.expect(a.across == 4.4 and a.bottom == Vector3.new(0.1, -1.2, 0)).toBe(true)
		-- C's model is drawn (a follower model came): the models are looked up once, A's is kept
		drawn.C = true
		SkillFxLogic.hearthModels(cache)
		frames(600)
		t.expect(`{cache.picks} {cache.finds} {cache.measures}`).toBe("2 4 2")
		-- A stores that follower and follows another Hearth pet: one decode, one lookup, one measure
		roster.A = 9
		SkillFxLogic.hearthRoster(cache, "A")
		frames(600)
		t.expect(`{cache.picks} {cache.finds} {cache.measures}`).toBe("3 5 3")
		t.expect((SkillFxLogic.hearthEntry(cache, "A", io) :: any).model).toBe(models.A2)
		-- A's Hearth ends: no decode or lookup, the model goes; B and C left untouched
		roster.A = nil
		SkillFxLogic.hearthRoster(cache, "A")
		frames(600)
		t.expect(`{cache.picks} {cache.finds} {cache.measures}`).toBe("3 5 3")
		t.expect((SkillFxLogic.hearthEntry(cache, "A", io) :: any).model).toBe(nil)
		SkillFxLogic.hearthDrop(cache, "B")
		t.expect(cache.entries.B).toBe(nil)
		t.expect(SkillFxLogic.hearthEntry(cache, "B", io)).toBe(nil)
		-- glows: updated within GLOW_RANGE and the view cone only (or right beside the camera)
		local cam = CFrame.lookAt(Vector3.new(0, 10, 0), Vector3.new(0, 10, -1))
		t.expect(SkillFxLogic.glowSeen(cam, Vector3.new(0, 0, -50))).toBe(true)
		t.expect(SkillFxLogic.glowSeen(cam, Vector3.new(40, 0, -60))).toBe(true)
		t.expect(SkillFxLogic.glowSeen(cam, Vector3.new(0, 0, 60))).toBe(false) -- behind
		t.expect(SkillFxLogic.glowSeen(cam, Vector3.new(0, 0, -130))).toBe(false) -- too far
		t.expect(SkillFxLogic.glowSeen(cam, Vector3.new(0, 4, 6))).toBe(true) -- beside the camera
		t.expect(SkillFxLogic.glowSeen(cam, Vector3.new(0 / 0, 0, 0))).toBe(false)
		t.expect(SkillFxLogic.glowAlpha(0, true)).toBe(SkillFxLogic.glowAlpha(1.3, true))
		for i = 0, 50 do
			local alpha = SkillFxLogic.glowAlpha(i * 0.1, false)
			t.expect(alpha >= 0.45 and alpha <= 0.7).toBe(true)
		end
		-- the controller: decode, scan and bounds only inside the cache's io (one place each), and the
		-- frame resolves through SkillFxLogic.hearthEntry; the attribute and model events only mark it
		local client = source(CONTROLLER_PATH, CONTROLLER_FILE)
		if not client then
			t.skip("needs the sources (Studio plugin context or the offline runner)")
		end
		local c = code(client :: string)
		t.expect(count(c, "FollowFormation.decode(")).toBe(1)
		t.expect(count(c, "f:GetChildren()")).toBe(1)
		t.expect(count(c, "GetBoundingBox()")).toBe(1)
		-- rev 106: one picker for Hearth and Frost aura: defined, called only by an aura's io
		t.expect(count(c, "skillKey(")).toBe(2)
		t.expect(count(c, "followerModel(")).toBe(1)
		t.expect(string.find(c, "return skillKey(player, skill)", 1, true) ~= nil).toBe(true)
		t.expect(string.find(c, "find = followerModel", 1, true) ~= nil).toBe(true)
		t.expect(string.find(c, "measure = measure", 1, true) ~= nil).toBe(true)
		t.expect(string.find(c, "SkillFxLogic.hearthEntry(cache, player, aura.io)", 1, true) ~= nil).toBe(true)
		t.expect(string.find(c, "GetAttributeChangedSignal(attr)", 1, true) ~= nil).toBe(true)
		t.expect(string.find(c, "SkillFxLogic.glowSeen(cam.CFrame", 1, true) ~= nil).toBe(true)
		t.expect(string.find(c, "Players:GetPlayers()", 1, true) ~= nil).toBe(true) -- start only
		local frame = string.match(c, "local function updateAura%(aura: Aura, now: number%)(.-)\nend") or ""
		t.expect(#frame > 100).toBe(true)
		t.expect(string.find(frame, "GetPlayers", 1, true) == nil).toBe(true)
		t.expect(string.find(frame, "decode", 1, true) == nil).toBe(true)
		t.expect(string.find(frame, "GetChildren", 1, true) == nil).toBe(true)
	end)

	t.test("SKL-01-AC4 Hearth reach ring is drawn at the server's radius (20 studs), faint", function()
		local radius = EconomyData.skills.hearth.radius
		t.expect(radius).toBe(20)
		t.expect(SkillFxLogic.hearthRadius()).toBe(radius)
		for _, lowFx in { false, true } do
			for i = 0, 50 do
				local z = SkillFxLogic.hearthZone(i * 0.1, lowFx)
				t.expect(z.radius).toBe(radius) -- the outer edge is the true reach, never the pet's size
				t.expect(math.abs(z.radius - z.inner - SkillFxLogic.ZONE_WALL) < 1e-9).toBe(true)
				t.expect(z.transparency >= 0.5 and z.transparency <= 0.7).toBe(true)
			end
		end
		t.expect(SkillFxLogic.hearthZone(0, true).transparency).toBe(SkillFxLogic.hearthZone(1.3, true).transparency)
		-- the nearest three owners within range, nearest first
		local list = {
			{ key = "far", dist = 120 },
			{ key = "c", dist = 30 },
			{ key = "a", dist = 5 },
			{ key = "d", dist = 60 },
			{ key = "b", dist = 12 },
		}
		local shown = SkillFxLogic.zoneOwners(list)
		t.expect(#shown).toBe(3)
		t.expect(`{shown[1]},{shown[2]},{shown[3]}`).toBe("a,b,c")
		t.expect(#SkillFxLogic.zoneOwners({ { key = "x", dist = 0 / 0 } })).toBe(0)
		t.expect(#SkillFxLogic.zoneOwners({})).toBe(0)
	end)

	-- SKL-01-AC7 (closing fix 2026-12-10; B68-1 saw the reach ring only on cobblestone on desktop): the ring
	-- round a Hearth owner on a 667 x 375 phone at the default camera, on snow. Measured on the faintest
	-- breath (ZONE_ALPHA[2]): its band is at least MIN_PX thick wherever it is on screen, and the
	-- ring over each zone's snow differs from that snow by delta E >= 20 (a plain colour difference; 2.3
	-- is the just-noticeable one). A handle adornment is drawn unlit, so its colour is blended as drawn.
	t.test("SKL-01-AC7 Hearth reach ring reads on every snow on a 667 x 375 phone (band px, colour)", function()
		local MIN_PX, MIN_DE = 2, 20
		local radius = SkillFxLogic.hearthRadius()
		local faint = SkillFxLogic.ZONE_ALPHA[2]
		t.expect(math.abs(SkillFxLogic.hearthZone(0, false).transparency - faint) < 0.2).toBe(true)
		local inner = radius - SkillFxLogic.ZONE_WALL
		local y = SkillFxLogic.ZONE_HEIGHT / 2 + 0.05 -- SkillFxController.drawReach over the feet's ground
		local worst, onScreen = math.huge, 0
		for _, pitch in { 15, 30 } do
			local cam = followCam(pitch)
			for deg = 0, 359, 2 do
				local a = math.rad(deg)
				local dir = Vector3.new(math.sin(a), 0, -math.cos(a))
				local po = project(cam, dir * radius + Vector3.new(0, y, 0))
				local pi = project(cam, dir * inner + Vector3.new(0, y, 0))
				local inView = po.Z > 0.5
					and pi.Z > 0.5
					and po.X >= 0
					and po.X <= PHONE.X
					and po.Y >= 0
					and po.Y <= PHONE.Y
				if inView then
					onScreen += 1
					worst = math.min(worst, Vector2.new(po.X - pi.X, po.Y - pi.Y).Magnitude)
				end
			end
		end
		t.expect(onScreen >= 60).toBe(true) -- a good part of the ring is in view at both pitches
		t.expect(`band {math.floor(worst * 100) / 100} px >= {MIN_PX}: {worst >= MIN_PX}`)
			.toBe(`band {math.floor(worst * 100) / 100} px >= {MIN_PX}: true`)
		local ring = SkillFxLogic.HEARTH_COLOR
		local grounds: { { name: string, color: Color3 } } = {}
		for _, b in Biomes.list do
			table.insert(grounds, { name = `{b.id} snow`, color = Biomes.FROZEN_GROUND[b.id].color })
		end
		for _, key in { "snow", "frost" } do
			table.insert(grounds, { name = `lobby {key}`, color = Theme.world[key] })
		end
		for _, g in grounds do
			local c = g.color
			local seen = Color3.new(
				ring.R * (1 - faint) + c.R * faint,
				ring.G * (1 - faint) + c.G * faint,
				ring.B * (1 - faint) + c.B * faint
			)
			local d = SkillFxLogic.deltaE(seen, c)
			t.expect(`{g.name} dE {math.floor(d)} {d >= MIN_DE}`).toBe(`{g.name} dE {math.floor(d)} true`)
		end
	end)

	t.test("SKL-01-AC7 the translucent shell edge remains bounded from 20 to 150 studs", function()
		local previous = 0
		for _, distance in { 0, 20, 50, 90, 150, 300 } do
			local width = SkillFxLogic.keenEdgeWidth(SkillFxLogic.keenBand(-1, distance))
			t.expect(width >= previous and width >= 0.035 and width <= 0.14).toBe(true)
			if distance == 20 then
				t.expect(width).toBe(0.035)
			elseif distance >= 90 then
				t.expect(width).toBe(0.14)
			end
			previous = width
		end
	end)

	-- SKL-01-AC7 (closing fix 2026-12-10, B68-1 D2: "the Highlight exists (Enabled, Adornee = the block,
	-- depth Occluded, outline 0.32, fill 0.86) but no pink outline or tint is visible"). The block part the
	-- server names is the hitbox, Transparency 1 (every client draws the ice around it), and a Highlight
	-- draws only rendered geometry. The outline now adorns the client's drawn ice (IceController.visualFor),
	-- as the FTUE glow always did.
	t.test("SKL-01-AC7 B68-1 D2: the Keen outline adorns the block's drawn ice, never the invisible hitbox", function()
		local hitbox, visual = { name = "hitbox" }, { name = "visual" }
		t.expect(SkillFxLogic.keenAdornee(hitbox, 1, visual)).toBe(visual)
		t.expect(SkillFxLogic.keenAdornee(hitbox, 0, visual)).toBe(visual) -- the drawn ice even then
		t.expect(SkillFxLogic.keenAdornee(hitbox, 1, nil)).toBe(nil) -- not drawn yet: no outline
		t.expect(SkillFxLogic.keenAdornee(hitbox, 0.4, nil)).toBe(hitbox) -- a drawn part outlines itself
		t.expect(SkillFxLogic.keenAdornee(nil, 0, nil)).toBe(nil)
		local server = source({ "ServerScriptService", "Server", "Systems", "Ice" }, "src/server/Systems/Ice.luau")
		local client = source(CONTROLLER_PATH, CONTROLLER_FILE)
		local ice = source(
			{ "StarterPlayer", "StarterPlayerScripts", "Client", "Controllers", "IceController" },
			"src/client/Controllers/IceController.luau"
		)
		if not server or not client or not ice then
			t.skip("needs the sources (Studio plugin context or the offline runner)")
		end
		-- the premise: the server's block part is an invisible hitbox, and the client keeps its drawn ice
		t.expect(string.find(code(server :: string), "part.Transparency = 1", 1, true) ~= nil).toBe(true)
		t.expect(
			string.find(code(ice :: string), "function IceController.visualFor(part: BasePart): Model?", 1, true) ~= nil
		)
			.toBe(true)
		local c = code(client :: string)
		-- every frame the mark shows, the outline is put on the drawn ice (it may be built after the mark)
		local step = string.match(c, "local function stepKeen%(.-%)(.-)\nend") or ""
		t.expect(string.find(step, "adornKeen(h, part)", 1, true) ~= nil).toBe(true)
		local adorn = string.match(c, "local function adornKeen%(.-%)(.-)\nend") or ""
		t.expect(string.find(adorn, "SkillFxLogic.keenAdornee(", 1, true) ~= nil).toBe(true)
		t.expect(string.find(adorn, "IceController.visualFor(part)", 1, true) ~= nil).toBe(true)
		-- never the hitbox itself, and a Highlight lost with a replaced camera is made again
		t.expect(string.find(c, "Adornee = part", 1, true) == nil).toBe(true)
		local ensure = string.match(c, "local function ensureHighlight%(%): Highlight(.-)\nend") or ""
		t.expect(string.find(ensure, "if h and h.Parent then", 1, true) ~= nil).toBe(true)
	end)

	t.test("SKL-01 Wide net rim only while a Wide net line counts; Sure-foot prints once per footstep", function()
		local lines = {
			u1 = { k = "wideNet", v = 0.05, st = "off" },
			u2 = { k = "income", v = 0.1, st = "on" },
		}
		t.expect(SkillFxLogic.active(lines, "wideNet")).toBe(false)
		lines.u3 = { k = "wideNet", v = 0.05, st = "on" }
		t.expect(SkillFxLogic.active(lines, "wideNet")).toBe(true)
		lines.u3.st = "max"
		t.expect(SkillFxLogic.active(lines, "wideNet")).toBe(true)
		t.expect(SkillFxLogic.active(lines, "sureFoot")).toBe(false)
		t.expect(SkillFxLogic.active(nil, "wideNet")).toBe(false)
		local outer, inner = SkillFxLogic.netRim(8.3, true)
		t.expect(outer).toBe(8.3)
		t.expect(math.abs(outer - inner - SkillFxLogic.NET_RIM) < 1e-9).toBe(true)
		t.expect((SkillFxLogic.netRim(8.3, false))).toBe(nil)
		t.expect((SkillFxLogic.netRim(0.1, true))).toBe(nil)
		t.expect(SkillFxLogic.NET_RIM_ALPHA < 0.8).toBe(true) -- brighter than the 0.8 disc

		-- walk 10 s at 18 studs/s, 60 Hz: one print per FeedbackLogic stride (the footstep sounds')
		local acc, steps = 0, 0
		for _ = 1, 600 do
			local step
			step, acc = SkillFxLogic.footstep(acc, 18 / 60, 18, true)
			if step then
				steps += 1
			end
		end
		local stride = FeedbackLogic.stride(18)
		t.expect(math.abs(steps - math.floor(180 / stride)) <= 1).toBe(true)
		-- none standing, in the air or in focus; the count restarts
		local e1, a1 = SkillFxLogic.footstep(2, 1, 1, true)
		t.expect(e1).toBe(false)
		t.expect(a1).toBe(0)
		t.expect((SkillFxLogic.footstep(2, 5, 18, false))).toBe(false)
	end)

	t.test("SKL-01-AC7 Sure-foot print reads on every zone's snow and thawed ground (>= 3:1)", function()
		-- every ground a player walks on: each zone's tinted snow
		-- (Config/Biomes.FROZEN_GROUND, which world/Biome builds), its thawed ground in two tones, and the
		-- lobby's snow, frost, grass and stone
		local grounds: { { name: string, color: Color3 } } = {}
		for _, b in Biomes.list do
			local frozen = Biomes.FROZEN_GROUND[b.id]
			t.expect(frozen ~= nil).toBe(true)
			table.insert(grounds, { name = `{b.id} snow`, color = frozen.color })
			table.insert(grounds, { name = `{b.id} ground`, color = b.palette.ground })
			table.insert(grounds, { name = `{b.id} ground2`, color = b.palette.ground2 })
		end
		for _, key in { "snow", "frost", "lobbyGrass", "lobbyStone" } do
			table.insert(grounds, { name = `lobby {key}`, color = Theme.world[key] })
		end
		table.insert(grounds, { name = "ice white", color = Theme.ICE_WHITE })
		t.expect(#grounds >= 3 * #Biomes.list + 5).toBe(true)
		for _, g in grounds do
			local c = SkillFxLogic.printContrast(g.color)
			t.expect(`{g.name} {c >= 3}`).toBe(`{g.name} true`)
			-- and the print is not lost in hue either: one tone is far off the ground
			local d = math.max(
				SkillFxLogic.deltaE(SkillFxLogic.PRINT_RIM, g.color),
				SkillFxLogic.deltaE(SkillFxLogic.PRINT_CORE, g.color)
			)
			t.expect(`{g.name} dE {d >= 40}`).toBe(`{g.name} dE true`)
		end
		-- on ANY ground: every grey and every pure hue at 16 brightness steps
		local worst = math.huge
		for i = 0, 255 do
			local v = i / 255
			worst = math.min(worst, SkillFxLogic.printContrast(Color3.new(v, v, v)))
			for _, hue in { 0, 1 / 6, 2 / 6, 3 / 6, 4 / 6, 5 / 6 } do
				worst = math.min(worst, SkillFxLogic.printContrast(Color3.fromHSV(hue, 0.6, v)))
			end
		end
		t.expect(worst >= 3.2).toBe(true)
		-- two tones that read against each other (the print's shape on any ground)
		t.expect(SkillFxLogic.contrast(SkillFxLogic.PRINT_RIM, SkillFxLogic.PRINT_CORE) >= 7).toBe(true)
		-- its own colour: not Keen nose pink, not the Hearth glow
		t.expect(SkillFxLogic.deltaE(SkillFxLogic.PRINT_RIM, SkillFxLogic.KEEN_COLOR) >= 30).toBe(true)
		t.expect(SkillFxLogic.deltaE(SkillFxLogic.PRINT_RIM, SkillFxLogic.HEARTH_COLOR) >= 30).toBe(true)
		-- the QA defect: the old blue puff #2D6FE6 at birth was under 3:1 on the Grotto's lilac snow
		local old = Color3.fromHex("#2D6FE6")
		t.expect(SkillFxLogic.contrast(old, Biomes.FROZEN_GROUND.grotto.color) < 3).toBe(true)
	end)

	t.test("SKL-01-AC7 Sure-foot print is large on a 667 x 375 phone at the default camera", function()
		local cam = followCam(15)
		local w, l = SkillFxLogic.PRINT_W, SkillFxLogic.PRINT_L
		for _, behind in { 0, 1, 2, 3, 4 } do -- studs behind the feet (the trail the player leaves)
			local c = Vector3.new(SkillFxLogic.PRINT_SIDE, SkillFxLogic.PRINT_LIFT, behind)
			local left = project(cam, c - Vector3.new(w / 2, 0, 0))
			local right = project(cam, c + Vector3.new(w / 2, 0, 0))
			local near = project(cam, c + Vector3.new(0, 0, l / 2))
			local far = project(cam, c - Vector3.new(0, 0, l / 2))
			local across, along = right.X - left.X, near.Y - far.Y
			t.expect(`{behind} {across >= 18 and along >= 12}`).toBe(`{behind} true`)
			-- on the screen, and clear of the touch keep boxes (bottom centre)
			local p = project(cam, c)
			t.expect(`{behind} {p.Y < PHONE.Y and p.Z > 0}`).toBe(`{behind} true`)
			t.expect(p.X > 110 and p.X < PHONE.X - 95).toBe(true)
		end
		-- a print is about a foot: calm, never a slab
		t.expect(w <= 1.2 and l <= 1.6 and SkillFxLogic.CORE_W < w and SkillFxLogic.CORE_L < l).toBe(true)
	end)

	t.test("SKL-01 Sure-foot prints come from a fixed pool (cap), fade, and leave both feet on landing", function()
		local cap = SkillFxLogic.PRINT_CAP
		t.expect(cap >= 8 and cap <= 16).toBe(true)
		local pool = SkillFxLogic.newPrintPool()
		local born = pool.born
		t.expect(#born).toBe(cap)
		-- 60 s at the fastest walk (24 studs/s), 60 Hz
		local acc, now, maxLive, sides = 0, 0, 0, 0
		local used: { [number]: boolean } = {}
		for _ = 1, 3600 do
			now += 1 / 60
			local step
			step, acc = SkillFxLogic.footstep(acc, 24 / 60, 24, true)
			if step then
				local i, side = SkillFxLogic.takePrint(pool, now)
				t.expect(i >= 1 and i <= cap).toBe(true)
				used[i] = true
				sides += side
			end
			maxLive = math.max(maxLive, SkillFxLogic.livePrints(pool, now))
		end
		t.expect(maxLive <= cap).toBe(true)
		t.expect(pool.born).toBe(born) -- the same table: nothing allocated per step
		t.expect(#pool.born).toBe(cap)
		local n = 0
		for _ in used do
			n += 1
		end
		t.expect(n).toBe(cap) -- every slot is reused, never more
		t.expect(math.abs(sides) <= 1).toBe(true) -- left and right alternate
		-- at that speed the prints of the last PRINT_LIFE s all fit in the pool (none cut short)
		local perSecond = 24 / FeedbackLogic.stride(24)
		t.expect(perSecond * SkillFxLogic.PRINT_LIFE <= cap).toBe(true)
		-- fade: full until the last PRINT_FADE s, then out; gone at PRINT_LIFE; Low effects: no fade
		local life, fade = SkillFxLogic.PRINT_LIFE, SkillFxLogic.PRINT_FADE
		t.expect(SkillFxLogic.printFade(0, false)).toBe(0)
		t.expect(SkillFxLogic.printFade(life - fade - 0.01, false)).toBe(0)
		local mid = SkillFxLogic.printFade(life - fade / 2, false)
		t.expect(math.abs(mid - 0.5) < 1e-6).toBe(true)
		t.expect(SkillFxLogic.printFade(life, false)).toBe(nil)
		t.expect(SkillFxLogic.printFade(-1, false)).toBe(nil)
		t.expect(SkillFxLogic.printFade(life - 0.05, true)).toBe(0)
		t.expect(SkillFxLogic.printFade(life, true)).toBe(nil)
		t.expect(SkillFxLogic.printAlpha(0.05, 0)).toBe(0.05)
		t.expect(SkillFxLogic.printAlpha(0.05, 1)).toBe(1)
		t.expect(life >= 1.5 and life <= 3).toBe(true) -- long enough to see the trail, never clutter
		-- landing: both feet after a real jump; the burst only without Low effects
		local f1, b1 = SkillFxLogic.landing(0.2, false)
		t.expect(f1 or b1).toBe(false) -- a step down a kerb is no landing
		local f2, b2 = SkillFxLogic.landing(0.6, false)
		t.expect(f2 and b2).toBe(true)
		local f3, b3 = SkillFxLogic.landing(0.6, true)
		t.expect(f3).toBe(true)
		t.expect(b3).toBe(false)
		-- the burst grows and fades out within BURST_LIFE
		local lastR = 0
		for i = 0, 9 do
			local r, a = SkillFxLogic.burst(i * SkillFxLogic.BURST_LIFE / 10)
			t.expect(r ~= nil and a ~= nil).toBe(true)
			t.expect((r :: number) >= lastR).toBe(true)
			lastR = r :: number
		end
		t.expect((SkillFxLogic.burst(SkillFxLogic.BURST_LIFE))).toBe(nil)
		t.expect(lastR <= SkillFxLogic.BURST_RADIUS[2]).toBe(true)
	end)
end
