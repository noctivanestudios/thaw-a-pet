--!strict
-- Feedback (AUD-01; owner 2026-12-04: "sounds for almost every action, and more effects for actions so
-- they do not feel flat"): one client layer that gives every player action and game event outside the
-- thaw minigame its sound and a short, pooled, text-free effect (Config/FeedbackBank; inventory and
-- fun cards in docs/notes/FEEL.md). It only listens: existing remotes (Notify, BlockCracked, WorldFx),
-- attributes (runner parts, Weather, AwayAt), HudController's panel signals, the synced profile and
-- the PlayerGui's buttons, so no other controller changed for it. Cosmetic and local: it never sends
-- anything to the server and a missing sound or effect never stops an action.
--
-- Budgets: a cooldown per action (FeedbackLogic.pass), effects pooled in Effects/FeedbackFx, counts
-- halved and heavy effects off with Low effects, uiDots off with reduced motion, sounds only from
-- verified bank entries (Effects/FeedbackAudio). Other agents: FeedbackController.fire(name, opts) is
-- the one-line hook for a new action (e.g. a future net swing).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local FeedbackBank = require(Shared.Config.FeedbackBank)
local FeedbackLogic = require(Shared.Logic.FeedbackLogic)
local AchievementsLayout = require(Shared.Logic.AchievementsLayout)
local PetsConfig = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)
local RevealTiming = require(Shared.Logic.RevealTiming)

local FeedbackAudio = require(script.Parent.Parent.Effects.FeedbackAudio)
local FeedbackFx = require(script.Parent.Parent.Effects.FeedbackFx)
local FeedbackMusicController = require(script.Parent.FeedbackMusicController)
local FollowerController = require(script.Parent.FollowerController)
local HudController = require(script.Parent.HudController)
local ProfileController = require(script.Parent.ProfileController)
local SettingsController = require(script.Parent.SettingsController)

local FeedbackController = {}
FeedbackController.order = 95

local player = Players.LocalPlayer
local WHITE = Color3.new(1, 1, 1)
local NEAR = 90 -- studs: other players' runner effects within this range of the camera

export type FireOpts = {
	at: Vector3?, -- the effect's world point (and the 3D sound's, for a spatial action)
	ground: Vector3?, -- where a ring or pillar stands (default: `at`)
	target: GuiObject?, -- a screen effect's HUD element
	n: number?, -- the escalation step (level, day, stars, tier, count, amount step)
	color: Color3?, -- for effects without their own colour (the rarity's)
	volume: number?, -- extra volume scale
	mute: boolean?, -- effects only
	skip: { [string]: boolean }?, -- effect kinds left out this time
	key: string?, -- the cooldown key (default: the action name)
}

local gate = FeedbackLogic.newGate()
local lastCueAt = -math.huge -- the last feedback sound (a toast with an action stays quiet)
-- `muted`: fired with its sound off (effects only; QA reads it for the rev 132 one-sound-per-action check)
export type LogEntry = { t: number, name: string, muted: boolean }
local log: { LogEntry } = {}

local function lowFx(): boolean
	local ok, v = pcall(SettingsController.shown, "lowFx")
	return ok and v == true
end

local function rootOf(model: Model?): BasePart?
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The local character's chest and feet points, or nil.
local function selfPoints(): (Vector3?, Vector3?)
	local character = player.Character
	local root = rootOf(character)
	if not character or not root then
		return nil, nil
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	local drop = (if hum then hum.HipHeight else 2) + root.Size.Y / 2
	return root.Position, root.Position - Vector3.new(0, drop, 0)
end

local function remember(name: string, muted: boolean)
	table.insert(log, { t = os.clock(), name = name, muted = muted })
	if #log > 120 then
		table.remove(log, 1)
	end
end

