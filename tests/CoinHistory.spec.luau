--!strict
-- SAFE-08. Exercise the tracked Wallet, Journal and admin Reader across the
-- game and admin place boundary. Only use in-memory stores and a manual clock.
local Service = game:GetService("ServerScriptService")
local Server = Service.Server
local Data = Server.Data
local Systems = Server.Systems
local Store = require(Data.StorePort) :: any

local function noop() end
local function history(t: any): any
	local admin = (Service :: any):FindFirstChild("Admin")
	if not admin or type(script) ~= "table" then
		t.skip("requires offline Lune game and admin modules")
	end
	local fs = (require :: any)("@lune/fs")
	local luau = (require :: any)("@lune/luau")
	local f: any = {
		time = 86350,
		profile = { coins = 1000, stats = { coinsEarned = 0 } },
		player = { UserId = 1, Name = "fixture" },
		ch = { id = "dev", security = Store.memory("security"), journal = Store.memory("journal") },
		warnings = {},
		windows = {},
		budget = 100,
	}
	local function now(): number
		return f.time
	end
	local services: any = {
		Players = { PlayerRemoving = { Connect = noop } },
		ReplicatedStorage = game:GetService("ReplicatedStorage"),
		ServerScriptService = Service,
		HttpService = game:GetService("HttpService"),
		RunService = {
			IsStudio = function()
				return false
			end,
		},
		DataStoreService = {},
	}
	local ports: any = {
		[admin.Channels] = {},
		[Data.PlayerData] = {
			USE_MOCK = true,
			CHANNEL = "dev",
			NAMES = { security = "security" },
			onLoaded = function(fn: any)
				f.join = fn
			end,
			onReleasing = function(fn: any)
				f.leave = fn
			end,
			get = function(p: any)
				assert(p == f.player, "unexpected player")
				return f.profile
			end,
		},
		[Data.StorePort] = {
			memory = function(name: string)
				assert(name == "security", "unexpected store")
				return f.ch.security
			end,
		},
		[Systems.Sync] = { markDirty = noop },
		[Systems.QA] = { register = noop },
		[Systems.KillSwitch] = {
			withholds = function(source: string)
				return source == "Comet"
			end,
			tellWithheld = noop,
		},
		[Systems.EconomyGuard] = {
			join = noop,
			poll = noop,
			credit = noop,
			window = function(_: any, event: any)
				table.insert(f.windows, event)
			end,
		},
		[Server.Analytics] = { economy = noop },
	}
	local function loadModule(n: any, path: string)
		local env = {
			script = n,
			os = { time = now, clock = now },
			Random = Random,
			game = {
				JobId = "test",
				PlaceId = 1,
				BindToClose = noop,
				GetService = function(_: any, name: string)
					return assert(services[name], name)
				end,
			},
			warn = function(msg: string)
				table.insert(f.warnings, msg)
			end,
			task = {
				wait = coroutine.yield,
				spawn = function(fn: any, ...: any)
					local ok, why = coroutine.resume(coroutine.create(fn), ...)
					assert(ok, tostring(why))
				end,
			},
			require = function(node: any)
				return ports[node] or (require :: any)(node)
			end,
		}
		local module = luau.load(fs.readFile(path), { debugName = path, environment = env })()
		ports[n] = module
		return module
	end
	local journal = loadModule(Systems.Journal, "src/server/Systems/Journal.luau")
	journal.setPort(f.ch.journal)
	journal.env.budget = function()
		return f.budget, f.budget
	end
	journal.start()
	f.join(f.player, f.profile)
	f.journal = journal
	f.wallet = loadModule(Systems.Wallet, "src/server/Systems/Wallet.luau")
	local reader = loadModule(admin.Reader, "admin/server/Reader.luau")
	f.read = function(from: number?, to: number?)
		local result, why =
			reader.journal(f.ch, { userId = 1, kinds = { "coins", "coinBig" }, fresh = true, from = from, to = to })
		assert(result, why)
		return result
	end
	return f
