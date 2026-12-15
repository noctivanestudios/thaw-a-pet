--!strict
-- Pet animation on the client (ANM-01, GAME_SPEC §7 Pet animation, §13 budget). Finds every drawn
-- PetBuilder pet by its attributes (Species, Plan) where the other controllers put them: followers
-- (Workspace.Followers), exhibit pets (Workspace.Exhibits), runners (Workspace.Runners; the PetRunner
-- part's State picks run, hold or slide) and the PlayerGui previews (the reveal card, the Pets detail
-- and the Bestiary; not the grid cards). Each gets a rig (Logic/PetRig, one per form, built within
-- a frame budget) and a runtime (Logic/PetAnim); every update writes its parts round the model's
-- current pivot, so the controllers that move the whole model (PivotTo, ScaleTo) keep doing so
-- unchanged: Body's PivotOffset is set to its pose inverted (PetAnim.bodyOffset) so GetPivot still
-- answers the unposed pivot. Never derive it from GetPivot: that feedback collapsed every animated
-- pet in the engine (2026-12-04; PetAnim "Model pivot").
-- Budget (§7 Cost): the FULL_MAX nearest on-screen pets within FULL_DIST every frame, the other
-- on-screen ones within SLOW_DIST at SLOW_DT, none beyond or off screen (tiers every RETIER seconds);
-- world parts move in one Workspace:BulkMoveTo per frame; no tables are made per frame. Low effects or
-- Reduced Motion: only a small body bob (PetAnim). MicroProfiler label "PetAnim".
-- Happy reaction: a follower the player did not have before (a catch), a new exhibit pet and the
-- reveal card's pet; PetAnimController.react(model) for others.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FollowerController = require(script.Parent.FollowerController)
local PetAnim = require(Shared.Logic.PetAnim)
local PetVisibility = require(Shared.Logic.PetVisibility)
local worldView = PetVisibility.new()
local PetRig = require(Shared.Logic.PetRig)
local PetsConfig = require(Shared.Config.Pets)
local SleepEyes = require(Shared.Logic.SleepEyes)
local CatchController = require(script.Parent.CatchController)
local SettingsController = require(script.Parent.SettingsController)

local PetAnimController = {}
PetAnimController.order = 70 -- after the controllers that make the folders and draw the pets
PetAnimController.ATTRIBUTE = "PetAnim" -- set on every model this animates