-- Plays action `name` from Config/FeedbackBank: its sound (unless muted) and its effects. Returns
-- whether it passed its cooldown.
function FeedbackController.fire(name: string, opts: FireOpts?): boolean
	local a = FeedbackBank.actions[name]
	if not a then
		return false
	end
	local o: FireOpts = opts or {}
	local now = os.clock()
	if not FeedbackLogic.pass(gate, o.key or name, now, a.cooldown) then
		return false
	end
	remember(name, o.mute == true)
	local esc = FeedbackLogic.escalate(a.escalate, o.n)
	if a.sound and not o.mute then
		local sound = FeedbackAudio.play(a.sound, {
			group = a.group :: string,
			volume = (a.volume or 1) * (o.volume or 1),
			pitch = (a.pitch or 1) + esc.pitch,
			pitchVary = a.pitchVary,
			at = if a.spatial then o.at else nil,
		})
		if sound and name ~= "ui_toast" then
			lastCueAt = now
		end
	end
	local vfx = a.vfx
	if not vfx then
		return true
	end
	local low = lowFx()
	local at, ground = o.at, o.ground or o.at
	if a.at == "self" and not at then
		at, ground = selfPoints()
	end
	for _, v in vfx do
		if not FeedbackLogic.draws(v, low) or (o.skip and o.skip[v.kind]) then
			continue
		end
		local color = v.color or o.color or WHITE
		local count = FeedbackLogic.count(v.count, esc.count, low)
		local size = (v.size or 1) * esc.size
		if v.kind == "uiRing" then
			FeedbackFx.uiRing(o.target or (if v.to then FeedbackFx.hud(v.to) else nil), color, size)
		elseif v.kind == "uiDots" then
			FeedbackFx.uiDots(o.target or (if v.to then FeedbackFx.hud(v.to) else nil), color, count, size)
		elseif v.kind == "ring" or v.kind == "pillar" then
			if ground then
				FeedbackFx.world(v.kind, ground, color, count, size)
			end
		elseif at then
			FeedbackFx.world(v.kind, at, color, count, size)
		end
	end
	return true
end

-- The last fired actions (QA: which cue played when), newest last.
function FeedbackController.log(): { LogEntry }
	return table.clone(log)
end

local function num(x: any, default: number): number
	return if type(x) == "number" and x == x then x else default
end

local function rarityOf(speciesId: any): (number, Color3)
	local sp = if type(speciesId) == "string" then PetsConfig.byId[speciesId] else nil
	local r = if sp then Rarities.byId[sp.rarity] else nil
	return (if r then r.tier else 1), (if r then r.color else WHITE)
end

-- UI: taps, panels, toasts -------------------------------------------------------------------------

