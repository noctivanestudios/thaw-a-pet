--!nocheck
-- Run from the repo root with lune run tools/sim/companion_lifecycle.luau
-- Isolated service doubles only. No real Players, storage, remotes or Studio. Exercise the
-- unmodified registry, follower, sculpture and effects with the active Ice and Catch paths.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local env = require("./lune_env")
require("./world_env").install(env)
local g = table.clone(env.globals)
local ws = g.workspace or env.services.Workspace
local shared = env.game:GetService("ReplicatedStorage").Shared

local function signal()
	local s = { slots = {} }
	function s:Connect(fn)
		self.slots[fn] = true
		return {
			Disconnect = function()
				self.slots[fn] = nil
			end,
		}
	end
	function s:Fire(...)
		for cb in self.slots do
			cb(...)
		end
	end
	return s
end

local players = g.Instance.new("Players")
local roster = {}
rawset(players, "PlayerAdded", signal())
rawset(players, "PlayerRemoving", signal())
rawset(players, "GetPlayers", function()
	return roster
end)
local heartbeat, preSimulation = signal(), signal()
local added, removed = signal(), signal()
local collection = table.clone(env.services.CollectionService)
function collection:GetInstanceAddedSignal(tag)
	assert(tag == "JointMotion", "unexpected tag")
	return added
end
function collection:GetInstanceRemovedSignal(tag)
	assert(tag == "JointMotion", "unexpected tag")
	return removed
end
local now = 0
rawset(ws, "GetServerTimeNow", function()
	return now
end)
rawset(ws, "CurrentCamera", { CFrame = roblox.CFrame.new(100, 12, 40) })
local serial, dirty, sent = 0, 0, 0
local services = {
	Players = players,
	RunService = { Heartbeat = heartbeat, PreSimulation = preSimulation },
	CollectionService = collection,
	Workspace = ws,
	HttpService = {
		GenerateGUID = function()
			serial += 1
			return string.format("00000000-0000-0000-0000-%012d", serial)
		end,
	},
}
g.game = {
	GetService = function(_, name)
		return assert(services[name], name)
	end,
}
for _, name in { "Vector3", "Color3", "CFrame", "Enum" } do
	g[name] = roblox[name]
end
local instances = g.Instance
g.Instance = {
	new = function(class)
		if class == "BindableEvent" then
			local changed = signal()
			return {
				Event = changed,
				Fire = function()
					changed:Fire()
				end,
			}
		end
		local item = instances.new(class)
		if class == "Model" then
			-- world_env defaults to the bounding-box centre and does not
			-- simulate welds. Use the real primary pivot before the first
			-- heartbeat so the anchor starts at its authored joint origin.
			local fallback = item.GetPivot
			rawset(item, "GetPivot", function(model)
				local root = model.PrimaryPart
				return if root then root.CFrame else fallback(model)
			end)
		end
		return item
	end,
}

local function child(parent, class, name)
	local obj = g.Instance.new(class)
	obj.Name = name
	obj.Parent = parent
	return obj
end

local roles = {}
local function spawnPlayer(id, role)
	local player = child(players, "Player", "P" .. id)
	player.UserId = id
	roles[id] = role
	local gui = child(player, "PlayerGui", "PlayerGui")
	rawset(gui, "ChildRemoved", signal())
	rawset(gui, "ChildAdded", signal())
	local character = child(ws, "Model", "Character" .. id)
	child(character, "Humanoid", "Humanoid").Health = 100
	child(character, "Part", "HumanoidRootPart").CFrame = roblox.CFrame.new(id * 100, 4, 0)
	player.Character = character
	rawset(player, "CharacterAdded", signal())
	rawset(player, "ChildAdded", signal())
	table.insert(roster, player)
	return player
