--!strict
-- SAFE-05: offline adapters exercise AdminAgent, Vouchers and Wallet with real switch decisions.
-- Additional source scans check shape and order only (Codex S5-L1). See KillSwitchEngine.spec
-- for in-engine outcomes and the commit pause points.
-- Runs offline: lune run tools/sim/run_specs.luau --dom KillSwitchGates.spec

-- One gate: in `file`, the body of the function starting at `header` (up to the next top-level function)
-- refuses with switch `id` (`local paused = KillSwitch.refusal("<id>")`, then `return false, paused`).
-- `from` / `to` (optional) cut the body to one branch; `before` (optional) must come after the gate.
type Gate = { file: string, header: string, id: string, from: string?, to: string?, before: string? }

local GATES: { Gate } = {
	{
		file = "src/server/Systems/Trade.luau",
		header = "function Trade.invite(",
		id = "trade",
		before = "TradeLogic.checkInvite(",
	},
	{
		file = "src/server/Systems/Trade.luau",
		header = "function Trade.respond(",
		id = "trade",
		from = 'dropInvite(inv, "declined")', -- decline stays open; accept is gated
		before = "TradeLogic.checkAccept(",
	},
	{
		file = "src/server/Systems/Trade.luau",
		header = "function Trade.setOffer(",
		id = "trade",
		to = "if next(voucherOffer) ~= nil then",
		before = "TradeLogic.parseOffer(",
	},
	{
		file = "src/server/Systems/Trade.luau",
		header = "function Trade.setReady(",
		id = "trade",
		before = "TradeLogic.setReady(",
	},
	{
		file = "src/server/Systems/Trade.luau",
		header = "function Trade.confirm(",
		id = "trade",
		before = "TradeLogic.confirm(",
	},
	{
		file = "src/server/Systems/Pets.luau",
		header = "function Pets.handleAction(",
		id = "release",
		from = 'if action == "release" then',
		to = 'elseif action == "evolve" then',
		before = "Pets.release(",
	},
	{
		file = "src/server/Systems/Pets.luau",
		header = "function Pets.handleAction(",
		id = "evolve",
		from = 'elseif action == "evolve" then',
		to = 'elseif action == "lock" then',
		before = "Pets.evolve(",
	},
	{
		file = "src/server/Systems/PetNames.luau",
		header = "function PetNames.rename(",
		id = "rename",
		before = "PetNames.filter(",
	},
	{
		file = "src/server/Systems/Purchases.luau",
		header = "function Purchases.prompt(",
		id = "shop",
		before = "promptBackend.",
	},
	{
		file = "src/server/Systems/Vouchers.luau",
		header = "function Vouchers.use(",
		id = "voucherUse",
		before = "Logic.use(",
	},
	{
		file = "src/server/Systems/Trade.luau",
		header = "function Trade.setOffer(",
		id = "tradeVouchers",
		from = "if next(voucherOffer) ~= nil then",
		before = "TradeLogic.checkVouchers(",
	},
	{
		file = "src/server/Systems/VipDaily.luau",
		header = "function VipDaily.claim(",
		id = "vipDaily",
		to = "pcall(VipDaily.confirmOwned, player)",
		before = "claiming[player] = true",
	},
	{
		file = "src/server/Systems/VipDaily.luau",
		header = "function VipDaily.claim(",
		id = "vipDaily",
		from = "pcall(VipDaily.confirmOwned, player)",
		before = "Wallet.add(",
	},
}

local function plain(s: string, needle: string, init: number?): number?
	return (string.find(s, needle, init or 1, true))
end

