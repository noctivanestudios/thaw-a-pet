--!nocheck
-- Offline controller regression. Run with lune run tools/sim/capacity_check.luau
-- The in-memory test exposes local entry points. No Studio, real parts, raycasts or rendering.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local r = require("@lune/roblox")
local env = require("./lune_env")
local V, CF = r.Vector3, r.CFrame
local rs = env.game:GetService("ReplicatedStorage")
local formation = env.require(rs.Shared.Logic.FollowFormation)
local exhibit = env.require(rs.Shared.Logic.ExhibitLogic)
local function noop() end
local function yes()
	return true
end
local function model()
	local m = {
		PrimaryPart = { IsA = yes, Size = V.one },
		pose = CF.new(),
		GetDescendants = function()
			return {}
		end,
		GetChildren = function()
			return {}
		end,
		GetAttribute = noop,
		SetAttribute = noop,
		GetScale = function()
			return 1
		end,
		GetBoundingBox = function()
			return CF.new(), V.one
		end,
	}
	function m:GetPivot()
		return self.pose
	end
	function m:PivotTo(cf)
		self.pose = cf
	end
	function m:Destroy()
		self.Parent = nil
	end
	return m
end
local function fixture(low)
	local camera = { CFrame = CF.new() }
	local emitters = {}
	local function instance(class)
		local obj = { Destroy = noop }
		if class == "ParticleEmitter" then
			function obj:Clear()
				self.cleared = true
			end
			table.insert(emitters, obj)
		end
		return obj
	end
	local services = {
		Players = { LocalPlayer = {} },
		Workspace = { CurrentCamera = camera },
		ReplicatedStorage = rs,
	}
	local settings = {
		shown = function(key)
			return key == "lowFx" and low
		end,
	}
	local parent = {
		Parent = {
			Effects = {},
			UI = {
				FocusClear = {
					forceHide = noop,
					state = function()
						return false, 0
					end,
					FADE = 1,
				},
			},
		},
		SettingsController = settings,
		CatchController = { myRunner = noop },
	}
	local stubs = {
		[rs.Shared.PetDisplay] = { model = model },
		[rs.Shared.Silhouette] = { build = model },
		[rs.Shared.Logic.PetLook] = { describe = yes },
		[rs.Shared.Theme] = {},
	}
	local function load(name, expose)
		local path = "src/client/Controllers/" .. name .. ".luau"
		local src = fs.readFile(path)
		if expose then
			local n
			src, n = src:gsub("return FollowerController%s*$", expose)
			assert(n == 1, "controller entry point changed")
		end
		return luau.load(src, {
			debugName = path,
			environment = {
				game = {
					GetService = function(_, k)
						return services[k] or {}
					end,
				},
				script = { Parent = parent },
				require = function(m)
					if m and m._file then
						return stubs[m] or env.require(m)
					end
					return m or {}
				end,
				Vector3 = V,
				CFrame = CF,
				Vector2 = r.Vector2,
				Enum = r.Enum,
				Color3 = r.Color3,
				NumberRange = r.NumberRange,
				ColorSequence = r.ColorSequence,
				NumberSequence = r.NumberSequence,
				NumberSequenceKeypoint = r.NumberSequenceKeypoint,
				RaycastParams = {
					new = function()
						return {}
					end,
				},
				Instance = { new = instance },
			},
		})()
	end
	local glints = load("GlintController")
	parent.GlintController = glints
	local api = load(
		"FollowerController",
		[[
		folder = {}
		addTag = function() end
		groundUnder = function() return 0 end
		ownerGround = function() return 0 end
		return {newView=newView, rebuild=rebuild, views=views, step=step, budget=FollowerController.budget, unwatch=unwatch}
	]]
	)
	local function add(id, x)
		local root = { Position = V.new(x, 3, 0), Size = V.new(2, 2, 1), IsA = yes }
		local player = if id == 0 then services.Players.LocalPlayer else {}
		player.UserId = id
		player.Character = {
			FindFirstChild = function()
				return root
			end,
			FindFirstChildOfClass = function()
				return { HipHeight = 2, MoveDirection = V.zero }
			end,
		}
		local entries = {}
		for i = 1, 5 do
			local desc = exhibit.descriptor({ sp = "moss_bun", va = "normal", stars = 1, sz = 1, sk = 8 + i % 2 })
			table.insert(entries, { key = id * 10 + i, desc = desc })
		end
		player.Followers = formation.encode(entries)
		function player:GetAttribute(key)
			return self[key]
		end
		local view = api.newView(player, nil, tostring(id))
		api.views[player] = view
		api.rebuild(view)
		return player
	end
	api.setLow = function(on)
		low = on
	end
	return api, add, camera, glints, emitters
end

