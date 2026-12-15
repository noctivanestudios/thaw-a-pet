--!strict
-- Lune. Keep an emitted particle alive until Clear or Destroy to detect old
-- selections leaking into the next frame. Use the real controller and picker.
local env = require("./lune_env")
local rb = require("@lune/roblox")
local V = rb.Vector3
local particles = {}
env.globals.require = function(module)
	if module == "unused" then
		return {}
	end
	return env.require(module)
end
env.services.Workspace = {}
env.globals.Instance = {
	new = function(class)
		if class == "Attachment" then
			return {
				Destroy = function(self)
					self.removed = true
				end,
			}
		end
		assert(class == "ParticleEmitter")
		local pe = {
			Clear = function(self)
				self.alive = false
			end,
		}
		table.insert(particles, pe)
		return pe
	end,
}
for _, name in { "NumberSequence", "NumberSequenceKeypoint", "NumberRange", "ColorSequence" } do
	env.globals[name] = rb[name]
end
local controller = env.require({
	_file = "src/client/Controllers/GlintController.luau",
	Parent = { SettingsController = "unused", Parent = { UI = { SparkBadge = "unused" } } },
})
local models = {}
for i = 1, 40 do
	local pos = V.new(i, 0, 0)
	local m = {
		Parent = true,
		PrimaryPart = {
			IsA = function()
				return true
			end,
			Size = V.one,
		},
		GetPivot = function()
			return rb.CFrame.new(pos)
		end,
		GetBoundingBox = function()
			return rb.CFrame.new(pos), V.one
		end,
	}
	models[i] = m
	controller.add(m, 8)
end
local function check(x, low, expected)
	assert(controller.update(V.xAxis * x, low) == expected)
	local total = 0
	for _, emitter in particles do
		if emitter.Enabled then
			emitter.alive = true
		end
		if emitter.alive and not emitter.Parent.removed then
			total += 1
		end
	end
	assert(total == expected, `visible glints {total}, expected {expected}`)
end
check(0, false, 20)
for _, m in models do
	controller.add(m, 9)
end
check(0, false, 20)
assert(#particles == 20 and particles[1].Rate == 1.2)
for i = 1, 100 do
	check(if i % 2 == 0 then 0 else 41, false, 20)
end
check(0, true, 0)
check(0, false, 20)
for _, m in models do
	controller.add(m, 7)
end
check(0, false, 0)
assert(#particles == 40)
print("PASS | 40 models, re-registration, S to S+, 100 camera reversals, Low and downgrade")