-- PlayerGui previews that move (LookView; the reveal card's model carries none)
local VIEWS: { [string]: boolean } = { detail = true, bestiary = true, reveal = true }
local RETIER = 0.25 -- seconds between tier passes
local RIG_BUDGET = 0.002 -- seconds per frame spent building rigs
local SPEED_RATE = 10 -- 1/s: ground speed smoothing
local TELEPORT = 120 -- studs/s: faster is a blink, not a run
local WARMUP = 4 -- seconds after start before new followers and exhibit pets react
local REACT_DELAY = 0.35
local LOST_TIME = 10 -- seconds a model may stay unparented before its record goes
local FRAMES = 300 -- frame-time samples kept for budget()

type Rec = {
	model: Model,
	ctx: PetAnim.Context,
	rt: PetAnim.Runtime?,
	parts: { BasePart },
	body: BasePart?, -- the PrimaryPart, whose PivotOffset keeps GetPivot on the unposed pivot
	bodyIndex: number, -- its index in `parts`
	world: boolean,
	slot: PetAnim.Slot,
	lastPos: Vector3?,
	speed: number,
	acc: number,
	atRest: boolean,
	sized: boolean,
	closed: SleepEyes.State?,
	staticLidScale: number?,
	runner: BasePart?,
	reactAt: number?,
	lostAt: number?, -- clock when it left its root (Workspace or PlayerGui)
	stagger: number, -- 0..SLOW_DT: where its 10 Hz updates fall, so slow pets do not all move together
	root: Instance, -- Workspace for world pets, the PlayerGui for previews
	conns: { RBXScriptConnection },
}

local recs: { [Model]: Rec } = {}
local list: { Rec } = {} -- the same records, for iteration and ranking
local slots: { PetAnim.Slot } = {}
local pending: { Rec } = {} -- waiting for a rig
local rigs: { [string]: { PetRig.Rig } } = {}
local seenKeys: { [string]: boolean } = {}
local clock = 0
local turnExhibits: ((number, number, number) -> ())? = nil
local nextPhase = 0
local startedAt = math.huge
local retierAcc = RETIER
local bulkParts: { BasePart } = {}
local bulkCFrames: { CFrame } = {}
-- the PrimaryParts moved in this frame's BulkMoveTo and their PivotOffsets, set right after it
local bulkBodies: { BasePart } = {}
local bulkOffsets: { CFrame } = {}
local times = table.create(FRAMES, 0)
local timeAt = 0
local timeCount = 0
local stats = { full = 0, slow = 0, held = 0, views = 0, parts = 0, rigs = 0, rigMs = 0 }
local localPlayer = Players.LocalPlayer

local function lowMotion(): boolean
	return SettingsController.shown("lowFx") == true or GuiService.ReducedMotionEnabled
end

local function familyOfModel(model: Model): string?
	local sp = PetsConfig.byId[model:GetAttribute("Species") :: any]
	return if sp then PetAnim.familyOf(sp) else nil
end

-- Rigs are built in a coroutine that yields once the frame's RIG_BUDGET is spent (PetAnim.fit pauses
-- between steps), so a species seen for the first time costs no frame more than the budget plus one step.
local frameStart = 0
local building: thread? = nil
local buildingRec: Rec? = nil
local function pause()
	if os.clock() - frameStart >= RIG_BUDGET and coroutine.isyieldable() then
		coroutine.yield()
	end
end

-- Each species keeps a fit for each distinct form. Uniformly scaled copies share the fit.
local function rigFor(d: PetRig.Described, family: string): PetRig.Rig
	local known = rigs[d.species]
	if known then
		for _, rig in known do
			if PetRig.fits(rig, d) then
				return rig
			end
		end
	else
		known = {}
		rigs[d.species] = known
	end
	local rig = PetRig.build(d.parts, {
		species = d.species,
		plan = d.plan,
		family = family,
		pivots = d.pivots,
		height = d.height,
		pause = pause,
	})
	PetAnim.fit(rig, pause)
	stats.rigs += 1
	table.insert(known :: { PetRig.Rig }, rig)
	return rig
end

