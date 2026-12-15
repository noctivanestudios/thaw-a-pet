--!strict
-- lune run tools/pet-audit/crowd_cost.luau [--distinct]
-- Offline work counts and Lune timings only. Real client controller,
-- PetLook scales, PetBuilder geometry and rigs. No rendering or physics.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local r = require("@lune/roblox")
local env = require("../sim/lune_env")
for _, k in
	{
		"Instance",
		"Enum",
		"ColorSequence",
		"ColorSequenceKeypoint",
		"NumberSequence",
		"NumberSequenceKeypoint",
		"NumberRange",
	}
do
	env.globals[k] = r[k]
end
local shared = env.game:GetService("ReplicatedStorage").Shared
local pets = env.require(shared.Config.Pets)
local builder = env.require(shared.PetBuilder)
local rest = env.require(shared.Logic.FollowRest)
local look = env.require(shared.Logic.PetLook)
local crowd = env.require(shared.Logic.CrowdBudget)
local cf = r.CFrame
local path = "src/client/Controllers/PetAnimController.luau"
local signal = {
	Connect = function()
		return {}
	end,
}
local distinct = table.find(require("@lune/process").args, "--distinct") ~= nil
local camera = { CFrame = cf.identity, ViewportSize = r.Vector2.new(1280, 720), FieldOfView = 70 }
local function run(low)
	math.randomseed(411)
	camera.CFrame = cf.identity
	local folders = { Followers = {}, Exhibits = {}, Runners = {} }
	local frameParts, batches, owners, writes = 0, 0, {}, {}
	local render
	env.services.Workspace = {
		CurrentCamera = camera,
		FindFirstChild = function(_, k)
			return {
				DescendantAdded = signal,
				GetDescendants = function()
					return folders[k]
				end,
			}
		end,
		BulkMoveTo = function(_, parts)
			frameParts += #parts
			batches += 1
			for _, p in parts do
				if owners[p] then
					writes[p] = (writes[p] or 0) + 1
				end
			end
		end,
	}
	env.services.CollectionService = {
		GetTagged = function()
			return {}
		end,
	}
	env.services.GuiService = { ReducedMotionEnabled = false }
	env.services.Players.LocalPlayer = {
		UserId = 1,
		WaitForChild = function()
			return { DescendantAdded = signal }
		end,
	}
	env.services.RunService.RenderStepped = {
		Connect = function(_, step)
			render = step
		end,
	}
	local count = 0
	local function make(folder, view, n, slot)
		-- Fixed species per slot in both configurations. Compress the visible
		-- working set into one frustum to exercise all 10 Hz and full-rate slots.
		local id = pets.list[if distinct then n else 1 + (n - 1) % 12 * 11].id
		local scale = look.scaleFor(view, id, 1, slot)
		local source = builder.build(id, "normal", { scale = scale })
		local body = assert(source:FindFirstChild("Body"))
		local h = source:GetAttribute("Height")
		local depth = if n <= 40 then 25 + n / 2 else 60 + n / 3
		local m = {
			PrimaryPart = body,
			Destroying = signal,
			AncestryChanged = signal,
			ChildRemoved = signal,
			GetFullName = function()
				return view .. n
			end,
			GetAttribute = function(_, key)
				return source:GetAttribute(key)
			end,
			SetAttribute = function(_, key, value)
				source:SetAttribute(key, value)
			end,
			GetChildren = function()
				return source:GetChildren()
			end,
			pivot = cf.new(n % 7 - 3, -h / 2, -depth),
			GetPivot = function(self)
				return self.pivot
			end,
			GetScale = function()
				return 1
			end,
			IsA = function(_, k)
				return k == "Model"
			end,
		}
		owners[body] = m
		count += 1
		table.insert(folder, m)
	end
	for i = 1, 80 do
		local lod = if i <= 5 then "full" else crowd.followerLod(i - 5, low)
		if lod == "full" then
			make(folders.Followers, "follower", i)
		elseif lod == "sil" then
			table.insert(folders.Followers, {
				IsA = function(_, k)
					return k == "Model"
				end,
				GetAttribute = function(_, key)
					return if key == "Silhouette" then true else "test"
				end,
			})
		end
	end
	for i = 1, 84 do
		make(folders.Exhibits, "exhibit", 25 + i, (i - 1) % 14 + 1)
	end
	for i = 1, 16 do
		make(folders.Runners, "runner", 109 + i)
	end
	assert(#folders.Followers == 50 and count == (if low then 115 else 125), "wrong drawn fixture")
	local peers = {
		FollowerController = {
			companion = function()
				return rest.new(0.33)
			end,
		},
		SettingsController = {
			shown = function(key)
				return key == "lowFx" and low
			end,
		},
		CatchController = {},
	}
	local controller = luau.load(fs.readFile(path), {
		debugName = path,
		environment = {
			require = function(m)
				return if m._file then env.require(m) else m
			end,
			game = env.game,
			script = { Parent = peers },
			CFrame = cf,
			Vector3 = r.Vector3,
			Enum = r.Enum,
			debug = { profilebegin = function() end, profileend = function() end },
			os = os,
			warn = error,
		},
	})()
	controller.start({})
	local warm = 0
	repeat
		render(1 / 30)
		warm += 1
		if warm % 500 == 0 then
			print(warm, controller.budget().families.pending, "pending")
		end
		assert(warm <= 10000, "rig preparation stalled")
	until not controller.budget().families.pending
	for _ = 1, 30 do
		render(1 / 30)
	end
	local setup = controller.budget()
	print(
		string.format(
			"low=%s %d rigs across %d pets ready in %d callbacks (%.1f ms cumulative)",
			tostring(low),
			setup.rigs,
			setup.pets,
			warm,
			setup.rigMs
		)
	)
	assert(setup.pets == count and setup.low == low, "wrong active models or mode")
	for _, hidden in { false, true } do
		camera.CFrame = if hidden then cf.Angles(0, math.pi, 0) else cf.identity
		batches = 0
		table.clear(writes)
		local peak, total = 0, 0
		for _ = 1, 300 do
			frameParts = 0
			render(1 / 30)
			peak = math.max(peak, frameParts)
			total += frameParts
		end
		local b = controller.budget()
		local full, slow, fullParts = 0, 0, 0
		for p, m in owners do
			local w = writes[p] or 0
			local expected = if w == 300 then 2 elseif w == 100 then 1 else 0
			assert(controller.tier(m) == expected, `tier accessor disagrees with {w} writes`)
			if w == 300 then
				full += 1
				for _, part in m:GetChildren() do
					if part:IsA("BasePart") then
						fullParts += 1
					end
				end
			elseif w == 100 then
				slow += 1
			else
				assert(hidden and w == 0, `unexpected {w} updates for {m:GetFullName()}`)
			end
		end
		print(
			string.format(
				"hidden=%s full=%d (%d parts) slow=%d batches=%d total=%d peak=%d ms median=%.3f p95=%.3f",
				tostring(hidden),
				full,
				fullParts,
				slow,
				batches,
				total,
				peak,
				b.medianMs,
				b.p95Ms
			)
		)
		assert(b.frames == 300 and b.full == full and b.slow == slow, "reported tiers differ from writes")
		assert(full <= 24 and fullParts <= 960, "full animation cap")
		if hidden then
			assert(batches == 0 and total == 0, "offscreen writes")
		else
			assert(batches == 300 and full + slow == count and full > 0, "visible model skipped")
		end
	end
end
run(false)
run(true)