local revealSkip: (() -> ())? = nil
-- buttons already hooked (a button moved inside the PlayerGui is announced again); weak keys
local hooked: { [GuiButton]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function hookButton(b: GuiButton)
	if hooked[b] then
		return
	end
	hooked[b] = true
	if b.Name == "RevealCard" then
		b.Activated:Connect(function()
			if revealSkip then
				revealSkip()
			end
		end)
		return
	end
	if b.Name == "Close" then
		b.Activated:Connect(function()
			FeedbackController.fire("ui_close")
		end)
		return
	end
	if FeedbackBank.silentButtons[b.Name] then
		return
	end
	b.Activated:Connect(function()
		FeedbackController.fire("ui_tap")
	end)
end

local function onToast()
	-- the toast's own action sounded already (same frame or just before): stay quiet
	task.delay(0.1, function()
		if os.clock() - lastCueAt >= FeedbackBank.toastQuiet then
			FeedbackController.fire("ui_toast")
		end
	end)
end

local function watchGui()
	local pg = player:WaitForChild("PlayerGui")
	local function added(d: Instance)
		if d:IsA("GuiButton") then
			hookButton(d)
		elseif d:IsA("Frame") and d.Parent and d.Parent.Name == "Toasts" then
			onToast()
		end
	end
	for _, d in pg:GetDescendants() do
		if d:IsA("GuiButton") then
			hookButton(d)
		end
	end
	pg.DescendantAdded:Connect(added)
	HudController.onOpen(function(_name: string)
		FeedbackController.fire("ui_open")
	end)
	HudController.onClose(function()
		-- close listeners run before the panel is cleared and on every close call: only a panel that
		-- really closes sounds (not a switch to another panel, which plays ui_open)
		local wasOpen = HudController.isOpen()
		if wasOpen then
			task.defer(function()
				if HudController.isOpen() == nil then
					FeedbackController.fire("ui_close")
				end
			end)
		end
	end)
end

-- World lookups --------------------------------------------------------------------------------------

local function barrierPoint(zoneId: string): Vector3?
	for _, m in CollectionService:GetTagged("FrostBarrier") do
		if m:GetAttribute("Zone") == zoneId then
			if m:IsA("Model") then
				return m:GetPivot().Position
			elseif m:IsA("BasePart") then
				return m.Position
			end
		end
	end
	return nil
end

-- The ExhibitPet{slot} model nearest the local character (every pen's pets share the names), within
-- 120 studs.
local function exhibitModel(slot: number): Model?
	local folder = Workspace:FindFirstChild("Exhibits")
	local me = selfPoints()
	if not folder or not me then
		return nil
	end
	local best: Model? = nil
	local bestD = 120
	for _, m in folder:GetChildren() do
		if m:IsA("Model") and m.Name == `ExhibitPet{slot}` then
			local d = (m:GetPivot().Position - me).Magnitude
			if d < bestD then
				best, bestD = m, d
			end
		end
	end
	return best
end

local function modelPoints(m: Model): (Vector3, Vector3)
	local cf, size = m:GetBoundingBox()
	return cf.Position, cf.Position - Vector3.new(0, size.Y / 2, 0)
end

-- Notify ----------------------------------------------------------------------------------------------

-- the last base placement that sounded (spec rev 132: a follower it moved to the Base puffs quietly)
local lastPlaceAt = -math.huge
local PLACE_QUIET = 0.6 -- seconds

local function onNotify(kind: any, payload: any)
	if type(kind) ~= "string" then
		return
	end
	local p = if type(payload) == "table" then payload else {}
	if kind == "reject" then
		-- spec rev 160: a quiet refusal (Guard.tellQuiet) makes no sound
		if p.quiet ~= true then
			FeedbackController.fire("ui_reject")
		end
	elseif kind == "upgrade" then
		FeedbackController.fire("upgrade", { n = num(p.level, 1) })
	elseif kind == "zone" then
		FeedbackController.fire("zone_unlock")
		local id = p.id
		if type(id) == "string" then
			-- the barrier melts on the next state sync (ZonesController)
			task.delay(0.2, function()
				local at = barrierPoint(id)
				if at then
					FeedbackController.fire("barrier_melt", { at = at, ground = at - Vector3.new(0, 6, 0) })
				end
			end)
		end
	elseif kind == "zoneReturn" then
		FeedbackController.fire("zone_return")
	elseif kind == "collected" then
		FeedbackController.fire("coin_collect", { n = FeedbackLogic.amountStep(p.amount) })
	elseif kind == "exhibit" then
		if p.action == "place" then
			lastPlaceAt = os.clock()
			local slot = num(p.slot, 0)
			FeedbackController.fire("pet_show", { key = "pet_show_sound", skip = { ring = true, sparkle = true } })
			-- the pet model is built when the exhibit state syncs
			task.delay(0.35, function()
				local m = exhibitModel(slot)
				if m then
					local at, ground = modelPoints(m)
					FeedbackController.fire("pet_show", { at = at, ground = ground, mute = true })
				end
			end)
		elseif p.action == "remove" then
			FeedbackController.fire("pet_unshow")
		elseif p.action == "auto" or p.action == "set" then
			-- Show best, or a set put on the base in one action ("set": Put on base): one sound (rev 132)
			lastPlaceAt = os.clock()
			FeedbackController.fire("pet_show", { key = "pet_show_sound" })
		end
	elseif kind == "vipDaily" then
		-- SHP-03: the VIP daily claim (FeedbackBank "daily": the gift cue; spec rev 168 removed the free
		-- daily reward that shared it)
		FeedbackController.fire("daily", { key = "vipDaily" })
	elseif kind == "achievement" then
		-- ACH-02 (rev 111): achievements done; the title cue when one of them gives a title (Systems/Titles
		-- sends no "title" Notify then); never a Studio test fixture's (Codex audit 2026-12-05c #5)
		if AchievementsLayout.toastText(p) then
			if AchievementsLayout.hasTitle(p) then
				FeedbackController.fire("title_unlock")
			else
				FeedbackController.fire("milestone", { n = #p.items, key = "note" })
			end
		end
	elseif kind == "title" then
		FeedbackController.fire("title_unlock")
	elseif kind == "milestone" then
		local items = if type(p.items) == "table" then #p.items else 1
		FeedbackController.fire("milestone", { n = items })
	elseif kind == "petEvolve" then
		FeedbackController.fire("pet_evolve", { n = num(p.stars, 1) })
	elseif kind == "petRelease" then
		FeedbackController.fire("pet_release", { n = num(p.released, 1) })
	elseif kind == "petRename" then
		FeedbackController.fire("pet_rename")
	elseif kind == "purchase" then
		FeedbackController.fire("purchase")
	elseif kind == "catch" and p.state == "running" then
		FeedbackController.fire("chase_start")
	end
end

-- Runners (the chase) ---------------------------------------------------------------------------------

type Gone = { t: number, at: Vector3, ground: Vector3 }
local runnerGone: Gone? = nil
local crackedAt = -math.huge
local pendingReveal: { tier: number, color: Color3 }? = nil

local function partPoints(part: BasePart): (Vector3, Vector3)
	return part.Position, part.Position - Vector3.new(0, part.Size.Y / 2, 0)
end

local function nearCamera(at: Vector3): boolean
	local cam = Workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - at).Magnitude <= NEAR
end

local function catchSuccess(g: Gone, tier: number, color: Color3)
	FeedbackController.fire("catch_success", { at = g.at, ground = g.ground })
	local plan = FeedbackLogic.reveal(FeedbackBank.reveal, tier)
	if plan.world then
		FeedbackController.fire("reveal_world", {
			at = g.at,
			ground = g.ground,
			n = tier,
			color = color,
			skip = { pillar = not plan.pillar },
		})
	end
end

local function watchRunner(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	local mine = part:GetAttribute("Owner") == player.UserId
	local at, ground = partPoints(part)
	local lastState = part:GetAttribute("State")
	-- spec rev 162b: a runner still breaking out of its block (State "breakout") bolts when that state ends
	local bolted = lastState ~= "breakout"
	if bolted and (mine or nearCamera(at)) then
		FeedbackController.fire("runner_bolt", { at = at, ground = ground, key = "runner_bolt" .. part.Name })
	end
	local lastRing = num(part:GetAttribute("Ring"), 0)
	local tickN = 0
	local tiredShown = false
	part.AttributeChanged:Connect(function(attr: string)
		local p0, g0 = partPoints(part)
		if attr == "State" then
			local s = part:GetAttribute("State")
			if s == lastState then
				return
			end
			lastState = s
			if not mine and not nearCamera(p0) then
				bolted = bolted or s ~= "breakout"
				return
			end
			if not bolted and s ~= "breakout" then
				bolted = true
				if s ~= "freezing" then -- a recovered tick may re-freeze it before it ever ran: no bolt
					FeedbackController.fire("runner_bolt", { at = p0, ground = g0, key = "runner_bolt" .. part.Name })
				end
			end
			if s == "rushTell" then
				FeedbackController.fire("rush_warn", { at = p0, ground = g0 })
			elseif s == "tired" and not tiredShown then
				-- once per runner: a tired runner still dashes (spec rev 167 bursts and cuts), and each dash
				-- ends back in "tired"
				tiredShown = true
				FeedbackController.fire("runner_tired", { at = p0, ground = g0, key = "runner_tired" .. part.Name })
			elseif s == "vanished" then
				FeedbackController.fire("runner_vanish", { at = p0, ground = g0, key = "runner_vanish" .. part.Name })
			elseif s == "freezing" then
				local cf = part:GetAttribute("FreezeCFrame")
				local pos = if typeof(cf) == "CFrame" then cf.Position else p0
				FeedbackController.fire(
					"runner_refreeze",
					{ at = pos, ground = g0, key = "runner_refreeze" .. part.Name }
				)
			end
		elseif attr == "RushImpact" and (mine or nearCamera(p0)) then
			FeedbackController.fire("rush_hit", { at = p0, ground = g0 })
		elseif mine and attr == "InRange" then
			if part:GetAttribute("InRange") == true then
				FeedbackController.fire("catch_lock", { at = p0 })
			end
		elseif mine and attr == "Ring" then
			local ring = num(part:GetAttribute("Ring"), 0)
			local q = FeedbackLogic.ringTick(lastRing, ring)
			lastRing = ring
			if q then
				tickN = q
				FeedbackController.fire("catch_tick", { at = p0, n = tickN })
			end
		end
	end)
	if mine then
		part.AncestryChanged:Connect(function()
			if part:IsDescendantOf(Workspace) then
				return
			end
			-- re-frozen or escaped: not a catch
			if lastState == "freezing" or lastState == "vanished" then
				return
			end
			local p0, g0 = partPoints(part)
			local g: Gone = { t = os.clock(), at = p0, ground = g0 }
			runnerGone = g
			-- the grant's BlockCracked may have come first
			local pending = pendingReveal
			if pending and os.clock() - crackedAt < 1 then
				pendingReveal = nil
				catchSuccess(g, pending.tier, pending.color)
			end
		end)
	end
end

local function watchRunners()
	task.spawn(function()
		local world = Workspace:WaitForChild("World", 60)
		local folder = world and world:WaitForChild("Runners", 60)
		if not folder then
			return
		end
		for _, c in folder:GetChildren() do
			task.spawn(watchRunner, c)
		end
		folder.ChildAdded:Connect(function(c)
			-- attributes arrive with the part; read them a frame later to be safe
			task.defer(watchRunner, c)
		end)
	end)
end

-- Reveal (BlockCracked) ---------------------------------------------------------------------------

local revealToken = 0

local function onCracked(_id: any, record: any, _coins: any, isNew: any, _reveal: any)
	if type(record) ~= "table" then
		return
	end
	local tier, color = rarityOf(record.sp)
	local plan = FeedbackLogic.reveal(FeedbackBank.reveal, tier)
	local m = RevealTiming.marks(tier)
	revealToken += 1
	local token = revealToken
	local burstDone = false
	lastCueAt = os.clock()
	-- the catch pop and the world reaction where the pet was caught
	local g = runnerGone
	if g and os.clock() - g.t < 1 then
		runnerGone = nil
		catchSuccess(g, tier, color)
	else
		crackedAt = os.clock()
		pendingReveal = { tier = tier, color = color }
		task.delay(1, function()
			pendingReveal = nil
		end)
	end
	if plan.duck then
		FeedbackMusicController.duck(m.total)
	end
	local function burst()
		if burstDone or token ~= revealToken then
			return
		end
		burstDone = true
		if plan.band then
			FeedbackAudio.play(plan.band, { group = "SFX", volume = plan.volume })
			lastCueAt = os.clock()
		end
	end
	if plan.build and m.burst - m.charge > 0.15 then
		task.delay(m.charge, function()
			if token == revealToken and not burstDone then
				FeedbackController.fire("reveal_build")
			end
		end)
	end
	task.delay(m.burst, burst)
	if isNew == true then
		task.delay(m.show, function()
			if token == revealToken then
				FeedbackController.fire("reveal_new")
			end
		end)
	end
	-- a tap before the burst jumps the card to its show: the burst sounds at once
	revealSkip = function()
		burst()
	end
end

-- Profile diffs (coins, followers, titles, locks) ----------------------------------------------------

local lastCoins: number? = nil
local followers: { [string]: boolean } = {}
local equipped = ""
local locks: { [string]: boolean } = {}

local function followerModelFor(speciesId: string): Model?
	local ok, models = pcall(FollowerController.modelsFor, player)
	if not ok or type(models) ~= "table" then
		return nil
	end
	for i = #models, 1, -1 do
		local m = models[i]
		if m.Parent and m:GetAttribute("Species") == speciesId then
			return m
		end
	end
	return nil
end

-- last known points of own follower models by species (a stored pet's model is gone when we hear)
local followerSpots: { [string]: { at: Vector3, ground: Vector3 } } = {}

local function trackFollowers()
	task.spawn(function()
		while true do
			task.wait(0.5)
			local ok, models = pcall(FollowerController.modelsFor, player)
			if ok and type(models) == "table" then
				for _, m in models do
					local sp = m:GetAttribute("Species")
					if m.Parent and type(sp) == "string" then
						local at, ground = modelPoints(m)
						followerSpots[sp] = { at = at, ground = ground }
					end
				end
			end
		end
	end)
end

local function onState()
	local state = ProfileController.state
	-- coins that rose with no other cue (merged; checked a moment later so the cue's Notify lands first)
	local coins = state.coins
	if type(coins) == "number" then
		local before = lastCoins
		lastCoins = coins
		if before and coins > before then
			local delta = coins - before
			task.delay(0.3, function()
				if FeedbackLogic.coinTick(delta, os.clock() - lastCueAt, 0.6) then
					FeedbackController.fire("coins_gain", { target = FeedbackFx.hud("Coins") })
				end
			end)
		end
	end
	-- followers: a new one pops in, a stored one puffs away. Spec rev 132: one follow sound per change
	-- however many pets started following (Follow them, a quick-follow swap); the puff is quiet when the
	-- same change started a follow or a base placement just sounded (moved to the Base)
	if type(state.followers) == "table" then
		local cue = FeedbackLogic.followCue(followers, state.followers, os.clock() - lastPlaceAt, PLACE_QUIET)
		local now: { [string]: boolean } = {}
		for _, uid in state.followers do
			if type(uid) == "string" then
				now[uid] = true
			end
		end
		if cue.follow then
			local rec = ProfileController.pets[cue.follow]
			local sp = if type(rec) == "table" then rec.sp else nil
			task.delay(0.35, function()
				local m = if type(sp) == "string" then followerModelFor(sp) else nil
				local at, ground = selfPoints()
				if m then
					at, ground = modelPoints(m)
				end
				FeedbackController.fire("pet_follow", { at = at, ground = ground })
			end)
		end
		if cue.store then
			local rec = ProfileController.pets[cue.store]
			local sp = if type(rec) == "table" then rec.sp else nil
			local spot = if type(sp) == "string" then followerSpots[sp] else nil
			local at, ground = selfPoints()
			if spot then
				at, ground = spot.at, spot.ground
			end
			task.delay(0.15, function()
				FeedbackController.fire(
					"pet_store",
					{ at = at, ground = ground, mute = cue.storeMuted or os.clock() - lastPlaceAt < PLACE_QUIET }
				)
			end)
		end
		followers = now
	end
	-- an equipped title changed (not the first sync)
	local titles = state.titles
	local eq = if type(titles) == "table" and type(titles.equipped) == "string" then titles.equipped else ""
	if eq ~= equipped then
		equipped = eq
		if eq ~= "" then
			FeedbackController.fire("title_equip")
		end
	end
end

local function onPets()
	for uid, rec in ProfileController.pets do
		if type(rec) == "table" then
			local lk = rec.lk == true
			local before = locks[uid]
			if before ~= nil and before ~= lk then
				FeedbackController.fire("pet_lock")
			end
			locks[uid] = lk
		end
	end
end

local function seed()
	local state = ProfileController.state
	lastCoins = if type(state.coins) == "number" then state.coins else nil
	table.clear(followers)
	if type(state.followers) == "table" then
		for _, uid in state.followers do
			if type(uid) == "string" then
				followers[uid] = true
			end
		end
	end
	local titles = state.titles
	equipped = if type(titles) == "table" and type(titles.equipped) == "string" then titles.equipped else ""
	for uid, rec in ProfileController.pets do
		if type(rec) == "table" then
			locks[uid] = rec.lk == true
		end
	end
end

-- Lifecycle -----------------------------------------------------------------------------------------

function FeedbackController.start(_snapshot: { [string]: any })
	seed()
	local roles: { string } = {}
	for _, a in FeedbackBank.actions do
		if a.sound then
			table.insert(roles, a.sound)
		end
	end
	for _, r in FeedbackBank.reveal.bands do
		table.insert(roles, r)
	end
	FeedbackAudio.preload(roles)
	watchGui()
	watchRunners()
	trackFollowers()
	Net.event("Notify").OnClientEvent:Connect(onNotify)
	Net.event("BlockCracked").OnClientEvent:Connect(onCracked)
	-- trading (TRD-01, Systems/Trade): an invite to this player; a trade that went through
	Net.event("TradeSync").OnClientEvent:Connect(function(kind: any)
		if kind == "invite" then
			FeedbackController.fire("trade_invite")
		elseif kind == "done" then
			FeedbackController.fire("trade_done")
		end
	end)
	Net.event("WorldFx").OnClientEvent:Connect(function(kind: any, payload: any)
		local p = if type(payload) == "table" then payload else {}
		if kind == "rareFind" or kind == "rareChase" then
			-- the finder's own catch already celebrates on the reveal card
			if p.userId ~= player.UserId then
				FeedbackController.fire("rare_banner")
			end
		elseif kind == "festival" then
			FeedbackController.fire("festival")
			FeedbackMusicController.duck(2.5)
		end
	end)
	ProfileController.onChanged(function(what: string)
		if what == "state" then
			onState()
		elseif what == "pets" then
			onPets()
		end
	end)
	-- weather turns (Systems/Weather sets the Workspace attribute; the first value is not a change), one
	-- cooldown per weather (FeedbackLogic.weatherKey), so every new weather sounds its cue
	local weather = Workspace:GetAttribute("Weather")
	Workspace:GetAttributeChangedSignal("Weather"):Connect(function()
		local w = Workspace:GetAttribute("Weather")
		local key = FeedbackLogic.weatherKey(weather, w)
		weather = w
		if key then
			FeedbackController.fire("weather_change", { key = key })
		end
	end)
	-- the Away card (AwayController opens it on the same attribute, also when it is already set)
	local function away()
		if num(player:GetAttribute("AwayStored"), 0) > 0 then
			task.delay(0.4, function()
				FeedbackController.fire("away_reward")
			end)
		end
	end
	player:GetAttributeChangedSignal("AwayAt"):Connect(away)
	if player:GetAttribute("AwayAt") ~= nil then
		away()
	end
end

return FeedbackController
