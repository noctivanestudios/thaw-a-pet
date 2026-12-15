--!strict
-- SAFE-05 admin trust boundary (Codex test review S5-M2; ADM-04 preview and confirm). Drives the admin place's
-- real request handler (admin/server/Handler) and `kill` write (admin/server/KillKind) with in-memory stores:
--   * omitted fields take their default, malformed ones are refused (a non-string scope never becomes "all",
--     nonpositive or non-number minutes never become an untimed pause);
--   * the confirm applies the stored preview only: fields sent with the commit are ignored;
--   * unauthorized, read-only, foreign, replayed and expired tokens, an end time that passed between preview and
--     confirm, a bad reason and a channel switch are refused with no record write, no mirror and no ping.
-- Expectations are literals (store key "kill", the 120 s token TTL, the 30-day limit, Handler's refusal texts).
-- Offline only: the game place has no admin modules (GAME_SPEC §4 Admin place), so in Studio it skips.
-- Run: lune run tools/sim/run_specs.luau KillAdmin.spec

local ServerScriptService = game:GetService("ServerScriptService")

local NOW = 1_800_000_000
local JOB = "c0ffee00-1111-4aaa-8aaa-aaaaaaaaaaaa"
local OWNER, READER, OTHER, STRANGER = 1001, 1002, 1003, 1004

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

return function(t: any)
	local Admin = ServerScriptService:FindFirstChild("Admin")
	local GameData = ServerScriptService:FindFirstChild("GameData")

	type World = {
		handler: any,
		clock: { t: number },
		ch: any,
		players: { [number]: any },
		state: () -> string, -- the record, mirror writes, pings and audits as one line
		write: (args: any, reason: string?) -> (any, string?),
	}

	local function world(): World
		if not Admin or not GameData or not Admin:FindFirstChild("Handler") then
			t.skip("admin modules run offline only (Lune); the game place has none")
		end
		local Handler = require((Admin :: any).Handler) :: any
		local KillKind = require((Admin :: any).KillKind) :: any
		local StorePort = require((GameData :: any).StorePort) :: any
		local KillStore = require((GameData :: any).KillStore) :: any
		local clock = { t = NOW }
		local osClock = 0
		local ids = 0
		local function newId(): string
			ids += 1
			return `id-{ids}`
		end
		local function channel(id: string): any
			local set, get = KillStore.memoryMirror()
			local ch: any = {
				id = id,
				liveOps = StorePort.memory(`ThawPet_{id}_LiveOps_v1`),
				mirrored = {},
				pings = {},
				audits = {},
			}
			ch.killMirror = function(rec: any): (boolean, string?)
				table.insert(ch.mirrored, rec.rev)
				return set(rec)
			end
			ch.killMirrorRead = get
			ch.publish = function(data: any): (boolean, string?)
				table.insert(ch.pings, `{data.t}:{data.rev}`)
				return true, nil
			end
			return ch
		end
		local channels = { dev = channel("dev"), prod = channel("prod") }
		local kill = KillKind.new({
			audit = function(ch: any, admin: any, entry: any)
				table.insert(ch.audits, `{entry.phase}:{admin.userId}`)
			end,
			newId = newId,
			now = function(): number
				return clock.t
			end,
		})
		local roles = {
			[OWNER] = { name = "owner", write = true, live = true },
			[READER] = { name = "reader", write = false, live = false },
			[OTHER] = { name = "other", write = true, live = false },
		}
		local handler = Handler.new({
			authorize = function()
				return true, nil
			end,
			audit = function()
				return true
			end,
			filter = function(value: string)
				return value
			end,
			roleOf = function(p: any): any
				return roles[p.UserId]
			end,
			channel = function(id: string): any
				return (channels :: any)[id]
			end,
			kind = function(name: string): any
				return if name == "kill" then kill else nil
			end,
			reads = {},
			hello = function(): any
				return {}
			end,
			newId = newId,
			now = function(): number
				return clock.t
			end,
			clock = function(): number
				osClock += 60 -- every request finds full rate buckets (the limits are AdminGate.spec's)
				return osClock
			end,
			defaultChannel = "dev",
			log = function(_line: string) end,
			warn = function(_line: string) end,
		})
		local players: { [number]: any } = {}
		for _, uid in { OWNER, READER, OTHER, STRANGER } do
			players[uid] = { UserId = uid, Name = `p{uid}` }
			if roles[uid] then
				handler.join(players[uid])
			end
		end
		local ch = channels.dev
		local w: any = { handler = handler, clock = clock, ch = ch, players = players }
		w.state = function(): string
			local rec = ch.liveOps.dump().kill
			local on = {}
			if type(rec) == "table" and type(rec.sw) == "table" then
				for id, e in rec.sw do
					table.insert(on, `{id}={e.on}/{e.scope}/{e.untilAt}/{e.by}`)
				end
				table.sort(on)
			end
			return `rev {if type(rec) == "table" then rec.rev else "-"} [{table.concat(on, " ")}] mirror {table.concat(
				ch.mirrored,
				","
			)} ping {table.concat(ch.pings, ",")} audit {table.concat(ch.audits, ",")}`
		end
		-- preview then commit as the owner: (result, err)
		w.write = function(args: any, reason: string?): (any, string?)
			local p = players[OWNER]
			local preview, err = handler.handle(p, "preview", { kind = "kill", args = args })
			if err then
				return nil, err
			end
			return handler.handle(p, "commit", { token = preview.token, reason = reason or "dupe report found" })
		end
		return w :: World
	end

	local function preview(w: World, uid: number, args: any): (any, string?)
		return w.handler.handle(w.players[uid], "preview", { kind = "kill", args = args })
	end

	local function commit(w: World, uid: number, fields: { [string]: any }): (any, string?)
		return w.handler.handle(w.players[uid], "commit", fields)
	end

	t.test("SAFE-05 S5-M2 kill preview: omitted fields default, malformed ones are refused", function()
		local w = world()
		local empty = w.state()
		-- omitted scope (nil, or the form's blank) is every server; omitted minutes is until resumed
		for _, args in { { id = "trade", on = true }, { id = "trade", on = true, scope = "" } } do
			local data, err = preview(w, OWNER, args)
			t.expect(err).toBe(nil)
			t.expect(type(data.token)).toBe("string")
			t.expect(data.view.change.scope).toBe("all")
			t.expect(data.view.change.untilAt).toBe(nil)
		end
		local timed = preview(w, OWNER, { id = "trade", on = true, minutes = 10, scope = JOB })
		t.expect(timed.view.change.untilAt).toBe(NOW + 600)
		t.expect(timed.view.change.scope).toBe(JOB)
		t.expect(preview(w, OWNER, { id = "stun", on = true, minutes = 43200 }).view.change.untilAt)
			.toBe(NOW + 30 * 86400)
		local malformed: { { any } } = {
			{ "scope a number", { id = "trade", on = true, scope = 5 } },
			{ "scope a boolean", { id = "trade", on = true, scope = true } },
			{ "scope a table", { id = "trade", on = true, scope = {} } },
			{ "scope not a JobId", { id = "trade", on = true, scope = "bad scope!" } },
			{ "minutes 0", { id = "trade", on = true, minutes = 0 } },
			{ "minutes negative", { id = "trade", on = true, minutes = -5 } },
			{ "minutes under 1", { id = "trade", on = true, minutes = 0.5 } },
			{ "minutes NaN", { id = "trade", on = true, minutes = 0 / 0 } },
			{ "minutes inf", { id = "trade", on = true, minutes = math.huge } },
			{ "minutes text", { id = "trade", on = true, minutes = "10" } },
			{ "minutes over 30 days", { id = "trade", on = true, minutes = 43201 } },
			{ "minutes on a resume", { id = "trade", on = false, minutes = 10 } },
			{ "on omitted", { id = "trade" } },
			{ "on text", { id = "trade", on = "true" } },
			{ "id omitted", { on = true } },
			{ "id a number", { id = 3, on = true } },
			{ "CoinPack", { id = "CoinPack", on = true } },
			{ "receipts", { id = "receipts", on = true } },
			{ "retired daily", { id = "daily", on = true } },
			{ "unknown id", { id = "nope", on = true } },
		}
		local issued = count(w.handler.state.tokens)
		for _, case in malformed do
			local data, err = preview(w, OWNER, case[2])
			t.expect(`{case[1]}: token {data and data.token}`).toBe(`{case[1]}: token nil`)
			t.expect(`{case[1]}: {type(err)}`).toBe(`{case[1]}: string`)
		end
		-- a refused preview issues no token and writes nothing
		t.expect(count(w.handler.state.tokens)).toBe(issued)
		t.expect(w.state()).toBe(empty)
	end)

	t.test("SAFE-05 S5-M2 the confirm applies the stored preview only, never the commit's fields", function()
		local w = world()
		local p = preview(w, OWNER, { id = "trade", on = true, minutes = 10 })
		local result, err = commit(w, OWNER, {
			token = p.token,
			reason = "dupe report found",
			-- everything below is a client trying to change the stored preview at the confirm
			kind = "kill",
			args = { id = "shop", on = false, scope = JOB },
			change = { id = "release", on = true },
			id = "evolve",
			on = false,
			scope = JOB,
			minutes = 1,
			untilAt = NOW + 5,
			by = OTHER,
			payload = { id = "rename", on = true },
		})
		t.expect(err).toBe(nil)
		t.expect(result.rev).toBe(1)
		t.expect(w.state()).toBe(`rev 1 [trade=true/all/{NOW + 600}/{OWNER}] mirror 1 ping kill:1 audit done:{OWNER}`)
	end)

	t.test("SAFE-05 S5-M2 denied confirms write, mirror and ping nothing", function()
		local w = world()
		local function denied(label: string, uid: number, fields: { [string]: any }, want: string)
			local before = w.state()
			local result, err = commit(w, uid, fields)
			t.expect(`{label}: {result == nil} {err}`).toBe(`{label}: true {want}`)
			t.expect(`{label}: {w.state()}`).toBe(`{label}: {before}`)
		end
		local p = preview(w, OWNER, { id = "trade", on = true })
		local token = p.token
		-- a stranger and a read-only admin are refused before the token is looked at
		denied("stranger", STRANGER, { token = token, reason = "dupe report found" }, "not an admin")
		t.expect(select(2, preview(w, STRANGER, { id = "trade", on = true }))).toBe("not an admin")
		denied("read-only", READER, { token = token, reason = "dupe report found" }, "read-only admin")
		t.expect(select(2, preview(w, READER, { id = "trade", on = true }))).toBe("read-only admin")
		-- another admin's token: refused, and the owner's preview stays usable
		denied("foreign", OTHER, { token = token, reason = "dupe report found" }, "not your preview")
		denied("not a token", OWNER, { token = 42, reason = "dupe report found" }, "token")
		denied(
			"unknown token",
			OWNER,
			{ token = "id-999", reason = "dupe report found" },
			"no such preview (expired or used)"
		)
		-- the owner's confirm now works once; the same token again is a replay
		local result, err = commit(w, OWNER, { token = token, reason = "dupe report found" })
		t.expect(err).toBe(nil)
		t.expect(result.rev).toBe(1)
		denied("replay", OWNER, { token = token, reason = "dupe report found" }, "no such preview (expired or used)")
		-- the token expires 120 s after the preview
		local late = preview(w, OWNER, { id = "shop", on = true })
		w.clock.t += 120
		denied(
			"expired token",
			OWNER,
			{ token = late.token, reason = "dupe report found" },
			"the preview expired: preview again"
		)
		-- the end time passes between preview and confirm (token still valid)
		local timed = preview(w, OWNER, { id = "shop", on = true, minutes = 1 })
		w.clock.t += 60
		denied(
			"end time passed",
			OWNER,
			{ token = timed.token, reason = "dupe report found" },
			"the end time passed since the preview: preview again"
		)
		-- no typed reason
		local short = preview(w, OWNER, { id = "shop", on = true })
		denied("reason too short", OWNER, { token = short.token, reason = "abcd" }, "type a reason (5-200 characters)")
		-- a channel switch drops the admin's previews
		local switched = preview(w, OWNER, { id = "shop", on = true })
		local _, switchErr = w.handler.handle(w.players[OWNER], "setChannel", { channel = "prod", typed = "LIVE" })
		t.expect(switchErr).toBe(nil)
		denied(
			"channel switched",
			OWNER,
			{ token = switched.token, reason = "dupe report found" },
			"no such preview (expired or used)"
		)
		t.expect(w.state()).toBe(`rev 1 [trade=true/all/nil/{OWNER}] mirror 1 ping kill:1 audit done:{OWNER}`)
	end)

	t.test("SAFE-05 a channel change during a store-backed preview discards its token", function()
		local w = world()
		local owner = w.players[OWNER]
		local devGet = w.ch.liveOps.get
		w.ch.liveOps.get = function(key: string)
			local prod, up = w.handler.handle(owner, "setChannel", { channel = "prod", typed = "LIVE" })
			t.expect(up).toBe(nil)
			t.expect(prod.channel).toBe("prod")
			local dev, down = w.handler.handle(owner, "setChannel", { channel = "dev" })
			t.expect(down).toBe(nil)
			t.expect(dev.channel).toBe("dev")
			return devGet(key)
		end
		local before = w.state()
		local result, err = preview(w, OWNER, { id = "flight", on = true })
		t.expect(result).toBe(nil)
		t.expect(err).toBe("the admin session changed: preview again")
		t.expect(count(w.handler.state.tokens)).toBe(0)
		t.expect(w.state()).toBe(before)
	end)

	t.test("SAFE-05 S5-M1 an unreadable stored record is never written over", function()
		local w = world()
		local _, err = w.write({ id = "trade", on = true })
		t.expect(err).toBe(nil)
		local rev1 = w.state()
		-- the record is corrupted (a bad edit on Creator Hub): preview and confirm both refuse
		w.ch.liveOps.update("kill", function(): any
			return { v = 1, rev = 1, sw = { trade = { on = "yes", scope = "all" } } }
		end)
		local _, previewErr = preview(w, OWNER, { id = "trade", on = false })
		t.expect(string.find(previewErr or "", "unreadable", 1, true) ~= nil).toBe(true)
		-- a preview taken before the corruption: the confirm is refused by the writer (audited, nothing else)
		w.ch.liveOps.update("kill", function(): any
			return { v = 1, rev = 1, sw = { trade = { on = true, scope = "all" } } }
		end)
		local p = preview(w, OWNER, { id = "trade", on = false })
		w.ch.liveOps.update("kill", function(): any
			return { v = 1, rev = "1", sw = {} }
		end)
		local result, commitErr = commit(w, OWNER, { token = p.token, reason = "fixed and deployed" })
		t.expect(result).toBe(nil)
		t.expect(string.find(commitErr or "", "unreadable", 1, true) ~= nil).toBe(true)
		t.expect(w.ch.liveOps.dump().kill.rev).toBe("1")
		t.expect(table.concat(w.ch.mirrored, ",")).toBe("1")
		t.expect(table.concat(w.ch.pings, ",")).toBe("kill:1")
		t.expect(table.concat(w.ch.audits, ",")).toBe(`done:{OWNER},refused:{OWNER}`)
		t.expect(rev1 ~= "").toBe(true)
	end)
end
