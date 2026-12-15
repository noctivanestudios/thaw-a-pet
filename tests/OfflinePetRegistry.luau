--!strict
-- Drive the real post-commit callback with no local players. The only way
-- to discover the original holder is the previous ledger, as on another server.
return function(t: any, fail: string?, mode: string?): any
	local ok, fs = pcall(function()
		return (require :: any)("@lune/fs")
	end)
	if not ok then
		t.skip("offline registry fault injection needs Lune")
	end
	local luau = (require :: any)("@lune/luau")
	local data = game:GetService("ServerScriptService").Server.Data
	local reg = require(data.PetReg) :: any
	local port = (require(data.StorePort) :: any).memory("registry-conflict")
	local events: any = { holders = {}, incidents = 0, reads = {}, calls = 0, audits = {}, delays = {}, warnings = {} }
	local pending: { () -> () } = {}
	local sameChain = mode == "ancestor"
	local later = sameChain or mode == "diverged"
	local latest = if later then "third" else "first"
	port.update("R_pet", function()
		return { h = if later then 2 else 1, tr = latest, st = "trade", at = 42 }
	end)
	local function read(id: string): any
		local reads = events.reads
		reads[id] = (reads[id] or 0) + 1
		local miss = id == fail and (reads[id] == 1 or mode == "outage")
		if miss and mode ~= "mismatch" then
			return nil
		end
		local before = if sameChain then "second" else "first"
		local from = if id == "third" then (if sameChain then 9 else 8) else 4
		local to = if id == "third" then 10 elseif id == "first" then 8 else 9
		local card: any = { id = "pet", pv = { o = "thaw", h = 0, t = 1 } }
		if id == "third" then
			card.pv.tr = { before }
			card.pv.h = 1
		end
		return {
			id = if miss then "unrelated" else id,
			state = "committed",
			a = { u = from, give = { card } },
			b = { u = if miss then 99 else to, give = {} },
		}
	end
	local deps: any = {
		PlayerData = { USE_MOCK = true, CHANNEL = "test", NAMES = { petReg = "test", admin = "test-audit" } },
		TradeStore = { read = read },
		PetReg = reg,
		StorePort = {
			memory = function()
				return port
			end,
		},
		AdminAudit = {
			append = function(_: any, row: any)
				table.insert(events.audits, row)
			end,
		},
	}
	local function enqueue(fn: any, ...: any)
		local args = table.pack(...)
		table.insert(pending, function()
			fn(table.unpack(args, 1, args.n))
		end)
	end
	local path = "src/server/Systems/PetRegistry.luau"
	local registry = luau.load(fs.readFile(path), {
		debugName = path,
		environment = {
			script = { Parent = { Parent = { Data = deps } } },
			game = {
				JobId = "offline",
				GetService = function()
					return {
						GetPlayers = function()
							return {}
						end,
					}
				end,
			},
			require = function(module: any)
				return assert(module, "missing registry dependency")
			end,
			warn = function(...: any)
				table.insert(events.warnings, table.concat({ ... }, " "))
			end,
			task = {
				defer = enqueue,
				delay = function(delay: number, fn: any, ...: any)
					table.insert(events.delays, delay)
					enqueue(fn, ...)
				end,
			},
		},
	})()
	local incident = reg.incidents(8)
	registry.onConflict(function(receiver: number, other: number?, uid: string, trade: string, audit: any)
		events.calls += 1
		if events.calls == 1 then
			events.initialOther = other
			events.initialDelays = #events.delays
		end
		if audit then
			audit("case-a")
		end
		local entry, fresh = incident(trade, uid, receiver, other)
		if fresh then
			events.incidents += 1
		end
		events.holders = entry.holders
		events.receiver = receiver
	end)
	registry.note({ id = "pet", pv = { o = "thaw", h = 1, t = 1, tr = { "second" } } }, "second", 41, "trade", 4, 9)
	t.expect(events.calls).toBe(0)
	local turns = 0
	while #pending > 0 do
		turns += 1
		assert(turns <= 24, "unbounded retry")
		local fn = table.remove(pending, 1) :: () -> ()
		fn()
	end
	t.expect(port.dump().R_pet.tr).toBe(latest)
	if mode ~= "outage" then
		t.expect(#events.warnings).toBe(0)
	end
	return events
end