end
local owner = spawnPlayer(1, "Owner")
local admin = spawnPlayer(2, "Admin")
local guest = spawnPlayer(3, nil)
local provider, changed
local disabled = false
local systems = {
	Sync = {
		markAllDirty = function()
			dirty += 1
		end,
		addProvider = function(fn)
			provider = fn
		end,
	},
	KillSwitch = {
		isOn = function()
			return disabled
		end,
		onChanged = function(fn)
			changed = fn
		end,
	},
	StaffAccess = {
		role = function(uid)
			return roles[uid]
		end,
	},
	Parent = { Data = {}, Art = {} },
}
g.require = function(module)
	return assert(module, "unexpected dependency")
end
local function loadModule(path, folder)
	local scope = table.clone(g)
	scope.script = { Parent = folder }
	return luau.load(fs.readFile("src/server/" .. path .. ".luau"), { environment = scope, debugName = path })()
end
local effects = loadModule("Data/CompanionEffects", systems.Parent.Data)
systems.Parent.Data.CompanionEffects = effects
systems.Parent.Art.HeartwoodAvatar = loadModule("Art/HeartwoodAvatar", systems.Parent.Art)
local follower = loadModule("Systems/AvatarFollower", systems)
systems.AvatarFollower = follower
local private = loadModule("Systems/PrivateCompanions", systems)

-- Exercise the actual local rate hooks without invoking either system's live startup.
-- Copy each top-level function through its unindented end, preserving all dependencies below.
local function body(file, signature)
	local source = fs.readFile("src/server/Systems/" .. file .. ".luau")
	local first, last = string.find(source, signature, 1, true)
	assert(first, signature)
	local finish = assert(string.find(source, "\nend", last, true), signature)
	return string.sub(source, first, finish + 3)
end
local function constant(value)
	return function()
		return value
	end
end
local ice = {
	needFor = constant(15),
	widthFor = constant(1),
	assistFor = constant(env.require(shared.Logic.ThawAssist).player(nil)),
}
local modifiers = { bonus = {}, live = {} }
local blocks, cursors = {}, {}
local bindings = {
	Ice = ice,
	Players = players,
	blocks = blocks,
	Effects = effects,
	EventIceLogic = env.require(shared.Logic.EventIceLogic),
	TraceLogic = env.require(shared.Logic.TraceLogic),
	Weather = { effects = constant({ thawSpeed = 1 }) },
	Perks = { get = constant(modifiers) },
	Vents = {
		flags = function(flags)
			return flags
		end,
	},
	Economy = env.require(shared.Config.Economy),
	EconomyLogic = env.require(shared.Logic.EconomyLogic),
	IceLogic = env.require(shared.Logic.IceLogic),
	Heat = { of = constant(15) },
	PlayerData = { get = constant({ heater = 1 }) },
	sendSync = function()
		sent += 1
	end,
	StatLogic = env.require(shared.Logic.StatLogic),
	CatchLogic = env.require(shared.Logic.CatchLogic),
	Biomes = env.require(shared.Config.Biomes),
	Bonuses = { netRadius = constant(7) },
}
local function hook(code)
	return luau.load(code, { environment = bindings, debugName = "active rates" })()
end
local refresh = hook(table.concat({
	body("Ice", "function Ice.speedFor"),
	body("Ice", "function Ice.thawFor"),
	body("Ice", "local function refreshPace"),
	"return refreshPace",
}, "\n"))
local refreshRing = hook(body("Catch", "local function refreshRing") .. "\nreturn refreshRing")
effects.onChanged(refresh)
local function cursor(need)
	local c = {
		melt = {
			base = need,
			need = need,
			held = true,
			heldLayer = 1,
			layers = { { { pend = { need * 0.37, 0 } } } },
			mode = "normal",
			speed = 1,
		},
		thaw = { need = need, melt = 1 / need },
		face = 1,
	}
	table.insert(cursors, { cursor = c, original = need })
	return c
end
local normal = {
	kind = "biome",
	part = { Size = roblox.Vector3.new(6, 6, 6) },
	seed = 17,
	roll = { rarity = "common" },
	cls = "small",
	biome = "birch",
	thawFactor = 1,
	helpers = {},
}
local base = ice.thawFor(admin, normal, 1).need
assert(base > 0 and base < math.huge, "Birch sample must be traceable")
for key, val in cursor(base) do
	normal[key] = val
