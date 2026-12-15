--!strict
local Data = game:GetService("ServerScriptService").Server.Data
local Service = require(Data.StaffCommand) :: any
local R = require(Data.Rbac) :: any
local Store = require(Data.StorePort) :: any
local Items = require(Data.AdminItems) :: any
local function fixture(): any
	local f: any = {
		roles = { [1] = "Helper", [2] = "Moderator", [3] = "Admin", [4] = "Moderator" },
		time = 100,
		serial = 0,
		rows = {},
		effects = {},
	}
	local port = Store.memory("staff-commands")
	local service = Service.new({
		role = function(uid: number)
			return f.roles[uid]
		end,
		job = "job-12345678",
		now = function()
			return f.time
		end,
		paused = function()
			return f.pause == true
		end,
		session = function(uid: number): number?
			if uid == f.gone then
				return nil
			end
			return if f.replaced == uid then -uid else uid
		end,
		reviewSnapshot = function(uid: number, act: any)
			return if uid == 8 then Items.reviewSnapshot(f.profile, act) else nil
		end,
		guid = function()
			f.serial += 1
			return "test-" .. tostring(f.serial)
		end,
		filter = function(): string?
			if f.filterDown then
				return nil
			end
			return "filtered"
		end,
		charge = function(uid: number, role: string, cmd: string, id: string)
			local ok, why = R.charge(port, uid, role, cmd, f.time, id)
			if f.revoke then
				f.roles[uid] = nil
			end
			return ok, why
		end,
		audit = function(_actor: number, id: string, phase: string, act: any, note: string?)
			table.insert(f.rows, { id = id, phase = phase, reason = act.reason, note = note })
			if phase == "queued" and f.replace then
				f.replaced = f.replace
				f.leave(f.replace)
			end
			return not f.noAudit
		end,
		run = function(_actor: number, act: any, id: string): (any?, string?)
			if f.raise then
				error("fixture")
			end
			if act.cmd == "freeze" and act.act.scope == "item" then
				local result = Items.freeze(f.profile, act.act, { auditId = id, reason = act.reason, now = f.time })
				if not result.ok then
					return nil, result.why
				end
			end
			table.insert(f.effects, act)
			return { text = "done" }, nil
		end,
	})
	f.call = service.handle
	f.request = function(uid: number, cmd: string, target: number)
		return service.handle(uid, cmd, target, {}, "raw reason")
	end
	f.confirm = function(uid: number, token: string, target: number)
		return service.handle(uid, "confirm", target, { value = token }, "")
	end
	f.leave = service.leave
	return f
end

-- Literal game permissions from the staff matrix. Do not derive expectations
-- from the command registry or Rbac.can, both of which the handler calls.
type Command = { id: string, min: number, value: string?, read: boolean?, global: boolean? }
local commands: { Command } = {
	{ id = "summary", min = 1, read = true },
	{ id = "spectate", min = 1, read = true },
	{ id = "events", min = 2, read = true },
	{ id = "warn", min = 1 },
	{ id = "kick", min = 2 },
	{ id = "freeze", min = 2, value = "+pet1" },
	{ id = "freeze", min = 2, value = "-pet1" },
	{ id = "freeze", min = 2, value = "+account" },
	{ id = "freeze", min = 2, value = "-account" },
	{ id = "freeze", min = 2, value = "+paid:incomeRush:2" },
	{ id = "freeze", min = 2, value = "-paid:incomeRush:0" },
	{ id = "freeze", min = 2, value = "+earned:incomeRush10:2" },
	{ id = "freeze", min = 2, value = "-earned:incomeRush10:0" },
	{ id = "shortBan", min = 2, value = "60" },
	{ id = "longBan", min = 3, value = "1441" },
	{ id = "killLocal", min = 3, value = "+trade", global = true },
	{ id = "kill", min = 3, value = "+trade", global = true },
	{ id = "announce", min = 3, global = true },
}

local function seedItems(f: any, key: string, origin: string, held: boolean)
	local profile: any = { version = 6 }
	local migrate = require(Data.Migrate)
	migrate.run(profile)
	migrate.sanitize(profile)
	local vouchers = require(game:GetService("ReplicatedStorage").Shared.Logic.VoucherLogic) :: any
	assert(vouchers.add(profile, key, origin, 3), "seed inventory")
	if held then
		assert((require(Data.ItemSecurity) :: any).set(profile, key, origin, 2, "manual", f.time, "case-a"))
	end
	f.profile = profile
end

