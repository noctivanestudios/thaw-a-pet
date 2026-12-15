--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Runs pure specs offline through the project's TestRunner in the Lune environment (lune_env).
-- Only specs whose modules are pure (Logic/Config, no Instances or services) can pass here; the
-- engine specs need Studio. From the repository root:
--
--   lune run tools/sim/run_specs.luau Catch.spec [Other.spec ...]
--   lune run tools/sim/run_specs.luau --dom PlacementLint.spec World.spec
--
-- `--dom` installs world_env.luau (an instance tree without the engine: no physics or Roblox's
-- Random, part-only raycasts), so specs that build and lint the world offline can run too.

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local env = require("./lune_env")

-- Lune's Roblox DOM for specs that build Instances (PetBuilder models, PetLook badges; CNT-02). It is
-- not the engine: derived properties (BasePart.Position), rendering and services are missing, so a
-- spec that needs them still belongs to Studio.
for _, k in
	{
		"Instance",
		"Enum",
		"ColorSequence",
		"ColorSequenceKeypoint",
		"NumberSequence",
		"NumberSequenceKeypoint",
		"NumberRange",
		"UDim",
		"UDim2",
		"Font",
		"Rect",
		"BrickColor",
	}
do
	env.globals[k] = roblox[k]
end

local names = {}
for _, a in process.args do
	if a == "--dom" then
		require("./world_env").install(env)
	else
		names[a] = true
	end
end
if next(names) == nil then
	names["Catch.spec"] = true
end

local Tests = env.game:GetService("ServerStorage").Tests
local TestRunner = env.require(Tests.TestRunner)
-- A typo must fail even when the other requested suites pass.
local selected = {}
for _, m in Tests:GetDescendants() do
	if names[m.Name] ~= nil and m:IsA("ModuleScript") and string.match(m.Name, "%.spec$") then
		table.insert(selected, m)
		names[m.Name] = false
	end
end
local missing = {}
for name, absent in names do
	if absent then
		table.insert(missing, name)
	end
end
if #missing > 0 then
	table.sort(missing)
	error("Unknown test suites: " .. table.concat(missing, ", "), 0)
end
-- TestRunner marks the running test on the root (a no-op offline).
local root = {
	SetAttribute = function() end,
	GetDescendants = function()
		return selected
	end,
}
-- TestRunner calls the global `require` on spec modules: route it through the virtual tree
local realRequire = require
getfenv(TestRunner.run).require = function(m)
	if type(m) == "table" then
		return env.require(m)
	end
	return realRequire(m)
end

local summary = TestRunner.run(root)
assert(#summary.results > 0, "No tests ran in the selected suites")
for _, r in summary.results do
	local tag = if not r.ok then "FAIL" elseif r.skipped then "SKIP" else "ok"
	print(`{tag}  {r.name}{if r.err then "  -- " .. r.err else ""}`)
end
print(`passed {summary.passed}, failed {summary.failed}, skipped {summary.skipped}`)
process.exit(if summary.failed == 0 then 0 else 1)