end
normal.reservedBy = admin
normal.helpers[guest] = cursor(base)
table.insert(blocks, normal)
for _, kind in { "core", "great" } do
	table.insert(
		blocks,
		{ kind = kind, thaw = { need = 0.25, melt = 4 }, helpers = { [admin] = cursor(0.25), [guest] = cursor(0.25) } }
	)
end
local runner = {
	owner = guest,
	part = child(ws, "Part", "Runner"),
	world = { reach = 7 },
	biome = "birch",
	prize = { roll = { rarity = "common" } },
	archetype = "runner",
	ring = 0.39,
	inRangeFor = 0.27,
}
local profile = { boots = 1, net = 1 }
refreshRing(runner, profile)
local rate, drain = runner.rate, runner.drain
local function near(a, b)
	assert(math.abs(a - b) < 1e-6, tostring(a) .. " vs " .. tostring(b))
end
-- The offline world tracks tags, but does not synthesize streaming signals
-- or simulate physics. Load the real client after the first summon, drive
-- its signals explicitly, and check transforms on the unmodified rig.
local streamed, loaded
local function step()
	now += 1 / 60
	preSimulation:Fire(1 / 60)
end
local testedPath = false
local function checkPath(root, motor)
	local characterRoot = owner.Character:FindFirstChild("HumanoidRootPart")
	local start = characterRoot.CFrame
	local function frame()
		heartbeat:Fire(1 / 60)
		step()
		local visible = root.CFrame * motor.C0 * motor.Transform * motor.C0:Inverse()
		return (visible.Position - characterRoot.Position) * g.Vector3.new(1, 0, 1)
	end
	for _, duration in { 1, 5, 15 } do
		local from = characterRoot.CFrame
		local nearest = math.huge
		for i = 1, 100 do
			characterRoot.CFrame = from * g.CFrame.Angles(0, math.pi * math.min(1, i / duration), 0)
			nearest = math.min(nearest, frame().Magnitude)
		end
		assert(nearest > 14, `{duration} frame turn crosses owner at {nearest} studs`)
		assert(root.CFrame.LookVector:Dot(characterRoot.CFrame.LookVector) > 0.999, "did not finish turning")
	end
	-- Put a wall on the target side. Even mid-turn the ray must use the
	-- actual bearing, and the shortened radius should raise the skirt.
	local wall = child(ws, "Part", "Wall")
	wall.Anchored = true
	wall.CanCollide = true
	wall.CanQuery = true
	wall.CFrame = start * g.CFrame.new(6, 0, 0)
	wall.Size = g.Vector3.new(1, 30, 70)
	characterRoot.CFrame = start
	for _ = 1, 90 do
		frame()
		assert(root.Position.X - start.X < 5.5, "orbit crossed wall")
	end
	assert(root.Position.Y > start.Y + 5, "missing obstruction lift")
	wall:Destroy()
	for _ = 1, 100 do
		frame()
	end
	assert((frame() - g.Vector3.new(12, 0, 14)).Magnitude < 0.3, "orbit failed to recover")
