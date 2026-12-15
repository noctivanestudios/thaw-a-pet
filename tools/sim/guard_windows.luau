--!strict
-- Feed the capped simulation's bucketed wallet inflows through the live detector.
local env = require("./lune_env")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local guard = env.require(env.game:GetService("ServerScriptService").Server.Logic.EconomyGuardLogic)
local runs = serde.decode("json", fs.readFile(assert(process.args[1], "Expected path to --guard-windows output")))
local function check(row)
	local sum = 0
	for _, amount in row do
		sum += amount
	end
	return guard.check({ b0 = 0, bal = sum, inn = row, out = {} }, guard.window())
end
local seen = {}
for _, run in runs do
	assert(#run.windows == 840)
	local ctx = seen[run.name] or { count = 0, ratios = {} }
	seen[run.name] = ctx
	for minute, row in run.windows do
		local flags = check(row)
		assert(not next(flags), `{run.name} seed {run.seed} minute {minute} {serde.encode("json", flags)}`)
		for source, amount in row do
			local ratio = amount / guard.model.minute[source]
			assert(ratio < 1.5)
			ctx.ratios[source] = math.max(ctx.ratios[source] or 0, ratio)
		end
		ctx.count += 1
	end
end
for _, name in { "x24", "allPasses" } do
	local ctx = seen[name]
	for _, key in { "Catch", "Income", "Milestone" } do
		assert(ctx.ratios[key] > 0)
		local cap = guard.model.minute[key]
		assert(check({ [key] = cap * 2 })["econ.rate"] == key)
		assert(check({ [key] = cap * 3 })["econ.impossible"] == key)
	end
	print(name, ctx.count, "windows clean. Max ratios", serde.encode("json", ctx.ratios))
end