-- The body of the top-level function that starts at `header`: up to the next line that starts a top-level
-- function or assignment of one.
local function body(src: string, header: string): string?
	local at = plain(src, header)
	if not at then
		return nil
	end
	local rest = string.sub(src, at + #header)
	local stop = #rest + 1
	for _, pattern in { "\nfunction ", "\nlocal function ", "\n[%w_]+ = function", "\nreturn " } do
		local i = string.find(rest, pattern)
		if i and i < stop then
			stop = i
		end
	end
	return string.sub(rest, 1, stop - 1)
end

return function(t: any)
	local fsOk, fs = pcall(function(): any
		return (require :: any)("@lune/fs")
	end)
	local function read(path: string): string
		if not fsOk then
			t.skip("offline checks require Lune")
		end
		local ok, src = pcall(fs.readFile, path)
		assert(ok, `cannot read {path} (run from the repository root)`)
		return src
	end

	-- Run the actual switch consumers with local ports. No production module or clock
	-- is reassigned. In Studio read() skips before the offline loader is requested.
	local function fixture(): any
		local switchSource = read("src/server/Systems/KillSwitch.luau")
		local luau = (require :: any)("@lune/luau")
		local rs: any = game:GetService("ReplicatedStorage")
		local server: any = (game:GetService("ServerScriptService") :: any).Server
		local sys = server.Systems
		local voucher = (require :: any)(rs.Shared.Logic.VoucherLogic)
		local profile: any = { version = 7, sec = { items = {} }, coins = 100, stats = { coinsEarned = 0 } }
		voucher.sanitize(profile, 100)
		assert(voucher.add(profile, "vip", "paid", 1), "seed unused VIP")
		local f: any = { profile = profile, logs = {}, audits = {}, replies = {}, coins = {}, saves = 0, notices = 0 }
		local function noop() end
		local players: any = { PlayerRemoving = { Connect = noop } }
		f.player = { UserId = 42, Parent = players, Name = "Fixture" }
		f.target = {
			UserId = 43,
			Parent = players,
			Name = "Subject",
			IsA = function(_: any, name: string)
				return name == "Player"
			end,
			Kick = function(_: any, reason: string)
				table.insert(f.kicks, reason)
			end,
		}
		f.kicks = {}
		f.role = "Admin"
		f.toasts = {}
		players.GetPlayerByUserId = function(_: any, id: number)
			return if id == 42 then f.player elseif id == 43 then f.target else nil
		end
		players.FindFirstChild = function(_: any, name: string)
			return if name == f.target.Name then f.target else nil
		end
		local serial = 0
		local services: any = {
			Players = players,
			TextChatService = {},
			TextService = {
				FilterStringAsync = function(_: any, reason: string, uid: number)
					assert(reason == "raw reason" and uid == 42, "unexpected filter request")
					return {
						GetNonChatStringForBroadcastAsync = function()
							return "filtered reason"
						end,
					}
				end,
			},
			RunService = {
				IsRunning = function()
					return false
				end,
			},
			ReplicatedStorage = rs,
			HttpService = {
				GenerateGUID = function()
					serial += 1
					return "offline-" .. serial
				end,
			},
		}
		local deps: { [any]: any } = {
			[server.Data.PlayerData] = {
				get = function()
					return profile
				end,
				save = function()
					f.saves += 1
				end,
				CHANNEL = "test",
				onReleasing = noop,
			},
			[server.Net.Contracts] = (require :: any)(server.Net.Contracts),
			[server.Net.Validate] = (require :: any)(server.Net.Validate),
			[sys.PrivateCompanions] = {
				start = noop,
				toggle = function(player: any, token: string)
					assert(player == f.player, "wrong session")
					f.card = token
					return true, nil
				end,
			},
			[sys.StaffAccess] = {
				role = function(uid: number)
					return if uid == 42 then f.role else nil
				end,
				charge = function()
					return true
				end,
			},
			[server.Data.StaffCommand] = (require :: any)(server.Data.StaffCommand),
			[sys.AdminInbox] = {
				auditPort = function()
					return f.auditPort
				end,
			},
			[rs.Shared.Net] = {
				event = function(id: string)
					return {
						FireClient = function(_: any, p: any, reply: any)
							assert(p == f.player, "unexpected notification target")
							if id == "StaffCommand" then
								table.insert(f.replies, reply)
							end
						end,
					}
				end,
			},
			[sys.Purchases] = { setItemSaveProbe = noop },
			[sys.Perks] = {
				festivalInfo = function()
					return 0
				end,
				owns = function()
					return false
				end,
				policy = function()
					return { restrictedRandom = false }
				end,
				itemChanged = noop,
			},
			[sys.Sync] = { markDirty = noop, addProvider = noop },
			[sys.QA] = { register = noop },
			[server.Analytics] = { voucher = noop, economy = noop },
			[sys.Journal] = {
				log = function(_: any, k: string, row: any)
					table.insert(f.logs, { k, row })
				end,
				coins = function(_: any, flow: string, n: number, src: string)
					table.insert(f.coins, { flow, tostring(n), src })
				end,
			},
		}
		local function load(node: any, source: string?): any
			local path = node._file
			return luau.load(source or read(path), {
				debugName = path,
				environment = {
					script = node,
					Random = Random,
					Enum = { TextFilterContext = { PublicChat = "PublicChat" } },
					Instance = {
						new = function(class: string)
							if class == "TextChatCommand" then
								f.chat = {
									Triggered = {
										Connect = function(_: any, callback: any)
											f.trigger = callback
										end,
									},
								}
								return f.chat
							end
							return {}
						end,
					},
					game = {
						JobId = "offline",
						PlaceVersion = 37,
						GetService = function(_: any, key: string)
							return services[key] or {}
						end,
					},
					require = function(m: any)
						if deps[m] then
							return deps[m]
						end
						if m and m._file and m._file:sub(1, 11) == "src/shared/" then
							return (require :: any)(m)
						end
						return {}
					end,
				},
			})()
		end
		f.auditPort = (require :: any)(server.Data.StorePort).memory("chat")
		local audit = load(server.Data.AdminAudit)
		deps[server.Data.AdminAudit] = {
			append = function(port: any, row: any)
				table.insert(f.audits, row)
				return audit.append(port, row)
			end,
		}
		local switch = load(sys.KillSwitch, switchSource)
		switch.env.log = noop
		switch.env.notify = function()
			f.notices += 1
		end
		deps[sys.KillSwitch] = switch
		f.set = function(flags: any)
			assert(switch.ingest("config", true, flags), "invalid test config")
		end
		f.wallet = load(sys.Wallet)
		deps[sys.Wallet] = f.wallet
		deps[server.Net.RateLimit] = load(server.Net.RateLimit)
		local guard = load(server.Net.Guard)
		local bind = guard.on
		guard.on = function(id: string, handler: any)
			bind(id, function(...: any)
				local ok, reason = handler(...)
				f.last = { ok = ok, reason = reason }
				return ok, reason
			end)
		end
		guard.setTransport({
			listen = noop,
			log = noop,
			notify = function(p: any, payload: any)
				assert(p == f.player, "unexpected refusal target")
				table.insert(f.toasts, payload)
			end,
		})
		deps[server.Net.Guard] = guard
		f.send = function(id: string, ...: any)
			f.last = nil
			guard.dispatch(id, f.player, ...)
			assert(f.last, "call did not reach the handler")
			return f.last.ok, f.last.reason
		end
		load(sys.Vouchers).start()
		load(sys.AdminAgent).start()
		return f
	end

	t.test("Private card goes to the owner's session without opening the staff panel", function()
		local f = fixture()
		local args = { value = string.rep("x", 36) }
		f.role = "Admin"
		f.send("StaffCommand", "companion", 42, args, "")
		t.expect(f.card).toBe(nil)
		f.role = "Owner"
		f.send("StaffCommand", "companion", 42, args, "")
		t.expect(f.card).toBe(args.value)
		t.expect(#f.replies).toBe(0)
	end)

	t.test("RBAC-03 server /staff callback ignores nonstaff and confirms a Moderator kick through Guard", function()
		local f = fixture()
		t.expect(f.chat.PrimaryAlias).toBe("/staff")
		t.expect(f.chat.AutocompleteVisible).toBe(false)
		local kick = "/staff kick Subject raw reason"
		f.role = nil
		f.trigger(f.player, "/staff")
		f.trigger(f.player, kick)
		t.expect(#f.replies + #f.audits + #f.toasts + #f.kicks).toBe(0)
		f.role = "Moderator"
		f.trigger(f.player, "/staff")
		local commands = {}
		for _, row in f.replies[1].commands do
			table.insert(commands, row.id)
		end
		table.sort(commands)
		t.expect(table.concat(commands, " ")).toBe("events freeze kick shortBan spectate summary warn")
		f.trigger(f.player, kick)
		local pending = f.replies[2]
		t.expect(pending.cmd).toBe("kick")
		t.expect(pending.target).toBe(f.target.UserId)
		t.expect(#f.kicks + #f.audits).toBe(0)
		t.expect(f.send("StaffCommand", "confirm", pending.target, { value = pending.token }, "")).toBe(true)
		t.expect(f.replies[3].error).toBe(nil)
		t.expect(#f.kicks).toBe(1)
		t.expect(f.kicks[1]).toBe("filtered reason")
		local stored = f.auditPort.dump()
		assert(stored.feed and stored.A_43, "missing game audit")
		for _, log in { stored.feed, stored.A_43 } do
			t.expect(#log.e).toBe(2)
			t.expect(log.e[1].phase).toBe("queued")
			t.expect(log.e[2].phase).toBe("applied")
			t.expect(log.e[1].id).toBe(log.e[2].id)
			for _, row in log.e do
				t.expect(row.via).toBe("game")
				t.expect(row.placeVersion).toBe(37)
				t.expect(row.job).toBe("offline")
				t.expect(row.reason).toBe("filtered reason")
				t.expect(row.act.k).toBe("kick")
			end
		end
	end)

	t.test("SAFE-05-AC2 staff pause gives one audited refusal and toast only to staff", function()
		local f = fixture()
		f.set({ staffInGame = true })
		f.role = nil
		t.expect(f.send("StaffCommand", "open", 42, {}, "")).toBe(true)
		t.expect(#f.replies).toBe(0)
		t.expect(#f.audits).toBe(0)
		t.expect(#f.toasts).toBe(0)
		f.role = "Admin"
		local ok, why = f.send("StaffCommand", "open", 42, {}, "")
		t.expect(ok).toBe(false)
		t.expect(why).toBe("paused")
		t.expect(#f.toasts).toBe(1)
		t.expect(f.toasts[1].remote).toBe("StaffCommand")
		local ui = (require :: any)((game:GetService("ReplicatedStorage") :: any).Shared.Config.UiText)
		t.expect(ui.paused.remote[f.toasts[1].remote]).toBe("Staff tools are paused right now.")
		t.expect(f.toasts[1].reason).toBe("paused")
		t.expect(f.toasts[1].quiet).toBe(nil)
		t.expect(#f.replies).toBe(1)
		t.expect(f.replies[1].error).toBe("paused")
		t.expect(#f.audits).toBe(1)
		t.expect(f.audits[1].phase).toBe("refused")
		t.expect(f.audits[1].note).toBe("paused")
		f.set({ voucherUse = true })
		t.expect(f.send("StaffCommand", "open", 42, {}, "")).toBe(true)
		t.expect(#f.toasts).toBe(1)
		t.expect(#f.replies).toBe(2)
		t.expect(#f.replies[2].commands > 0).toBe(true)
		t.expect(#f.audits).toBe(1)
	end)

	t.test("SAFE-05-AC2 voucher refusal has one toast and no debit until the switch clears", function()
		local f = fixture()
		f.set({ voucherUse = true })
		local ok, why = f.send("VoucherAction", "use", "vip")
		t.expect(ok).toBe(false)
		t.expect(why).toBe("paused")
		t.expect(#f.toasts).toBe(1)
		t.expect(f.toasts[1].remote).toBe("VoucherAction")
		t.expect(f.toasts[1].reason).toBe("paused")
		t.expect(f.toasts[1].quiet).toBe(nil)
		t.expect(f.profile.vouchers.vip).toBe(1)
		t.expect(f.profile.unlocks.vip).toBe(nil)
		t.expect(f.saves).toBe(0)
		t.expect(#f.logs).toBe(0)
		f.set({ staffInGame = true, tradeVouchers = true })
		t.expect(f.send("VoucherAction", "use", "vip")).toBe(true)
		t.expect(#f.toasts).toBe(1)
		t.expect(f.profile.vouchers.vip or 0).toBe(0)
		t.expect(type(f.profile.unlocks.vip)).toBe("number")
		t.expect(f.saves).toBe(1)
		t.expect(#f.logs).toBe(1)
		t.expect(f.logs[1][1]).toBe("itemOut")
	end)

	t.test("SAFE-05-AC2 Wallet returns zero paid while held, preserves CoinPack and resumes each source", function()
		for _, src in { "Catch", "Income", "CoreIce", "GreatIce", "Comet", "Milestone", "VipDaily" } do
			local f = fixture()
			f.set({ ["src." .. src] = true, shop = true })
			for i = 1, 2 do
				local balance, paid = f.wallet.add(f.player, 11, src, "test")
				t.expect(balance).toBe(100)
				t.expect(paid).toBe(0)
				t.expect(table.concat(f.coins[i], "/")).toBe("held/11/" .. src)
			end
			t.expect(f.notices).toBe(1)
			t.expect(f.profile.stats.coinsEarned).toBe(0)
			local balance, paid = f.wallet.add(f.player, 17, "CoinPack", "test")
			t.expect(balance).toBe(117)
			t.expect(paid).toBe(17)
			f.set({})
			balance, paid = f.wallet.add(f.player, 11, src, "test")
			t.expect(balance).toBe(128)
			t.expect(paid).toBe(11)
			t.expect(f.profile.stats.coinsEarned).toBe(28)
			t.expect(table.concat(f.coins[4], "/")).toBe("source/11/" .. src)
		end
	end)

	local function scan(path: string): string
		return (string.gsub(read(path), "%-%-[^\n]*", ""))
	end

	t.test("SAFE-05 each mechanic path refuses with its own switch, before its work", function()
		for _, g in GATES do
			local where = `{g.file} {g.header}{if g.from then " / " .. g.from else ""}`
			local fn = body(scan(g.file), g.header)
			t.expect(`{where}: {fn ~= nil}`).toBe(`{where}: true`)
			local part = fn :: string
			if g.from then
				local a = plain(part, g.from)
				t.expect(`{where}: from {a ~= nil}`).toBe(`{where}: from true`)
				part = string.sub(part, (a :: number) + #g.from)
			end
			if g.to then
				local b = plain(part, g.to)
				t.expect(`{where}: to {b ~= nil}`).toBe(`{where}: to true`)
				part = string.sub(part, 1, (b :: number) - 1)
			end
			-- exactly one refusal in this path, naming this switch, and its result returned at once
			local _, n = string.gsub(part, "KillSwitch%.refusal%(", "")
			t.expect(`{where}: {n} refusal(s)`).toBe(`{where}: 1 refusal(s)`)
			local gate = string.match(
				part,
				'local paused = KillSwitch%.refusal%("([%w%.]+)"%)%s*\n%s*if paused then%s*\n%s*return false, paused'
			)
			t.expect(`{where}: {gate}`).toBe(`{where}: {g.id}`)
			if g.before then
				local gateAt = plain(part, "KillSwitch.refusal(") :: number
				local workAt = plain(part, g.before)
				t.expect(`{where}: work found {workAt ~= nil}`).toBe(`{where}: work found true`)
				t.expect(`{where}: gate first {workAt ~= nil and gateAt < workAt}`).toBe(`{where}: gate first true`)
			end
		end
	end)

	t.test("SAFE-05 every built mechanic switch has a gate; trade closes windows and re-checks at commit", function()
		local gated: { [string]: boolean } = {}
		for _, g in GATES do
			gated[g.id] = true
		end
		for _, id in { "trade", "release", "evolve", "rename", "shop", "vipDaily", "voucherUse", "tradeVouchers" } do
			t.expect(`{id}: {gated[id] == true}`).toBe(`{id}: true`)
		end
		-- AdminAgent uses an isOn callback, checked through its handler above.
		local trade = scan("src/server/Systems/Trade.luau")
		-- the switch closes open windows (not committing ones) and drops invites
		local start = body(trade, "function Trade.start(") or ""
		t.expect(string.find(start, 'if id == "trade" and on[^\n]*then%s*\n%s*local n = Trade%.pauseAll%(%)') ~= nil)
			.toBe(true)
		-- the engine tests' keep-open flag only exists in Studio
		local cond = string.match(start, 'if id == "trade" and on([^\n]*)then') or ""
		t.expect(cond).toBe(" and not (IS_STUDIO and Trade.env.keepOpenOnPause) ")
		local pauseAll = body(trade, "function Trade.pauseAll(") or ""
		t.expect(plain(pauseAll, 's.state ~= "committing"') ~= nil).toBe(true)
		t.expect(plain(pauseAll, 'close(s, "paused")') ~= nil).toBe(true)
		t.expect(plain(pauseAll, 'dropInvite(inv, "paused")') ~= nil).toBe(true)
		-- the commit checks again after beginCommit and before the gives are locked
		local commit = body(trade, "commit = function(") or ""
		local begin = plain(commit, "TradeLogic.beginCommit(s)")
		-- Codex S5-H2: the guard returns after closing (a `close` that falls through would still lock and commit)
		local check =
			string.find(commit, 'if KillSwitch%.refusal%("trade"%) then%s*\n%s*close%(s, "paused"%)%s*\n%s*return%s*\n')
		local lock = plain(commit, "Pets.setPendingGives(")
		t.expect(begin ~= nil and check ~= nil and lock ~= nil).toBe(true)
		t.expect((begin :: number) < (check :: number) and (check :: number) < (lock :: number)).toBe(true)
		local voucherPause = body(trade, "local function pauseVoucherTrades(") or ""
		t.expect(plain(voucherPause, 's.state ~= "committing"') ~= nil).toBe(true)
		t.expect(plain(voucherPause, "next(s.sides[1].vouchers) or next(s.sides[2].vouchers)") ~= nil).toBe(true)
		t.expect(plain(voucherPause, 'close(s, "paused")') ~= nil).toBe(true)
		t.expect(
			string.find(start, 'elseif id == "tradeVouchers" and on[^\n]*then%s*\n%s*pauseVoucherTrades%(%)') ~= nil
		)
			.toBe(true)
		local env = body(trade, "local function journalEnv(") or ""
		t.expect(plain(env, 'return KillSwitch.refusal("tradeVouchers")') ~= nil).toBe(true)
		-- Cancel and decline are never gated
		t.expect(plain(body(trade, "function Trade.cancel(") or "", "KillSwitch") == nil).toBe(true)
		local respond = body(trade, "function Trade.respond(") or ""
		local declineEnd = plain(respond, 'dropInvite(inv, "declined")') :: number
		t.expect(plain(string.sub(respond, 1, declineEnd), "KillSwitch") == nil).toBe(true)
	end)

	t.test(
		"SAFE-05 income: Wallet.add withholds paused sources; spending, receipts and catching are never gated",
		function()
			local wallet = read("src/server/Systems/Wallet.luau")
			local add = body(wallet, "function Wallet.add(") or ""
			local gate = plain(add, "if KillSwitch.withholds(source) then")
			local credit = plain(add, "profile.coins = balance")
			t.expect(gate ~= nil and credit ~= nil and (gate :: number) < (credit :: number)).toBe(true)
			local branch = string.sub(add, gate :: number, credit :: number)
			t.expect(plain(branch, 'Journal.coins(player, "held", amount, source, sku, profile.coins)') ~= nil)
				.toBe(true)
			t.expect(plain(branch, "KillSwitch.tellWithheld(player)") ~= nil).toBe(true)
			t.expect(plain(branch, "return profile.coins") ~= nil).toBe(true)
			t.expect(plain(body(wallet, "function Wallet.spend(") or "", "KillSwitch") == nil).toBe(true)
			-- receipts and coin packs are never paused (they reach Wallet.add as CoinPack, never withheld)
			for _, file in { "src/server/Systems/Receipts.luau" } do
				t.expect(`{file} {plain(read(file), "KillSwitch") == nil}`).toBe(`{file} true`)
			end
			local purchases = read("src/server/Systems/Purchases.luau")
			t.expect(plain(body(purchases, "function Purchases.processReceipt(") or "", "KillSwitch") == nil).toBe(true)
			-- The escape code reads each silent pet act flag before its work. Catch may not
			-- take a refusal, withhold a reward, subscribe, or give the switch a dynamic id.
			local catch = string.gsub(read("src/server/Systems/Catch.luau"), "%-%-[^\n]*", "")
			local stripped, requires =
				string.gsub(catch, "local KillSwitch = require%(script%.Parent%.KillSwitch%)", "")
			for _, id in { "flight", "stun" } do
				local count
				stripped, count = string.gsub(stripped, `KillSwitch%.isOn%("{id}"%)`, "")
				t.expect(count).toBe(requires)
			end
			t.expect(requires).toBe(1)
			t.expect(plain(stripped, "KillSwitch") == nil).toBe(true)
			for _, name in { "Ice", "Rewards" } do
				local source = read(`src/server/Systems/{name}.luau`)
				t.expect(plain(source, "KillSwitch") == nil).toBe(true)
			end

			-- the pet acts are silent: no source refuses with them, nothing sends a toast for them
			for _, file in
				{ "src/server/Systems/Catch.luau", "src/server/Systems/Pets.luau", "src/server/Systems/Trade.luau" }
			do
				local src = read(file)
				for _, id in { "flight", "stun" } do
					t.expect(`{file} {plain(src, `KillSwitch.refusal("{id}")`) == nil}`).toBe(`{file} true`)
				end
			end
		end
	)

	t.test("SAFE-05 every reward producer credits the Wallet under its income switch", function()
		local sources: { [string]: string } = {
			Achievements = 'pcall(Wallet.add, player, coins, "Milestone", ach.id)',
			Album = 'Wallet.add(player, coins, "Milestone", m.id)',
			CoreIce = 'Wallet.add(p, coins, "CoreIce", CoreIce.SKU, block.id)',
			CoThaw = 'Wallet.add(helper, coins, "Catch", CoThaw.SKU)',
			Exhibit = 'Wallet.add(player, amount, "Income", sku or "Exhibit")',
			GreatIce = "Wallet.add(p, coins, C.SOURCE, C.SKU, block.id)",
			Rewards = 'Wallet.add(prize.owner, coins, if prize.src == "comet" then "Comet" else "Catch", prize.roll.rarity, prize.id)',
			VipDaily = 'Wallet.add(player, amount, "VipDaily", "vip")',
		}
		for system, call in sources do
			local source = read(`src/server/Systems/{system}.luau`)
			t.expect(`{system}: {plain(source, call) ~= nil}`).toBe(`{system}: true`)
		end
		t.expect(plain(read("src/shared/Config/GreatIce.luau"), 'GreatIce.SOURCE = "GreatIce"') ~= nil).toBe(true)
	end)

	t.test("SAFE-05 the server starts the switches and hears the `kill` ping on the live-ops topic", function()
		local boot = read("src/server/init.server.luau")
		t.expect(plain(boot, "KillSwitch.start()") ~= nil).toBe(true)
		t.expect(plain(boot, 'LiveOps.onMessage("kill", KillSwitch.onPing)') ~= nil).toBe(true)
		-- started before the systems whose paths it gates
		local ks = plain(boot, 'start("KillSwitch"') :: number
		for _, name in { "Trade", "Purchases", "PetActions", "PetNames", "Exhibit", "CoreIce" } do
			local at = plain(boot, `start("{name}"`)
			t.expect(`{name} {at ~= nil and ks < at}`).toBe(`{name} true`)
		end
		local liveOps = read("src/server/Systems/LiveOps.luau")
		-- LiveOps hands every message type but "ops" to its listeners
		t.expect(plain(liveOps, "local list: { MessageFn } = listeners[data.t] or {}") ~= nil).toBe(true)
		t.expect(plain(liveOps, "kill = KillSwitch.heartbeat()") ~= nil).toBe(true)
		-- the admin place writes through Data/KillStore with the channel's mirror and topic (admin/server/KillKind,
		-- registered by the Writer; requests go through admin/server/Handler, tests/KillAdmin.spec)
		local killKind = read("admin/server/KillKind.luau")
		t.expect(plain(killKind, "KillStore.write(ch.liveOps, ch.killMirror, ch.publish, change, now)") ~= nil)
			.toBe(true)
		local writer = read("admin/server/Writer.luau")
		t.expect(
			plain(writer, "kinds.kill = KillKind.new({ audit = Writer.audit, newId = Writer.newId, now = os.time })")
				~= nil
		).toBe(true)
		local adminBoot = read("admin/server/init.server.luau")
		t.expect(plain(adminBoot, "local handler = Handler.new({") ~= nil).toBe(true)
		t.expect(plain(adminBoot, "pcall(handler.handle, player, name,") ~= nil).toBe(true)
	end)
end