end
-- Only the live core gets the soft light. The private viewport must
-- still show a complete white sun when particles are not available.
local liveGlow
local function checkHalo(model, live)
	local spheres = {}
	local attachment, glow
	assert(#model:GetChildren() == 155, "unexpected sculpture part count")
	assert(#model:GetDescendants() == (if live then 155 + 154 + 2 else 155), "unexpected rig or effect count")
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") and item.Shape == g.Enum.PartType.Ball then
			assert(item.Material == g.Enum.Material.Neon and not item.CastShadow, "unlit halo")
			near(item.Size.X, item.Size.Y)
			near(item.Size.X, item.Size.Z)
			table.insert(spheres, item)
		elseif item:IsA("Attachment") then
			assert(not attachment and live, "unexpected halo mount")
			attachment = item
		elseif item:IsA("ParticleEmitter") then
			assert(not glow and live, "unexpected halo particles")
			glow = item
		end
	end
	assert(#spheres == 3, "missing halo layers")
	table.sort(spheres, function(a, b)
		return a.Size.X < b.Size.X
	end)
	local core = spheres[1]
	assert(
		core.Transparency == 0 and core.Color.R > 0.99 and core.Color.G > 0.95 and core.Color.B > 0.85,
		"dim sun core"
	)
	for i = 2, 3 do
		local shell = spheres[i]
		assert(
			shell.Size.X > spheres[i - 1].Size.X and shell.Transparency > 0 and shell.Transparency < 1,
			"invalid halo rim"
		)
		assert((shell.Position - core.Position).Magnitude < 0.001, "offset halo rim")
	end
	if live then
		assert(attachment and attachment.Parent == core and glow and glow.Parent == attachment, "detached glow")
		assert(
			glow.Texture == "rbxasset://textures/glow.png" and glow.Rate > 0 and glow.Enabled ~= false,
			"missing light"
		)
		assert(
			(attachment.Position or g.Vector3.zero) == g.Vector3.zero and (glow.ZOffset or 0) == 0,
			"offset halo source"
		)
		assert(glow.LockedToPart and glow.Speed.Min == 0 and glow.Speed.Max == 0, "detached halo drift")
		assert(glow.LightInfluence == 0 and glow.LightEmission == 1 and glow.Brightness > 0, "dark glow")
		assert(glow.Lifetime.Min * glow.Rate >= 2 and glow.Lifetime.Max * glow.Rate <= 4, "halo particle budget")
		assert(glow.Size.Keypoints[1].Value > spheres[3].Size.X, "glow hidden in the core")
		liveGlow = glow
	end
	return attachment
end

local function checkRig(model)
	local mount = checkHalo(model, true)
	local root = model.PrimaryPart
	assert(
		root and root.Anchored and model.ModelStreamingMode == g.Enum.ModelStreamingMode.Atomic,
		"missing atomic assembly"
	)
	local motors, welds, rootJoint = {}, 0, nil
	for _, p in model:GetChildren() do
		assert(p:IsA("BasePart") and not p.CanCollide and not p.CanQuery and not p.CanTouch, "physical follower")
		if p == root then
			continue
		end
		local joint
		for _, link in p:GetChildren() do
			if link ~= mount then
				assert(not joint, "duplicate link")
				joint = link
			end
		end
		assert(not p.Anchored and joint and joint.Part1 == p and joint.Part0.Parent == model, "unlinked follower part")
		if joint:IsA("Motor6D") then
			local a, b = joint.Part0.CFrame * joint.C0, p.CFrame * joint.C1
			assert((a.Position - b.Position).Magnitude < 0.001 and a.UpVector:Dot(b.UpVector) > 0.9999, "bad hinge")
			for _, attr in { "Cycle", "Sine", "Cosine", "Offset" } do
				assert(typeof(joint:GetAttribute(attr)) == "Vector3", "missing " .. attr)
			end
			if joint.Part0 == root then
				assert(not rootJoint, "multiple root joints")
				rootJoint = joint
			end
			table.insert(motors, joint)
		else
			assert(joint:IsA("WeldConstraint"), "unexpected link")
			welds += 1
		end
	end
	assert(rootJoint and #motors == 14 and welds + #motors == #model:GetChildren() - 1, "unexpected rig")
	step()
	local first = {}
	for _, joint in motors do
		first[joint] = joint.Transform
	end
	for _ = 1, 20 do
		step()
	end
	for _, joint in motors do
		assert(first[joint] and first[joint] ~= joint.Transform, "inactive joint curve")
		assert(joint == rootJoint or joint.Transform.Position.Magnitude < 0.001, "hinge translated")
	end
	if not testedPath then
		testedPath = true
		checkPath(root, rootJoint)
	end
	local at = root.CFrame
	root.CFrame = at * g.CFrame.new(4, 0, 0)
	step()
	assert(rootJoint.Transform.Position.X < -2 and rootJoint.Transform.RightVector.Y < 0, "no smoothing or bank")
	root.CFrame = at * g.CFrame.new(80, 0, 0)
	step()
	assert(math.abs(rootJoint.Transform.Position.X) < 0.1, "teleport lag")
	root.CFrame = at
	step()
	local camera = ws.CurrentCamera
	local saved = camera.CFrame
	root.CFrame = at * g.CFrame.new(27, 0, 0)
	step()
	assert(rootJoint.Transform.Position.X < -20, "sparse root correction not exercised")
	camera.CFrame = g.CFrame.new(0, 0, 900)
	for _ = 1, 120 do
		heartbeat:Fire(1 / 60)
		step()
	end
	assert(rootJoint.Transform == g.CFrame.identity, "culled rig kept a stale world offset")
	local frozen = rootJoint.Transform
	step()
	assert(rootJoint.Transform == frozen, "distant animation")
	camera.CFrame = saved
	step()
	assert(rootJoint.Transform ~= frozen, "did not resume")
end
local retry
local function checkRetry(model)
	local root = model.PrimaryPart
	local motor
	for _, item in model:GetDescendants() do
		if item:IsA("Motor6D") and item.Part0 ~= root then
			motor = item
			break
		end
	end
	local wave = motor:GetAttribute("Cycle")
	local function attempt()
		local callback = assert(retry, "missing retry")
		retry = nil
		callback()
		assert(not retry, "unbounded startup retries")
	end
	removed:Fire(model)
	model.PrimaryPart = nil
	added:Fire(model)
	assert(not next(preSimulation.slots), "bound without root")
	model.PrimaryPart = root
	attempt()
	assert(next(preSimulation.slots), "late root did not recover")
	removed:Fire(model)
	motor:SetAttribute("Cycle", nil)
	added:Fire(model)
	assert(not next(preSimulation.slots), "bound partial curves")
	motor:SetAttribute("Cycle", wave)
	attempt()
	assert(next(preSimulation.slots), "late curve did not recover")
	removed:Fire(model)
	model.PrimaryPart = nil
	added:Fire(model)
	attempt()
	assert(not next(preSimulation.slots), "bound incomplete model")
	model.PrimaryPart = root
end
local function stream(model)
	if model ~= streamed then
		if streamed then
			assert(liveGlow and not liveGlow.Parent, "lingering halo after store")
			liveGlow = nil
			step() -- destruction can precede the deferred removal signal
			assert(not next(preSimulation.slots), "orphaned animation after destroy")
			removed:Fire(streamed)
		end
		assert(not next(preSimulation.slots), "stale animation loop")
		streamed = model
		if model then
			if not loaded then
				local path = "src/client/Effects/JointMotion.client.luau"
				local scope = table.clone(g)
				scope.task = {
					delay = function(seconds, callback)
						assert(seconds > 0 and seconds < 1 and not retry, "unexpected retry")
						retry = callback
					end,
				}
				luau.load(fs.readFile(path), { environment = scope, debugName = path })()
				loaded = true
				assert(next(preSimulation.slots), "missed late join")
				checkRetry(model)
			else
				added:Fire(model)
			end
			removed:Fire(model)
			assert(not next(preSimulation.slots), "still animating after stream out")
			added:Fire(model)
			added:Fire(model)
			checkRig(model)
		end
	end
	local first = next(preSimulation.slots)
	assert(if model then first and not next(preSimulation.slots, first) else not first, "animation loop count")
end
local function verify(on)
	local factor = if on then 1.5 else 1
	assert(follower.active() == on, "active follower state")
	near(effects.get().thaw, factor)
	near(effects.get().fill, if on then 1.05 else 1)
	near(effects.get().drain, if on then 0.95 else 1)
	for _, player in roster do
		local state = {}
		provider(player, state)
		if on then
			near(state.serverEffect.pace, 1.5)
			assert(string.find(state.serverEffect.tip, "Catch boost +5%", 1, true), "missing HUD bonus")
		else
			assert(state.serverEffect == nil, "lingering HUD bonus")
		end
	end
	local tagged = collection:GetTagged("JointMotion")
	assert(#tagged == (if on then 1 else 0), "unexpected public rig")
	stream(tagged[1])
	local found = 0
	for _, model in ws:GetChildren() do
		if model.Name == "Model" then
			found += 1
			assert(#model:GetChildren() > 0, "empty follower")
		end
	end
	assert(found == (if on then 1 else 0), "unexpected world follower count")
	for _, sample in cursors do
		local m = sample.cursor.melt
		near(m.need, sample.original / factor)
		near(m.layers[1][1].pend[1] / m.need, 0.37)
	end
	assert(blocks[2].thaw.need == 0.25 and blocks[3].thaw.need == 0.25, "event reference changed")
	refreshRing(runner, profile)
	local zone = bindings.Biomes.get("birch")
	-- The bonus applies before CatchLogic's high-rate taper.
	near(
		runner.rate,
		if on then bindings.CatchLogic.fillRate("common", "runner", zone.rules.gear, 1, 1, zone.index, 1.05) else rate
	)
	near(runner.drain / drain, if on then 0.95 else 1)
	assert(runner.ring == 0.39 and runner.inRangeFor == 0.27, "reset active catch")
end
local function folder(player)
	return player:FindFirstChildOfClass("PlayerGui"):FindFirstChild("PrivateCards")
end
local function preview(card)
	checkHalo(card, false)
	assert(not card:HasTag("JointMotion"), "preview is tagged for animation")
	for _, part in card:GetDescendants() do
		assert(part:IsA("BasePart") and part.Anchored and not part:GetAttribute("Cycle"), "live rig in owner preview")
	end
end
local function toggle()
	local ok, why = private.toggle(owner, folder(owner):GetChildren()[1].Name)
	assert(ok, why)
	heartbeat:Fire(0.1)
end
private.start()
verify(false)
assert(not folder(admin) and not folder(guest), "preview visible to other players")
local card = folder(owner):GetChildren()[1]
preview(card)
assert(#card:GetChildren() > 0 and card:GetAttribute("Active") == false, "missing inactive model")
assert(card:GetAttribute("Detail") == "Server | Thaw x1.5", "short card caption")
toggle()
verify(true)
assert(card:GetAttribute("Active") == true, "card remained inactive")
-- Fire the GUI reset after CharacterAdded, as a late respawn clear would.
local gui = owner:FindFirstChildOfClass("PlayerGui")
local old = folder(owner)
owner.CharacterAdded:Fire(owner.Character)
old.Parent = nil
gui.ChildRemoved:Fire(old)
local nextCard = folder(owner):GetChildren()[1]
assert(
	card.Name ~= nextCard.Name and nextCard:GetAttribute("Active") == true,
	"card was not rebuilt with a fresh handle"
)
card = nextCard
preview(card)
verify(true)
toggle()
verify(false)
assert(card:GetAttribute("Active") == false, "failed to store")
local cycles = 3
for _ = 1, cycles do
	toggle()
	verify(true)
	preview(card)
	toggle()
	verify(false)
	assert(not next(heartbeat.slots), "stale follow heartbeat")
end
local health = owner.Character:FindFirstChildOfClass("Humanoid")
toggle()
verify(true)
health.Health = 0
heartbeat:Fire(0.1)
verify(false)
health.Health = 100
toggle()
verify(true)
disabled = true
changed("staffInGame")
heartbeat:Fire(0.1)
verify(false)
assert(not folder(owner), "preview remains when disabled")
disabled = false
changed("staffInGame")
assert(folder(owner), "missing recovered preview")
toggle()
verify(true)
players.PlayerRemoving:Fire(owner)
owner.Parent = nil
table.remove(roster, 1)
heartbeat:Fire(0.1)
verify(false)
assert(not folder(owner) and not next(heartbeat.slots) and not next(gui.ChildRemoved.slots), "leave cleanup")
local expectedRefreshes = 8 + 2 * cycles
assert(dirty == expectedRefreshes and sent == expectedRefreshes * #cursors, "unexpected effect refresh count")
print(
	"PASS private companion: static sun, live halo, streamed joints, repeated summon/store, respawn, death, disable, leave,",
	sent,
	"trace syncs, catch refresh"
)
