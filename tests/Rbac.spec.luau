--!strict
local Data = game:GetService("ServerScriptService").Server.Data
local R = require(Data.Rbac) :: any
local owner = next((require(Data.StaffConfig) :: any).OWNERS) :: number
local Port = require(Data.StorePort) :: any
local function roster(): any
	local rec = R.empty()
	for i, r in { "Admin", "Moderator", "Helper" } do
		rec = R.change(rec, owner, i, r, 1, "fixture", rec.rev)
	end
	return rec
end
return function(t: any)
	t.test("RBAC-01 missing acknowledgement after roster write never repeats a grant", function()
		local rec = R.change(roster(), owner, 4, "Helper", 5, "test grant", 3, "op1")
		local nextRec = R.change(rec, owner, 4, "revoke", 6, "test revoke", 4, "op2")
		local retry, why = R.change(nextRec, owner, 4, "Helper", 7, "test grant", 3, "op1")
		t.expect(retry == nil and why == "recorded").toBe(true)
		t.expect(nextRec.members["4"] == nil and #nextRec.log == 5).toBe(true)
		local _, issue = R.change(nextRec, owner, 4, "Admin", 7, "test grant", 3, "op1")
		t.expect(issue).toBe("request mismatch")
	end)
	t.test("RBAC-01 every role on both surfaces, unknown commands and staff targets", function()
		local cases: { { any } } = {
			{ 1, 1, "summary warn" },
			{ 1, 0, "spectate" },
			{ 2, 2, "events kick freeze shortBan" },
			{ 3, 3, "longBan killLocal kill announce" },
			{ 0, 3, "permanent unban wave act revert rollback recovery liveops staff" },
			{ 0, 2, "confirmCase" },
			{ 0, 4, "grantAdmin tune" },
			{ 0, 1, "prod" },
			{ 0, 0, "unregistered" },
		}
		for i, role in { "Helper", "Moderator", "Admin", "Owner" } do
			for j, surface in { "game", "place" } do
				for _, row in cases do
					for cmd in string.gmatch(row[3], "%w+") do
						t.expect((R.can(role, surface, cmd, 1, 4, nil))).toBe(row[j] > 0 and i >= row[j])
					end
				end
				t.expect((R.can(role, surface, "warn", 1, 1, nil))).toBe(false)
				t.expect((R.can(role, surface, "warn", 1, 2, role))).toBe(false)
				t.expect((R.can(role, surface, "warn", 1, 2, "Owner"))).toBe(false)
			end
		end
	end)
	t.test("RBAC-01 grants enforce rank, immutable root, revision and bounded roster", function()
		local rec = roster()
		t.expect(R.role(rec, owner)).toBe("Owner")
		t.expect(R.change(rec, owner, owner, "revoke", 2, "reason", 3) == nil).toBe(true)
		t.expect(R.change(rec, 1, 2, "Admin", 2, "reason", 3) == nil).toBe(true)
		t.expect(R.change(rec, 2, 3, "revoke", 2, "reason", 3) == nil).toBe(true)
		t.expect(R.change(rec, 1, 2, "revoke", 2, "reason", 2) == nil).toBe(true)
		local removed = R.change(rec, 1, 2, "revoke", 2, "reason", 3)
		t.expect(R.role(removed, 2) == nil).toBe(true)
		t.expect(R.role(rec, 2)).toBe("Moderator")
		t.expect(R.role(R.change(removed, 1, 2, "Moderator", 3, "reason", 4), 2)).toBe("Moderator")
		for i = 4, 100 do
			rec = R.change(rec, owner, i, "Helper", i, "reason", rec.rev)
		end
		t.expect(#rec.log).toBe(50)
		t.expect(R.change(rec, owner, 101, "Helper", 101, "reason", rec.rev) == nil).toBe(true)
	end)
	t.test("RBAC-01 configured rolling limits survive a second server, expire and exempt owner", function()
		local port = Port.memory("staff-test")
		for i, role in { "Helper", "Moderator", "Admin", "Owner" } do
			local limit = ({ 30, 20, 60, 75 })[i]
			local cmd = if i == 2 then "kick" else "warn"
			if i == 2 then
				for n = 1, 25 do
					t.expect((R.charge(port, i, role, "warn", 1, "w" .. tostring(n)))).toBe(true)
				end
			end
			for n = 1, limit do
				t.expect((R.charge(port, i, role, cmd, 1, tostring(n)))).toBe(true)
			end
			t.expect((R.charge(port, i, role, cmd, 2, "1"))).toBe(true)
			t.expect((R.charge(port, i, role, cmd, 3600, "new"))).toBe(i == 4)
			t.expect((R.charge(port, i, role, cmd, 3601, "new"))).toBe(true)
		end
	end)
	t.test("RBAC-01 cold failure, revocation during a read, and lost notification fallback", function()
		local p = Port.memory("roster")
		local now = 10
		local ping = function()
			error("not subscribed")
		end
		local during = false
		local errors = 0
		local function change(uid: number)
			p.update("staff", function(rec: any)
				return R.change(rec, owner, uid, "revoke", now, "withdraw", rec.rev)
			end)
		end
		local source = table.clone(p)
		source.get = function(key: string)
			local ok, value = p.get(key)
			if during then
				during = false
				change(2)
				ping()
			end
			return ok, value
		end
		local c = R.cache(source, function()
			return now
		end)
		local poll = R.bindRefresh(c, function(fn: any)
			ping = fn
		end, function()
			errors += 1
		end)
		p.update("staff", roster)
		p.failNext(1)
		poll()
		t.expect(errors).toBe(1)
		t.expect(c.role(owner)).toBe("Owner")
		t.expect(c.role(1)).toBe(nil)
		poll()
		t.expect(c.role(2)).toBe("Moderator")
		now += 1
		during = true
		ping()
		t.expect(c.role(2)).toBe(nil)
		t.expect(c.role(3)).toBe("Helper")
		change(3)
		now += 75
		poll()
		t.expect(c.role(3)).toBe(nil)
		t.expect(c.role(1)).toBe("Admin")
	end)
	t.test("RBAC-01 refresh, revoke, stale port and recovery", function()
		local p = Port.memory("staff-test")
		local now = 0
		local cache = R.cache(p, function()
			return now
		end)
		t.expect(cache.role(1) == nil).toBe(true)
		t.expect(cache.role(owner)).toBe("Owner")
		local rec = roster()
		p.update("staff", function()
			return rec
		end)
		t.expect(cache.refresh()).toBe(true)
		t.expect(cache.role(1)).toBe("Admin")
		now = 599
		p.failNext(1)
		t.expect(cache.refresh()).toBe(false)
		t.expect(cache.role(2)).toBe("Moderator")
		now = 600
		t.expect(cache.role(2) == nil).toBe(true)
		t.expect(cache.role(owner)).toBe("Owner")
		p.update("staff", function()
			return R.change(rec, 1, 2, "revoke", now, "reason", rec.rev)
		end)
		t.expect(cache.refresh()).toBe(true)
		t.expect(cache.role(2) == nil).toBe(true)
		t.expect(cache.role(1)).toBe("Admin")
	end)
end