local function exercise(t: any, spec: Command, rank: number, actor: number)
	local f = fixture()
	local origin, key = string.match(spec.value or "", "^[+-](%a+):(%w+):%d+$")
	local release = string.sub(spec.value or "", 1, 1) == "-"
	if origin and key then
		seedItems(f, key, origin, release)
	end
	f.roles[5], f.roles[6], f.roles[9], f.roles[10] = "Owner", "Helper", "Admin", "Owner"
	local function request(target: number)
		return f.call(actor, spec.id, target, { value = spec.value }, "raw reason")
	end
	local function refused(invoke: () -> any, expected: string?)
		local before, effects = #f.rows, #f.effects
		local reply = invoke()
		assert(reply and reply.error, `expected denial for role {rank}`)
		if expected then
			t.expect(reply.error).toBe(expected)
		end
		t.expect(#f.effects).toBe(effects)
		t.expect(#f.rows).toBe(before + 1)
		local row = f.rows[#f.rows]
		t.expect(row.phase).toBe("refused")
		t.expect(row.note).toBe(reply.error)
		t.expect(row.reason == "raw reason").toBe(false)
	end
	f.pause = true
	refused(function()
		return request(8)
	end, "paused")
	f.pause = false
	refused(function()
		return f.call(actor, spec.id, 8, { value = "???" }, "raw reason")
	end, nil)
	if rank < spec.min then
		refused(function()
			return request(8)
		end, "permission")
		return
	end
	if spec.read then
		t.expect(request(8).text).toBe("done")
	else
		if not spec.global then
			local peer = ({ 6, 4, 9, 10 })[rank]
			local higher = ({ 2, 3, 5, 0 })[rank] -- No higher role than Owner. Check an invalid target instead.
			refused(function()
				return request(actor)
			end, "self")
			refused(function()
				return request(peer)
			end, "target role")
			refused(function()
				return request(higher)
			end, if rank == 4 then "target" else "target role")
		end
		local first = request(8).token
		assert(first, `expected preview for role {rank}`)
		refused(function()
			return f.confirm(4, first, 8)
		end, "token")
		f.time += 60
		refused(function()
			return f.confirm(actor, first, 8)
		end, "preview expired or changed")
		local token = request(8).token
		t.expect(#f.effects).toBe(0)
		t.expect(f.confirm(actor, token, 8).text).toBe("done")
		refused(function()
			return f.confirm(actor, token, 8)
		end, "token")
	end
	t.expect(#f.effects).toBe(1)
	local effect = f.effects[1]
	t.expect(effect.cmd).toBe(spec.id)
	t.expect(effect.target).toBe(if spec.global then nil else 8)
	t.expect(effect.reason).toBe(if spec.read then nil else "filtered")
	if spec.id == "freeze" then
		local value = assert(spec.value, "missing freeze test argument")
		local account = string.sub(value, 2) == "account"
		if origin and key then
			t.expect(effect.act.scope).toBe("item")
			t.expect(effect.act.origin).toBe(origin)
			t.expect(effect.act.sku).toBe(key)
			t.expect(effect.act.n).toBe(if release then 0 else 2)
			local lock = f.profile.sec.items[origin .. ":" .. key]
			t.expect(if lock then lock.n else nil).toBe(if release then nil else 2)
			if release then
				t.expect(effect.act.reviewSnapshot.c).toBe("case-a")
			end
		else
			t.expect(effect.act.scope).toBe(if account then "account" else "pet")
			t.expect(effect.act.uid).toBe(if account then nil else "pet1")
		end
		t.expect(effect.act.on).toBe(string.sub(value, 1, 1) == "+")
	elseif spec.id == "killLocal" or spec.id == "kill" then
		t.expect(effect.change.scope).toBe(if spec.id == "killLocal" then "job-12345678" else "all")
		t.expect(effect.change.id).toBe("trade")
		t.expect(effect.change.reason).toBe("filtered")
	elseif spec.id == "shortBan" or spec.id == "longBan" then
		t.expect(effect.seconds).toBe(if spec.id == "shortBan" then 3600 else 86460)
	end
	local last = #f.rows - (if spec.read then 0 else 1)
	t.expect(f.rows[last - 1].phase).toBe("queued")
	t.expect(f.rows[last].phase).toBe("applied")
	t.expect(f.rows[last - 1].id).toBe(f.rows[last].id)
	t.expect(f.rows[last - 1].reason).toBe(effect.reason)
	t.expect(f.rows[last].reason).toBe(effect.reason)
end

return function(t: any)
	local args = { value = string.rep("x", 36) }
	t.test("Private session display is self-only and absent from every command list", function()
		for i, role in { "Helper", "Moderator", "Admin", "Owner" } do
			local f = fixture()
			f.roles[3] = role
			for _, spec in f.call(3, "open", 3, {}, "").commands do
				t.expect(spec.id == "companion").toBe(false)
			end
			t.expect(R.can(role, "place", "companion", 3, nil, nil)).toBe(false)
			f.call(3, "companion", 4, args, "")
			f.call(3, "companion", 3, { value = args.value, other = true }, "")
			f.call(3, "companion", 3, { value = "extra" }, "")
			f.call(3, "companion", 3, args, "extra")
			t.expect(#f.effects).toBe(0)
			f.call(3, "companion", 3, args, "")
			t.expect(#f.effects).toBe(if i >= 4 then 1 else 0)
			if i >= 4 then
				t.expect(f.effects[1].target).toBe(nil)
				t.expect(f.rows[#f.rows - 1].phase).toBe("queued")
				t.expect(f.rows[#f.rows].phase).toBe("applied")
			end
		end
	end)

	t.test("Private session display refuses unavailable staff sessions", function()
		for _, field in { "pause", "noAudit", "revoke", "replace" } do
			local f = fixture()
			f.roles[3] = "Owner"
			f[field] = if field == "replace" then 3 else true
			f.call(3, "companion", 3, args, "")
			t.expect(#f.effects).toBe(0)
		end
		local f = fixture()
		t.expect(f.call(7, "companion", 7, args, "")).toBe(nil)
		t.expect(#f.effects).toBe(0)
	end)

	for _, spec in commands do
		local label = spec.id .. (if spec.value then " " .. spec.value else "")
		t.test(`RBAC-03-AC1 game handler roles, arguments and audit for {label}`, function()
			for rank, actor in { 1, 2, 3, 5 } do
				exercise(t, spec, rank, actor)
			end
		end)
	end
	t.test("RBAC-03 an item release cannot clear a hold changed after preview", function()
		local f = fixture()
		local function preview()
			return f.call(2, "freeze", 8, { value = "-paid:incomeRush:0" }, "raw reason")
		end
		seedItems(f, "incomeRush", "paid", false)
		t.expect(preview().error).toBe("no review lock")
		seedItems(f, "incomeRush", "paid", true)
		local token = preview().token
		local row = f.profile.sec.items["paid:incomeRush"]
		row.n = 3
		t.expect(f.confirm(2, token, 8).error).toBe("review changed")
		t.expect(f.profile.sec.items["paid:incomeRush"].n).toBe(3)
		t.expect(#f.effects).toBe(0)
		t.expect(f.rows[#f.rows].phase).toBe("refused")
		t.expect(f.confirm(2, preview().token, 8).text).toBe("done")
		t.expect(f.profile.sec.items["paid:incomeRush"]).toBe(nil)
	end)
	t.test("RBAC-03 private role list, permissions, self and peer targets", function()
		local f = fixture()
		t.expect(f.request(7, "open", 1) == nil and f.request(7, "kick", 8) == nil).toBe(true)
		t.expect(#f.request(1, "open", 1).commands).toBe(3)
		for _, target in { 2, 3, 4 } do
			t.expect(f.request(2, "kick", target).error ~= nil).toBe(true)
		end
		t.expect(f.request(1, "kick", 8).error).toBe("permission")
		t.expect(f.request(3, "permanent", 8).error).toBe("command")
		t.expect(#f.rows).toBe(5)
		t.expect(#f.effects).toBe(0)
	end)
	t.test("RBAC-03 rejoining during audit invalidates the old actor and target", function()
		for _, uid in { 2, 8 } do
			local f = fixture()
			f.replace = uid
			f.confirm(2, f.request(2, "kick", 8).token, 8)
			t.expect(#f.effects).toBe(0)
		end
	end)
	t.test("RBAC-03 confirm binds actor and target, expires after 60 seconds and filters before visibility", function()
		local f = fixture()
		local tok = f.request(2, "kick", 8).token
		t.expect(#f.effects).toBe(0)
		t.expect(f.confirm(4, tok, 8).error).toBe("token")
		f.time += 59
		t.expect(f.confirm(2, tok, 8).text).toBe("done")
		t.expect(f.effects[1].reason).toBe("filtered")
		t.expect(f.rows[2].phase .. f.rows[3].phase).toBe("queuedapplied")
		t.expect(f.rows[2].id).toBe(f.rows[3].id)
		t.expect(f.confirm(2, tok, 8).error).toBe("token")
		local exp = f.request(2, "kick", 8).token
		f.time += 60
		t.expect(f.confirm(2, exp, 8).error ~= nil).toBe(true)
		t.expect(f.confirm(2, f.request(2, "kick", 8).token, 9).error ~= nil).toBe(true)
		t.expect(#f.effects).toBe(1)
	end)
	t.test("RBAC-03 revoked access, outage, departure, cancellation, failure and pause all refuse", function()
		for _, flag in { "pause", "filterDown", "noAudit", "gone", "revoke", "raise", "leave" } do
			local f = fixture()
			local token = f.request(2, "kick", 8).token
			if flag == "gone" then
				f.gone = 8
			elseif flag == "leave" then
				f.leave(2)
			else
				f[flag] = true
			end
			t.expect(f.confirm(2, token, 8).error ~= nil).toBe(true)
			t.expect(#f.effects).toBe(0)
			if flag == "raise" then
				t.expect(f.rows[#f.rows].phase).toBe("failed")
			end
		end
	end)
	t.test("RBAC-01 staff writes stop at each role cap and denial appears in audit", function()
		for i, n in { 30, 20, 60 } do
			local f = fixture()
			local cmd = if i == 1 then "warn" else "kick"
			for _ = 1, n + 1 do
				f.confirm(i, f.request(i, cmd, 9).token, 9)
			end
			t.expect(#f.effects).toBe(n)
			t.expect(f.rows[#f.rows].phase).toBe("refused")
			t.expect(f.rows[#f.rows].note).toBe("hourly cap")
		end
	end)
end