local failures = 0
for _, low in { false, true } do
	for _, move in { false, true } do
		local api, add, camera, glints, emitters = fixture(low)
		local players = {}
		add(0, 2)
		for id = 1, 9 do
			players[id] = add(id, id * 4)
		end
		if move then
			for id = 10, 15 do
				add(id, 130)
			end
		end
		local function frame(dt, stage)
			api.step(dt)
			local b = api.budget()
			assert(b.own == 5, "local pets were culled")
			local count = glints.update(camera.CFrame.Position, low)
			local total = b.full + b.sil
			print(
				`{if move then "camera" else "equip"} low={low} {stage} full={b.full} sil={b.sil} total={total} glints={count}`
			)
			assert(count == (if low then 0 else 20), "wrong glint count")
			if total > 45 or b.full > (if low then 10 else 20) then
				failures += 1
			end
			if stage == "baseline" or stage == "reranked" or stage == "refilled" then
				assert(total == 45 and b.full == (if low then 10 else 20), "rank did not fill budget")
			end
		end
		frame(0.11, "baseline")
		if move then
			camera.CFrame = CF.new(25, 0, 0)
		else
			for id = 10, 15 do
				add(id, id * 3)
			end
		end
		frame(0.11, "transition")
		frame(0.15, "reranked")
		assert(glints.update(V.zero, true) == 0)
		for _, e in emitters do
			assert(not e.Enabled and e.cleared, "stale emitted glints")
		end
		api.setLow(not low)
		api.step(1 / 60)
		local switched = api.budget()
		assert(switched.own == 5 and switched.full + switched.sil <= 45)
		if switched.full > (if low then 20 else 10) then
			print("Low enabled between rankings, full=" .. switched.full)
			failures += 1
		end
		api.setLow(low)
		-- The 30 previously hidden followers now all have a place.
		for id = 1, 6 do
			api.unwatch(players[id])
		end
		frame(0.26, "refilled")
	end
end
assert(failures == 0, `{failures} frames exceeded the follower budget`)

-- Exercise the unlock -> Perks.get -> active slots -> replicated grade path.
-- Supply profiles directly. No ownership lookups or external services.
local server = env.game:GetService("ServerScriptService").Server
local profiles = {}
local function serverModule(name)
	local path = "src/server/Systems/" .. name .. ".luau"
	return luau.load(fs.readFile(path), {
		debugName = path,
		environment = {
			script = server.Systems[name],
			game = {
				GetService = function(_, k)
					return if k == "ReplicatedStorage" then rs else {}
				end,
			},
			require = function(m)
				if m == server.Data.PlayerData then
					return {
						get = function(p)
							return profiles[p]
						end,
					}
				end
				if m == server.Net.Guard or m == server.Systems.Sync then
					return {}
				end
				return env.require(m)
			end,
		},
	})()
end
local perks = serverModule("Perks")
local settings = serverModule("Settings")
local vouchers = env.require(rs.Shared.Logic.VoucherLogic)
local economy = env.require(rs.Shared.Logic.EconomyLogic)
local hub = env.require(rs.Shared.HubLayout)
local budget = env.require(rs.Shared.Logic.CrowdBudget)
assert(hub.BASE_COUNT == 16 and budget.MAX_PLAYERS == 16 and economy.followMax() == 5)
local api, add, camera, glints, emitters = fixture(false)
camera.CFrame = CF.new(70, 6, 110)
local owners, pens, shows = {}, {}, {}
for id = 0, 15 do
	local profile = { version = 7, boosts = { heatUntil = 0, incomeUntil = 0 }, settings = {}, sec = { items = {} } }
	profiles[id] = profile
	vouchers.sanitize(profile, 100)
	local function slots(bought)
		return economy.slotCount(bought, perks.get(id))
	end
	assert(slots(0) == 4 and slots(6) == 10)
	local first = if id % 2 == 0 then "vip" else "exhibitPlus"
	local second = if first == "vip" then "exhibitPlus" else "vip"
	for _, key in { first, second } do
		assert(vouchers.add(profile, key, "paid", 1))
		assert(not perks.owns(id, key), "an unused voucher activated a benefit")
		assert(vouchers.use(profile, key, { now = 100 }))
		assert(perks.owns(id, key))
		if key == first then
			assert(slots(6) == (if first == "vip" then 11 else 13))
		end
	end
	assert(slots(0) == 8 and slots(6) == 14)
	local index = assert(exhibit.claimBase(owners, id, 16, hub.CLAIM_ORDER))
	local here = hub.base(index).cframe.Position - camera.CFrame.Position
	table.insert(pens, { key = index, dist = V.new(here.X, 0, here.Z).Magnitude, built = false })
	local show, pets = {}, {}
	for i = 1, 14 do
		local uid = `pet{id}_{i}`
		show[tostring(i)] = uid
		pets[uid] = { sp = "moss_bun", va = "normal", sz = 1, sk = 8 + i % 2 }
	end
	shows[index] = exhibit.decodeShow(exhibit.encodeShow(show, pets, slots(6)))
	add(id, 50 + id)
end
local models = {}
for index in budget.exhibitPens(pens) do
	for i, desc in shows[index] do
		local m = model()
		m.Parent = owners
		m:PivotTo(hub.base(index).pedestals[i])
		local sk = assert(exhibit.parseDescriptor(desc).sk)
		assert(sk == 8 + i % 2)
		glints.add(m, sk)
		table.insert(models, m)
	end
end
assert(#models == 84, "expected six complete exhibit pens")
assert(not settings.apply(profiles[0], "lowFx", 1))
for _, low in { false, true, false } do
	assert(settings.apply(profiles[0], "lowFx", low))
	api.setLow(profiles[0].settings.lowFx)
	api.step(0.26)
	local b = api.budget()
	assert(b.own == 5 and b.full + b.sil == 45 and b.full == (if low then 10 else 20))
	local count = glints.update(camera.CFrame.Position, b.low)
	local enabled = 0
	for _, e in emitters do
		if e.Enabled then
			enabled += 1
		else
			assert(e.cleared)
		end
	end
	print(
		`16 owners, {#models} exhibited pets, {b.full + b.sil} remote and {b.own} local followers, low={low}, glints={enabled}`
	)
	assert(count == enabled and count == (if low then 0 else 20))
end