-- Captures a record's rest pose and runtime (the model must be at rest: never posed by us yet).
local function prepare(rec: Rec): boolean
	local model = rec.model
	local family = familyOfModel(model)
	local d = PetRig.describe(model, model:GetScale())
	if not family or not d or #d.parts == 0 then
		return false
	end
	local rig = rigFor(d, family)
	if recs[model] ~= rec then
		return true -- dropped while its rig was built
	end
	local rest0: { CFrame } = table.create(#d.parts)
	local size0: { Vector3 } = table.create(#d.parts)
	for i, p in d.parts do
		rest0[i] = p.cf
		size0[i] = p.size
	end
	rec.parts = d.instances
	local body = model.PrimaryPart
	local bodyIndex = if body then table.find(d.instances, body) else nil
	rec.bodyIndex = bodyIndex or 0
	rec.body = if bodyIndex then body else nil
	local rt = PetAnim.newRuntime(rig, rest0, size0, d.height, rec.ctx, math.random())
	if rec.ctx == "follower" then
		rt.companion = FollowerController.companion(model)
	end
	rec.rt = rt
	rec.slot.parts = #d.parts
	-- tells the other drawers this pet moves its own body (FollowerController can drop its hop)
	model:SetAttribute(PetAnimController.ATTRIBUTE, true)
	return true
end

local function drop(model: Model)
	local rec = recs[model]
	if not rec then
		return
	end
	recs[model] = nil
	for _, c in rec.conns do
		c:Disconnect()
	end
	local i = table.find(list, rec)
	if i then
		table.remove(list, i)
	end
	local k = table.find(slots, rec.slot) -- ranking sorts the slots: find it by identity
	if k then
		table.remove(slots, k)
	end
	local p = table.find(pending, rec)
	if p then
		table.remove(pending, p)
	end
end

-- Writes the current rt.out (and sizes) to the parts; world parts are batched for BulkMoveTo unless
-- `direct` (a model out of the Workspace). The body's PivotOffset follows its part (after the
-- BulkMoveTo for batched ones), so GetPivot / PivotTo keep meaning the unposed pivot for every other
-- controller: it is the body's pose inverted, never derived from GetPivot (PetAnim "Model pivot").
local function write(rec: Rec, rt: PetAnim.Runtime, direct: boolean?)
	-- Direct writes restore a held or detached pet to its original appearance.
	if rec.closed or SleepEyes.closed(rt) then
		rec.closed = SleepEyes.apply(rec.parts, rt, rec.closed, direct)
	end
	local out = rt.out
	local bulk = rec.world and not direct
	if bulk then
		for i, part in rec.parts do
			table.insert(bulkParts, part)
			table.insert(bulkCFrames, out[i])
		end
	else
		for i, part in rec.parts do
			part.CFrame = out[i]
		end
	end
	-- Reduced motion keeps a fixed expression. Write sizes on transitions
	-- and scale changes only, including the first frame back at rest.
	local resized = rt.squashing or rt.crouch > 0 or rt.staticLids
	if (resized or rec.sized) and (not rt.staticLids or rec.staticLidScale ~= rt.scale) then
		local sizes = if resized then rt.outSize else rt.size
		for i, part in rec.parts do
			if rt.crouch == 0 or part.Size ~= sizes[i] then
				part.Size = sizes[i]
			end
		end
		rec.sized = resized
		rec.staticLidScale = if rt.staticLids then rt.scale else nil
	end
	local body = rec.body
	if body then
		local offset = PetAnim.bodyOffset(rt, rec.bodyIndex)
		if bulk then
			table.insert(bulkBodies, body)
			table.insert(bulkOffsets, offset)
		else
			body.PivotOffset = offset
		end
	end
	stats.parts += #rec.parts
end

local function restore(rec: Rec)
	local rt = rec.rt
	if not rt or rec.atRest then
		return
	end
	PetAnim.restPose(rt, PetAnim.pivotFrom(rt, rec.model:GetPivot()))
	rec.sized = true
	write(rec, rt, true)
	rec.atRest = true
end

local function inView(rt: PetAnim.Runtime, pivot: CFrame, scale: number): (boolean, number)
	local rig = rt.rig
	-- A huge follower can grow off camera. rt.k only changes after a successful
	-- pose, so using it here could keep a newly visible pet culled indefinitely.
	local half = rt.h0 * scale * 0.5
	local center = pivot.Position + pivot.UpVector * (rig.height * half)
	local radius = math.max(rig.height, rig.length, rig.width) * half
	return PetVisibility.test(worldView, center, radius, PetAnim.SLOW_DIST)
end

local function update(rec: Rec, dt: number, low: boolean, previous: number)
	rec.acc = 0
	local rt = rec.rt
	if not rt then
		return
	end
	local model = rec.model
	-- the pivot the last frame wrote round while nobody moved the model (no drift), else the new one
	local measured = model:GetPivot()
	local scale = model:GetScale()
	if rec.world then
		local visible, dist = inView(rt, measured, scale)
		if not visible then
			rec.lastPos = nil
			return
		end
		-- Demote on the crossing frame. Promotions still go through rank so
		-- a camera move cannot exceed either the pet or the part budget.
		if rec.slot.tier == 2 and dist > PetAnim.FULL_DIST then
			rec.slot.tier = 1
			stats.full -= 1
			stats.slow += 1
			if not PetAnim.slowDue(previous, clock, rec.stagger) then
				rec.acc = dt
				return
			end
		end
	end
	local pivot = PetAnim.pivotFrom(rt, measured)
	local pos = pivot.Position
	local last = rec.lastPos
	if last and dt > 0 then
		local dx, dz = pos.X - last.X, pos.Z - last.Z
		local v = math.sqrt(dx * dx + dz * dz) / dt
		if v > TELEPORT then
			v = 0
		end
		rec.speed += (v - rec.speed) * (1 - math.exp(-SPEED_RATE * dt))
	end
	rec.lastPos = pos
	local mode: PetAnim.Mode = "move"
	local runner = rec.runner
	if runner then
		local state = runner:GetAttribute("State")
		mode = if type(state) == "string" then PetAnim.STATE_MODE[state] or "move" else "move"
	end
	if rec.reactAt and clock >= rec.reactAt then
		rec.reactAt = nil
		if not low then
			PetAnim.react(rt)
		end
	end
	-- dug in or frozen and already still: nothing to write
	if mode == "hold" and rt.st.amp == 0 and rec.atRest then
		return
	end
	PetAnim.update(rt, dt, rec.speed, mode, low, scale, pivot)
	write(rec, rt)
	rec.atRest = mode == "hold" and rt.st.amp == 0
end

-- The runner part a drawn runner model belongs to (CatchController draws one model per PetRunner).
local function runnerPart(model: Model): BasePart?
	for _, inst in CollectionService:GetTagged("PetRunner") do
		if inst:IsA("BasePart") and CatchController.modelOf(inst) == model then
			return inst
		end
	end
	return nil
end

-- The reveal card draws its pet in a WorldModel and marks no LookView (RevealController).
local function isRevealCard(model: Model): boolean
	local parent = model.Parent
	return model:GetAttribute("LookView") == nil and parent ~= nil and parent:IsA("WorldModel")
end

local function isPet(inst: Instance): boolean
	return inst:IsA("Model")
		and type(inst:GetAttribute("Species")) == "string"
		and type(inst:GetAttribute("Plan")) == "string"
		and inst:GetAttribute("Silhouette") == nil
end

local function track(model: Model, ctx: PetAnim.Context, root: Instance)
	local rec = recs[model]
	if rec then
		rec.lostAt = nil
		return
	end
	local world = root == Workspace
	nextPhase = PetAnim.nextPhase(nextPhase)
	local fresh: Rec = {
		model = model,
		ctx = ctx,
		rt = nil,
		parts = {},
		body = nil,
		bodyIndex = 1,
		world = world,
		slot = { dist = 0, visible = not world, parts = 0, tier = if world then 0 else 2 },
		lastPos = nil,
		speed = 0,
		acc = 0,
		atRest = true,
		sized = false,
		runner = nil,
		reactAt = nil,
		lostAt = nil,
		stagger = nextPhase,
		root = root,
		conns = {},
	}
	recs[model] = fresh
	table.insert(list, fresh)
	table.insert(slots, fresh.slot)
	table.insert(pending, fresh)
	-- the happy reaction for a pet that is new to this player
	local warm = clock - startedAt >= WARMUP
	if ctx == "view" then
		if model:GetAttribute("LookView") == "reveal" or isRevealCard(model) then
			-- Veiled fairies cue from the actual burst, including an early
			-- skip. Read the mark too in case the card is already unveiled.
			local ready = model:GetAttribute("RevealReady")
			if ready == false then
				table.insert(
					fresh.conns,
					model:GetAttributeChangedSignal("RevealReady"):Once(function()
						fresh.reactAt = clock
					end)
				)
			else
				fresh.reactAt = if ready == true then clock else clock + REACT_DELAY
			end
		end
	elseif ctx == "follower" then
		local key = model:GetAttribute("FollowKey")
		local mine = model:GetAttribute("OwnerId") == localPlayer.UserId
		if type(key) == "string" and mine then
			if warm and not seenKeys[key] then
				fresh.reactAt = clock + REACT_DELAY
			end
			seenKeys[key] = true
		end
	elseif ctx == "exhibit" then
		-- a slot of a plot showing a species it did not show before (a redraw for new stars is not new)
		local key = `exhibit:{model:GetFullName()}:{model:GetAttribute("Species")}`
		if warm and not seenKeys[key] then
			fresh.reactAt = clock + REACT_DELAY
		end
		seenKeys[key] = true
	end
	table.insert(
		fresh.conns,
		model.Destroying:Connect(function()
			drop(model)
		end)
	)
	table.insert(
		fresh.conns,
		model.AncestryChanged:Connect(function()
			-- a folder or a gui taken out without Destroy counts too
			local r = recs[model]
			if r then
				r.lostAt = if model:IsDescendantOf(root) then nil else (r.lostAt or clock)
			end
		end)
	)
	table.insert(
		fresh.conns,
		model.ChildRemoved:Connect(function(child: Instance)
			-- a part taken out: put the rest back at rest and capture the model again
			local r = recs[model]
			if r and child:IsA("BasePart") and table.find(r.parts, child :: BasePart) then
				restore(r)
				drop(model)
				track(model, ctx, root)
			end
		end)
	)
end

-- Watches a drawing controller's folder in the Workspace (made in its init; waited for otherwise).
local function watchFolder(name: string, ctx: PetAnim.Context)
	local function added(inst: Instance)
		if isPet(inst) then
			track(inst :: Model, ctx, Workspace)
		end
	end
	local function watch(folder: Instance)
		folder.DescendantAdded:Connect(added)
		for _, inst in folder:GetDescendants() do
			added(inst)
		end
	end
	local folder = Workspace:FindFirstChild(name)
	if folder then
		watch(folder)
		return
	end
	local conn: RBXScriptConnection
	conn = Workspace.ChildAdded:Connect(function(child: Instance)
		if child.Name == name then
			conn:Disconnect()
			watch(child)
		end
	end)
end

local function watchGui(gui: Instance)
	gui.DescendantAdded:Connect(function(inst: Instance)
		if not isPet(inst) or not inst:FindFirstAncestorWhichIsA("ViewportFrame") then
			return
		end
		local view = inst:GetAttribute("LookView")
		if (type(view) == "string" and VIEWS[view]) or isRevealCard(inst :: Model) then
			track(inst :: Model, "view", gui)
		end
	end)
end

-- Whether a preview is on screen: its ViewportFrame and every GuiObject above it visible, its gui on.
local function shown(model: Model): boolean
	local node: Instance? = model:FindFirstAncestorWhichIsA("ViewportFrame")
	while node do
		if node:IsA("GuiObject") then
			if not node.Visible then
				return false
			end
		elseif node:IsA("LayerCollector") then
			return node.Enabled
		end
		node = node.Parent
	end
	return false
end

-- The expensive sort is independent of the per-pose visibility test.
local function retier()
	for _, rec in list do
		local slot = rec.slot
		if rec.ctx == "runner" and not rec.runner then
			-- CatchController registers the view after the model is drawn: look it up here
			rec.runner = runnerPart(rec.model)
		end
		local rt = rec.rt
		if rec.world then
			if rt and not rec.lostAt then
				-- Followers resize with movement and giant runners resize at thaw and refreeze.
				local dynamic = rec.ctx == "follower" or rec.ctx == "runner"
				local scale = if dynamic then rec.model:GetScale() else rt.scale
				slot.visible, slot.dist = inView(rt, rec.model:GetPivot(), scale)
			else
				slot.dist = math.huge
				slot.visible = false
			end
		else
			-- previews sort last (tier 0 in the rank) and get their tier below
			slot.dist = math.huge
			slot.visible = false
		end
	end
	-- rank only the world pets: previews sort to the end with tier 0, then get theirs back
	local full, slow = PetAnim.rank(slots)
	stats.full, stats.slow = full, slow
	stats.held = 0
	stats.views = 0
	for _, rec in list do
		if not rec.world then
			rec.slot.tier = if not rec.lostAt and shown(rec.model) then 2 else 0
			stats.views += rec.slot.tier // 2
		elseif rec.slot.tier == 0 then
			stats.held += 1
		end
	end
end

local function step(dt: number)
	debug.profilebegin("PetAnim")
	local t0 = os.clock()
	local previous = clock
	clock += dt
	stats.parts = 0
	-- rigs and runtimes for new pets, within the frame budget
	frameStart = t0
	local tries = #pending
	while (building or (tries > 0 and #pending > 0)) and os.clock() - t0 < RIG_BUDGET do
		if not building then
			tries -= 1
			local rec = table.remove(pending, 1) :: Rec
			if rec.lostAt then
				table.insert(pending, rec) -- try again once it is drawn again
				continue
			end
			buildingRec = rec
			building = coroutine.create(function()
				if recs[rec.model] == rec and not prepare(rec) then
					drop(rec.model)
				end
			end)
		end
		local job = building :: thread
		local ok, err = coroutine.resume(job)
		if not ok then
			warn(`PetAnimController: {err}`)
			local failed = buildingRec
			if failed then
				drop(failed.model) -- not animated; never retried
			end
		end
		if coroutine.status(job) == "dead" then
			building = nil
			buildingRec = nil
		end
	end
	stats.rigMs += (os.clock() - t0) * 1000
	local camera = Workspace.CurrentCamera
	if camera then
		local vs = camera.ViewportSize
		PetVisibility.refresh(worldView, camera.CFrame, vs.X, vs.Y, camera.FieldOfView)
	else
		worldView.valid = false
	end
	retierAcc += dt
	if retierAcc >= RETIER then
		retierAcc = 0
		retier()
	end
	local low = lowMotion()
	-- Pivot the slot before sampling its rig, using the same staggered frame.
	if turnExhibits then
		turnExhibits(dt, previous, clock)
	end
	table.clear(bulkParts)
	table.clear(bulkCFrames)
	table.clear(bulkBodies)
	table.clear(bulkOffsets)
	for i = #list, 1, -1 do
		local rec = list[i]
		if rec.lostAt then
			if clock - rec.lostAt > LOST_TIME then
				restore(rec)
				rec.model:SetAttribute(PetAnimController.ATTRIBUTE, nil)
				drop(rec.model)
			end
			continue
		end
		local tier = rec.slot.tier
		if tier == 2 then
			update(rec, rec.acc + dt, low, previous)
		elseif tier == 1 then
			rec.acc += dt
			if PetAnim.slowDue(previous, clock, rec.stagger) then
				update(rec, rec.acc, low, previous)
			end
		else
			rec.acc = 0 -- no pose time carried across an invisible interval
			rec.lastPos = nil -- no speed across a gap
		end
	end
	if #bulkParts > 0 then
		local ok = pcall(Workspace.BulkMoveTo, Workspace, bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
		if not ok then
			-- a part left the Workspace this frame: write one by one
			for n, part in bulkParts do
				part.CFrame = bulkCFrames[n]
			end
		end
		for n, body in bulkBodies do
			body.PivotOffset = bulkOffsets[n]
		end
	end
	timeAt = timeAt % FRAMES + 1
	times[timeAt] = (os.clock() - t0) * 1000
	timeCount = math.min(timeCount + 1, FRAMES)
	debug.profileend()
end

function PetAnimController.bindExhibits(callback: (number, number, number) -> ())
	turnExhibits = callback
end

function PetAnimController.tier(model: Model): (number, number)
	local rec = recs[model]
	if not rec or rec.lostAt then
		return 0, 0
	end
	return rec.slot.tier, rec.stagger
end

-- Starts the happy reaction on a drawn pet (no-op for a model that is not animated).
function PetAnimController.react(model: Model)
	local rec = recs[model]
	if rec then
		rec.reactAt = clock
	end
end

-- Counts and frame times (ms of this controller's step, last FRAMES frames) for checks and the probe.
function PetAnimController.budget(): { [string]: any }
	local sorted = table.create(timeCount)
	for i = 1, timeCount do
		sorted[i] = times[i]
	end
	table.sort(sorted)
	local function at(q: number): number
		if #sorted == 0 then
			return 0
		end
		return sorted[math.clamp(math.ceil(q * #sorted), 1, #sorted)]
	end
	local families: { [string]: number } = {}
	for _, rec in list do
		local f = if rec.rt then rec.rt.family else "pending"
		families[f] = (families[f] or 0) + 1
	end
	return {
		pets = #list,
		full = stats.full,
		slow = stats.slow,
		held = stats.held,
		views = stats.views,
		partsLastFrame = stats.parts,
		rigs = stats.rigs,
		rigMs = stats.rigMs,
		medianMs = at(0.5),
		p95Ms = at(0.95),
		frames = #sorted,
		families = families,
		low = lowMotion(),
	}
end

-- Studio QA hook (a BindableFunction: a second `require` from the command bar would get another copy
-- of this module): "budget" -> budget(); "react" -> the happy reaction on every own follower;
-- "pets" -> { name, ctx, family, tier, speed } per tracked pet.
local function qaHook()
	if not RunService:IsStudio() then
		return
	end
	local qa = Instance.new("BindableFunction")
	qa.Name = "PetAnimQA"
	qa.OnInvoke = function(cmd: string): any
		if cmd == "budget" then
			return PetAnimController.budget()
		elseif cmd == "react" then
			local n = 0
			for _, rec in list do
				if rec.ctx == "follower" and rec.model:GetAttribute("OwnerId") == localPlayer.UserId then
					rec.reactAt = clock
					n += 1
				end
			end
			return n
		elseif cmd == "pets" then
			local out = {}
			for _, rec in list do
				table.insert(out, {
					name = rec.model.Name,
					ctx = rec.ctx,
					family = if rec.rt then rec.rt.family else nil,
					tier = rec.slot.tier,
					speed = math.floor(rec.speed * 10 + 0.5) / 10,
				})
			end
			return out
		end
		return nil
	end
	qa.Parent = localPlayer:WaitForChild("PlayerScripts")
end

-- Kill switch (2026-12-04 night, owner: "У МЕНЕ ПОЛАМАЛИСЬ УСІ ПЕТИ"): in the engine every animated pet's
-- parts collapsed onto the pivot's vertical axis (Studio: a Hootlet follower, all 31 parts at X = Z = 0,
-- while unanimated ice pets kept their shape). Cause: the PivotOffset feedback (PetAnim "Model pivot"),
-- fixed in write() (PetAnim.bodyOffset, 5309979). Studio gate 12 (2026-12-05): 8 pets, shape within 0.002
-- of rest, follower GetPivot drift 0 over 5 s, walking intact, so it is on again. With it off no pet gets
-- the "PetAnim" attribute and FollowerController keeps its own hop.
PetAnimController.ENABLED = true
-- Studio checks only: Workspace attribute PetAnimTest = true (set in Edit before Play) turns it on for
-- that session (tools/studio/pet-anim-verify.luau). Ignored outside Studio.
PetAnimController.TEST_ATTRIBUTE = "PetAnimTest"

function PetAnimController.init() end

function PetAnimController.start(_snapshot: { [string]: any })
	local test = RunService:IsStudio() and Workspace:GetAttribute(PetAnimController.TEST_ATTRIBUTE) == true
	if not PetAnimController.ENABLED and not test then
		return
	end
	startedAt = clock
	watchFolder("Followers", "follower")
	watchFolder("Exhibits", "exhibit")
	watchFolder("Runners", "runner")
	watchGui(localPlayer:WaitForChild("PlayerGui"))
	RunService.RenderStepped:Connect(step)
	qaHook()
end

return PetAnimController