end

return function(t: any)
	t.test("SAFE-08 legacy retry markers and recovery day retention survive encoding", function()
		local days = require(Data.EconomyDays) :: any
		local id = "claw-e4309b50-6301-4ca0-8ce6-6212fd210001"
		local debit = {}
		days.add(debit, { t = 100, d = { b0 = 100, bal = 0, out = { ["Admin:recovery"] = 100 } } })
		local raw = days.encode(days.merge(nil, 1, id, debit))
		-- A v2 writer that only knows the original fields drops the newer
		-- recovery index. Its ordinary retry ring still protects this debit.
		local older = Store.deepCopy(raw)
		older.claws = nil
		t.expect(table.find(older.ids, id) ~= nil).toBe(true)
		t.expect(days.merge(days.decode(older), 1, id, debit).days[1].out.Admin).toBe(100)
		for day = 1, 35 do
			local rows = {}
			days.add(rows, { t = 86400 * day, d = { b0 = day - 1, bal = day, inn = { Income = 1 } } })
			raw = days.encode(days.merge(days.decode(raw), 1, "daily-" .. day, rows))
			if day == 34 then
				t.expect(table.find(raw.ids, id)).toBe(nil)
				t.expect(days.merge(days.decode(raw), 1, id, debit).days[35].out.Admin).toBe(100)
			end
		end
		t.expect(#raw.days).toBe(35)
		t.expect((raw.claws or {})[id]).toBe(nil)
		t.expect(days.decode(raw).days[35].day).toBe(1)
	end)

	t.test(
		"SAFE-08 one active minute with income, receipt, achievement, withheld grant and 40% spend reaches Coins history",
		function()
			local f = history(t)
			local p, wallet = f.player, f.wallet
			t.expect(wallet.add(p, 100, "Income", "exhibit")).toBe(1100)
			t.expect(wallet.add(p, 200, "CoinPack", "small", "receipt7")).toBe(1300)
			t.expect(wallet.add(p, 200, "Milestone", "first")).toBe(1500)
			t.expect(wallet.add(p, 99, "Comet", "party")).toBe(1500)
			t.expect(wallet.spend(p, 600, "Zone", "coral")).toBe(true)
			t.expect(wallet.spend(p, 999, "Zone", "ice")).toBe(false)
			t.expect(f.profile.stats.coinsEarned).toBe(500)
			f.time = 86400
			f.budget = 0
			f.journal.tick()
			t.expect(#f.windows).toBe(1)
			t.expect(f.journal.flush(1, false)).toBe(false)
			t.expect(next(f.ch.journal.dump())).toBe(nil)
			t.expect(next(f.ch.security.dump())).toBe(nil)
			f.budget = 100
			t.expect(f.journal.flush(1, true)).toBe(true)
			local r = f.read()
			t.expect(#r.events).toBe(2)
			t.expect(r.daysUnavailable).toBe(false)
			t.expect(#r.days).toBe(1)
			local day = r.days[1]
			t.expect(day.day).toBe(0)
			t.expect(day.n).toBe(1)
			t.expect(day.drift).toBe(0)
			t.expect(day.b0).toBe(1000)
			t.expect(day.bal).toBe(900)
			t.expect(day.inn).toEqual({ Income = 100, CoinPack = 200, Milestone = 200 })
			t.expect(day.out).toEqual({ Zone = 600 })
			local i = if r.events[1].k == "coins" then 1 else 2
			local win, big = r.events[i], r.events[3 - i]
			t.expect(win.k).toBe("coins")
			t.expect(r.reconciled[tostring(i)]).toBe("reconciled")
			t.expect(win.d.inn).toEqual(day.inn)
			t.expect(win.d.out).toEqual({ ["Zone:coral"] = 600 })
			t.expect(win.d.wh).toEqual({ Comet = 99 })
			t.expect(win.d.refs).toEqual({ "CoinPack:receipt7", "Milestone:first" })
			t.expect(win.d.n).toBe(4)
			t.expect(win.d.b0).toBe(1000)
			t.expect(win.d.bal).toBe(900)
			t.expect(big.k).toBe("coinBig")
			t.expect(big.d.amount).toBe(600)
			t.expect(big.d.b0).toBe(1500)
			t.expect(big.d.bal).toBe(900)
			t.expect(f.warnings).toEqual({})
		end
	)

	t.test(
		"SAFE-08 a lost daily acknowledgement and a new UTC day leave each balance and drift exactly once",
		function()
			local f = history(t)
			local save, writes = f.ch.security.update, 0
			f.ch.security.update = function(key: string, transform: any, userId: number)
				assert(key == "E_1" and userId == 1, "unexpected ledger key or owner")
				assert(save(key, transform, userId), "test store unavailable")
				writes += 1
				return writes > 1 -- committed, first response lost
			end
			f.wallet.add(f.player, 10, "Income", "exhibit")
			f.leave(f.player, f.profile)
			t.expect(writes).toBe(1)
			t.expect(f.warnings).toEqual({ "[Journal] daily ledger delayed for 1" })
			f.time = 86405
			f.join(f.player, f.profile)
			f.wallet.add(f.player, 20, "Income", "exhibit")
			f.profile.coins += 250 -- a mutation outside Wallet, discovered on the release sample
			f.leave(f.player, f.profile)
			t.expect(writes).toBe(2)
			f.journal.tick()
			t.expect(writes).toBe(3)
			t.expect(#f.windows).toBe(2)
			t.expect(#f.warnings).toBe(1)
			local r = f.read()
			t.expect(#r.events).toBe(2)
			t.expect(#r.days).toBe(2)
			local today, yesterday = r.days[1], r.days[2]
			t.expect(yesterday.day).toBe(0)
			t.expect(yesterday.b0).toBe(1000)
			t.expect(yesterday.bal).toBe(1010)
			t.expect(yesterday.inn).toEqual({ Income = 10 })
			t.expect(yesterday.n).toBe(1)
			t.expect(yesterday.drift).toBe(0)
			t.expect(today.day).toBe(1)
			t.expect(today.b0).toBe(1010)
			t.expect(today.bal).toBe(1280)
			t.expect(today.inn).toEqual({ Income = 20 })
			t.expect(today.n).toBe(1)
			t.expect(today.drift).toBe(1)
			local current = f.read(86400)
			t.expect(current.days).toEqual({ today })
			t.expect(#current.events).toBe(1)
			t.expect(current.reconciled["1"]).toBe("drift 250")
			local previous = f.read(nil, 86399)
			t.expect(previous.days).toEqual({ yesterday })
			t.expect(#previous.events).toBe(1)
			t.expect(previous.reconciled["1"]).toBe("reconciled")
		end
	)

	t.test("SAFE-08 reader preserves windows when daily reads fail or the ledger belongs to another account", function()
		local f = history(t)
		f.wallet.add(f.player, 10, "Income", "exhibit")
		f.profile.stats.coinsEarned = 0
		f.leave(f.player, f.profile)
		local original = f.read()
		t.expect(original.reconciled["1"]).toBe("earned counter decreased")
		t.expect(original.days[1].drift).toBe(1)
		local function unavailable()
			local r = f.read()
			t.expect(r.daysUnavailable).toBe(true)
			t.expect(r.days).toBe(nil)
			t.expect(r.events).toEqual(original.events)
			t.expect(r.reconciled).toEqual(original.reconciled)
		end
		f.ch.security.failNext(1)
		unavailable()
		t.expect(f.read().days).toEqual(original.days)
		f.ch.security.update("E_1", function(old: any)
			old.u = 2
			return old
		end)
		unavailable()
		f.ch.security.update("E_1", function()
			return { v = 2, u = 1, days = { "broken" } }
		end)
		unavailable()
		t.expect(f.warnings).toEqual({})
	end)
end
