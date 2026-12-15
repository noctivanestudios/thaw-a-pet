--!strict
-- Offline controller probe. Use lune run tools/pet-audit/controller_distance.luau.
-- No rendering, Studio, profiler, engine timing or replication. Count actual
-- batched writes from the real controller against controlled model pivots.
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
local cf, vec = r.CFrame, r.Vector3
local shared = env.game:GetService("ReplicatedStorage").Shared
local builder = env.require(shared.PetBuilder)
local logic = env.require(shared.Logic.PetLogic)
local rig = env.require(shared.Logic.PetRig)
local scales, pivots = 0, 0
local rest = env.require(shared.Logic.FollowRest)
local signal = {
	Connect = function()
		return {}
	end,
}
local models, owners, writes, seen = {}, {}, {}, {}
local function make(id, roll, depth)
	local scale = logic.followScale(id, roll)
	local source = builder.build(id, "normal", { scale = scale })
	local body = source:FindFirstChild("Body")
	local h = source:GetAttribute("Height")
	local model = {
		PrimaryPart = body,
		Destroying = signal,
		AncestryChanged = signal,
		ChildRemoved = signal,
		h = h,
		scale = 1,
		pivot = cf.new(0, -h / 2, -depth),
		companion = rest.new(0.33),
		GetFullName = function()
			return id
		end,
		GetAttribute = function(_, k)
			return source:GetAttribute(k)
		end,
		SetAttribute = function(_, k, v)
			source:SetAttribute(k, v)
		end,
		GetChildren = function()
			return source:GetChildren()
		end,
		GetPivot = function(self)
			pivots += 1
			return self.pivot
		end,
		GetScale = function(self)
			scales += 1
			return self.scale
		end,
		IsA = function(_, c)
			return c == "Model"
		end,
	}
	owners[body] = model
	table.insert(models, model)
	return model
end
local large = make("manta_glider", 2.6, 35)
local d = rig.describe(large, 1)
for _ = 2, 24 do
	make("reedling", 1, 35)
end
for _ = 25, 124 do
	make("reedling", 1, 80)
end
local edge = make("reedling", 1, 120)
local camera = { CFrame = cf.identity, ViewportSize = r.Vector2.new(1280, 720), FieldOfView = 70 }
local folders = { Followers = {}, Exhibits = {}, Runners = {} }
for i, m in models do
	table.insert(if i <= 25 then folders.Followers elseif i <= 109 then folders.Exhibits else folders.Runners, m)
end
local world = {
	CurrentCamera = camera,
	FindFirstChild = function(_, name)
		return {
			DescendantAdded = signal,
			GetDescendants = function()
				return folders[name]
			end,
		}
	end,
	BulkMoveTo = function(_, parts)
		for _, p in parts do
			local m = owners[p]
			if m then
				writes[m] = (writes[m] or 0) + 1
			end
		end
	end,
}
local render
env.services.Workspace = world
env.services.CollectionService = {
	GetTagged = function()
		return {}
	end,
}
env.services.GuiService = { ReducedMotionEnabled = false }
env.services.Players.LocalPlayer = {
	UserId = 123,
	WaitForChild = function()
		return { DescendantAdded = signal }
	end,
}
env.services.RunService.RenderStepped = {
	Connect = function(_, step)
		render = step
	end,
}
local peers = {
	FollowerController = {
		companion = function(m)
			return m.companion
		end,
	},
	SettingsController = {
		shown = function()
			return false
		end,
	},
	CatchController = {},
}
local path = "src/client/Controllers/PetAnimController.luau"
local controller = luau.load(fs.readFile(path), {
	debugName = path,
	environment = {
		require = function(node)
			return if node._file then env.require(node) else node
		end,
		game = env.game,
		script = { Parent = peers },
		CFrame = cf,
		Vector3 = vec,
		Enum = r.Enum,
		debug = { profilebegin = function() end, profileend = function() end },
		-- All rigs complete synchronously. Wall-clock budgets require the real client.
		os = {
			clock = function()
				return 0
			end,
		},
	},
})()
controller.start({})
local function frames(n)
	table.clear(writes)
	for _ = 1, n do
		render(1 / 60)
	end
	return writes[large] or 0
end
frames(30)
local b = controller.budget()
assert(
	b.pets == 125 and b.full == 24 and b.slow == 101 and b.held == 0 and not b.families.pending,
	"wrong crowd or tiers"
)
scales, pivots = 0, 0
frames(60)
print("crowd calls over 60 frames", scales, "GetScale", pivots, "GetPivot")
for i, m in models do
	local n = writes[m] or 0
	assert(n == (if i <= 24 then 60 else 10), `model {i}: {n} writes`)
	assert(not seen[m], "duplicate fixture model")
	seen[m] = true
end
print("static crowd: 24 x 60 writes, 101 x 10 writes, including the 120-stud edge")
edge.pivot = cf.new(0, -edge.h / 2, -120.01)
frames(1)
assert(not writes[edge], "120.01 still animating")
camera.CFrame = cf.Angles(0, math.pi, 0)
frames(1)
assert(next(writes) == nil, "off-camera writes")
camera.CFrame = cf.identity
frames(30)
-- Cross 60 studs between periodic sorts. The current frame must use the
-- current distance, even if promotion to a vacant full slot is deferred.
large.pivot = cf.new(0, -large.h / 2, -61)
local crossings = frames(12)
local steady = frames(60)
print("61 studs: first 12 frames", crossings, "settled 60 frames", steady)
-- While invisible to this camera the owner stops. A huge follower grows to
-- its stationary scale. Keep the larger model stationary after re-entry.
large.pivot = cf.new(0, 0, 50)
assert(frames(30) == 0, "hidden model wrote a pose")
large.scale = logic.worldScale("manta_glider", 2.6) / logic.followScale("manta_glider", 2.6)
-- Yaw so the right side of the frustum lies on world X = 0. An actual
-- wing corner must cross this plane after growth, even though the old
-- bounding sphere is wholly to the right of it.
local width = logic.speciesFootprint("manta_glider") * logic.followScale("manta_glider", 2.6)
local x = width * (1 + large.scale) / 4
large.pivot = cf.new(x, -large.h / 2, -35)
camera.CFrame = cf.Angles(0, math.atan(1280 / 720 * math.tan(math.rad(35))), 0)
local margin, part = math.huge, ""
for _, p in d.parts do
	for _, corner in rig.corners(p.cf, p.size) do
		local px = x + corner.X * large.scale
		if px < margin then
			margin, part = px, p.name
		end
	end
end
assert(margin < 0 and x > width / 2 and large.pivot.Position.Magnitude < 60, "fixture does not cross boundary")
local resumed = frames(120)
print(
	"stationary scale",
	large.scale,
	"previous radius",
	width / 2,
	"center X",
	x,
	"part",
	part,
	"min X",
	margin,
	"writes over 2s",
	resumed
)
-- A shrinking follower leaves the frustum even before the next ranking.
env.services.GuiService.ReducedMotionEnabled = true
large.scale = 1
assert(frames(1) == 0, "stale full-size bounds after shrink")
large.pivot = cf.new(0, 0, -70)
camera.CFrame = cf.identity
frames(30)
assert(frames(60) == 10, "control did not resume")
assert(not writes[edge], "120.01 still animating at 10 Hz")
assert(resumed >= 100, "visible enlarged model stayed frozen across consecutive retier passes")
assert(crossings == 2 and steady == 10, "full-rate writes persisted beyond 60 studs")
