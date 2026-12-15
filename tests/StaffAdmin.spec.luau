--!strict
local server = game:GetService("ServerScriptService")
return function(t: any)
	local function fixture(): any
		local console = server:FindFirstChild("Admin") :: any
		if not console then
			t.skip("console only in the offline fixture")
		end
		local data = (server :: any).GameData
		local R = require(data.Rbac) :: any
		local owner = next((require(data.StaffConfig) :: any).OWNERS) :: number
		local Kind = require(console.StaffKind) :: any
		local Handler = require(console.Handler) :: any
		local port = (require(data.StorePort) :: any).memory("staff-fixture")
		local w: any = { logs = {}, pings = {}, now = 1800000000, owner = owner }
		w.change = function(uid: number, role: string)
			port.update(R.KEY, function(old: any)
				return R.change(old, owner, uid, role, w.now, "fixture", if old then old.rev else 0)
			end)
		end
		w.change(1, "Admin")
		w.change(2, "Moderator")
		w.change(3, "Helper")
		w.get = function()
			return port.dump().staff
		end
		local ch = {
			staff = port,
			security = port,
			publish = function(m: any)
				table.insert(w.pings, m)
				if w.onPublish then
					return w.onPublish(m)
				end
				return true
			end,
		}
		local n = 0
		local function guid(): string
			n += 1
			return "write-" .. n
		end
		local function now(): number
			return w.now
		end
		local kind = Kind.new(guid, now)
		local Case = require(console.CaseKind) :: any
		local caseKind = Case.new(now, guid)
		w.security = port
		local h = Handler.new({
			defaultChannel = "dev",
			now = now,
			clock = now,
			newId = guid,
			log = function() end,
			warn = function() end,
			reads = { cases = Case.list },
			kind = function(k: string)
				return if k == "staff" then kind elseif k == "confirmCase" then caseKind else nil
			end,
			roleOf = function(p: any)
				local name = R.role(w.get(), p.UserId)
				return if name then { name = name, write = true, live = true } else nil
			end,
			channel = function()
				return ch
			end,
			filter = function()
				return if w.filterDown then nil else "filtered reason"
			end,
			audit = function(a: any, id: string, k: string, p: any, phase: string, why: string?, reason: string?)
				table.insert(
					w.logs,
					{ by = a.userId, id = id, k = k, target = p.target, phase = phase, why = why, reason = reason }
				)
				if phase == "queued" and w.auditFailure then
					return if w.auditFailure == "store" then false else nil
				end
				return true
			end,
			authorize = function(p: any, _channel: string, name: string, k: string?, payload: any, token: string?)
				local r = w.get()
				return Kind.authorize(r, port, p.UserId, R.role(r, p.UserId), name, k, payload, token, w.now)
			end,
		})
		local players: any = {}
		for _, u in { owner, 1, 2, 3 } do
			players[u] = { UserId = u, Name = "fixture" }
			h.join(players[u])
		end
		w.decision = function(u: number, target: number, confirm: boolean)
			return h.handle(
				players[u],
				"preview",
				{ kind = "confirmCase", args = { target = target, caseId = "c1", confirm = confirm } }
			)
		end
		w.list = function(u: number)
			return h.handle(players[u], "cases", { userId = 4 })
		end
		w.preview = function(u: number, target: number, role: string)
			return h.handle(players[u], "preview", { kind = "staff", args = { target = target, role = role } })
		end
		w.commit = function(u: number, p: any)
			return h.handle(
				players[u],
				"commit",
				{ token = p.token, reason = "unfiltered input", target = 2, role = "Admin" }
			)
		end
		return w
	end
	t.test("RBAC-02 a missing queued audit acknowledgement consumes the token without charging or granting", function()
		for _, fault in { "store", "missing" } do
			local w = fixture()
			w.auditFailure = fault
			local p = w.preview(1, 4, "Helper")
			local reply, why = w.commit(1, p)
			t.expect(reply).toBe(nil)
			t.expect(why).toBe("audit unavailable")
			t.expect(w.logs[1].phase).toBe("queued")
			for _, row in w.logs do
				t.expect(row.phase == "applied").toBe(false)
			end
			t.expect(w.security.dump().quota_1).toBe(nil)
			t.expect(w.get().rev).toBe(3)
			t.expect(w.get().members["4"]).toBe(nil)
			t.expect(#w.pings).toBe(0)
			w.auditFailure = nil
			local replay, problem = w.commit(1, p)
			t.expect(replay).toBe(nil)
			t.expect(problem).toBe("no such preview (expired or used)")
			w.now += 3 -- refill one commit after the refused confirmation and its replay
			t.expect(w.commit(1, w.preview(1, 4, "Helper")).rev).toBe(4)
			t.expect(#w.pings).toBe(1)
			t.expect(#w.security.dump().quota_1).toBe(1)
		end
	end)
	t.test(
		"SAFE-09 staff evidence decisions require rank, stable case identity and another preview after races",
		function()
			local w = fixture()
			local logic = require((server :: any).Server.Logic.SuspicionLogic) :: any
			local initial = logic.read(nil)
			initial.cases = { { id = "c1", s = "pet.dupe", t = w.now, r = "record" } }
			initial.cn = 1
			w.security.update("S_4", function()
				return initial
			end)
			t.expect(w.list(3)).toBe(nil)
			t.expect(w.list(2)[1].state).toBe("open")
			t.expect(w.decision(3, 4, true)).toBe(nil)
			t.expect(w.decision(2, 1, true)).toBe(nil)
			local p = w.decision(2, 4, true)
			local stale = w.decision(1, 4, false)
			t.expect(w.commit(2, p).confirmed).toBe(true)
			t.expect(w.commit(1, stale)).toBe(nil)
			local after = logic.read(w.security.dump().S_4)
			t.expect(after.cases[1].confirmedBy).toBe(2)
			t.expect(after.sc).toBe(initial.sc)
			local release = w.decision(1, 4, false)
			t.expect(w.commit(1, release).confirmed).toBe(false)
			t.expect(w.list(1)[1].state).toBe("overturned")
			t.expect(w.security.dump().S_4.cases[1].overturnedBy).toBe(1)
		end
	)
	t.test("RBAC-02 Handler applies only the reviewed grant and shares its filtered audit and revision", function()
		local w = fixture()
		local p = w.preview(1, 4, "Helper")
		t.expect(w.get().rev).toBe(3)
		local result = w.commit(1, p)
		t.expect(result.rev).toBe(4)
		t.expect(w.get().members["4"].r).toBe("Helper")
		t.expect(w.get().members["4"].note).toBe("filtered reason")
		t.expect(w.get().members["2"].r).toBe("Moderator")
		t.expect(w.logs[1].phase).toBe("queued")
		t.expect(w.logs[2].phase).toBe("applied")
		t.expect(w.logs[2].id).toBe(w.logs[1].id)
		t.expect(w.logs[2].reason).toBe("filtered reason")
		t.expect(w.logs[2].target).toBe(4)
		t.expect(w.pings[1].t).toBe("staff")
		t.expect(w.pings[1].rev).toBe(4)
		t.expect(w.commit(1, p)).toBe(nil)
		t.expect(#w.pings).toBe(1)
		t.expect(#w.get().log).toBe(4)
	end)
	t.test("RBAC-01 console grant and revoke matrix checks the committed log, audit and ping", function()
		for rank = 1, 4 do
			for targetRank, targetRole in { "Helper", "Moderator", "Admin" } do
				for _, revoke in { false, true } do
					local w = fixture()
					local actor = ({ 3, 2, 1, w.owner })[rank]
					if revoke then
						w.change(4, targetRole)
					end
					local revision = w.get().rev
					local desired = if revoke then "revoke" else targetRole
					local p = w.preview(actor, 4, desired)
					if rank >= 3 and rank > targetRank then
						local result = w.commit(actor, p)
						t.expect(result.rev).toBe(revision + 1)
						local rec = w.get()
						t.expect(rec.rev).toBe(revision + 1)
						local member = rec.members["4"]
						t.expect(if member then member.r else nil).toBe(if revoke then nil else targetRole)
						local entry = rec.log[#rec.log]
						t.expect(entry.by == actor and entry.u == 4 and entry.to == desired).toBe(true)
						t.expect(entry.from).toBe(if revoke then targetRole else nil)
						t.expect(#w.logs).toBe(2)
						t.expect(w.logs[1].phase).toBe("queued")
						t.expect(w.logs[2].phase).toBe("applied")
						t.expect(w.logs[1].id).toBe(w.logs[2].id)
						t.expect(w.logs[2].by == actor and w.logs[2].target == 4).toBe(true)
						t.expect(#w.pings).toBe(1)
						t.expect(w.pings[1].rev).toBe(rec.rev)
					else
						t.expect(p and p.token).toBe(nil)
						t.expect(w.get().rev).toBe(revision)
						t.expect(#w.pings).toBe(0)
						t.expect(w.logs[1].phase).toBe("refused")
					end
				end
			end
		end
	end)
	t.test("RBAC-02 committed roster precedes the ping and an independent poll observes a missed revoke", function()
		local w = fixture()
		local R = require((server :: any).GameData.Rbac) :: any
		local function now()
			return w.now
		end
		local pushed, polled = R.cache(w.security, now), R.cache(w.security, now)
		local push: any
		local refresh = R.bindRefresh(pushed, function(onPing: any)
			push = onPing
		end, function()
			error("unexpected roster outage")
		end)
		refresh()
		t.expect(polled.refresh()).toBe(true)
		local delivered = true
		w.onPublish = function(m: any)
			assert(m.t == "staff" and w.get().rev == m.rev, "ping must follow the committed revision")
			if delivered then
				push()
			end
			return delivered
		end
		t.expect(w.commit(1, w.preview(1, 4, "Moderator")).pinged).toBe(true)
		t.expect(pushed.role(4)).toBe("Moderator")
		t.expect(polled.role(4)).toBe(nil)
		w.now += 80
		t.expect(polled.refresh()).toBe(true)
		t.expect(polled.role(4)).toBe("Moderator")
		delivered = false
		t.expect(w.commit(1, w.preview(1, 4, "revoke")).pinged).toBe(false)
		t.expect(w.get().members["4"]).toBe(nil)
		t.expect(pushed.role(4)).toBe("Moderator")
		t.expect(polled.role(4)).toBe("Moderator")
		w.now += 80
		refresh()
		t.expect(polled.refresh()).toBe(true)
		t.expect(pushed.role(4)).toBe(nil)
		t.expect(polled.role(4)).toBe(nil)
		t.expect(w.logs[4].phase).toBe("applied")
	end)
	t.test("RBAC-02 Handler refuses peers, self, lower roles and non-owner Admin grants", function()
		local rows: { { any } } = { { 1, 1, "revoke" }, { 1, 4, "Admin" }, { 2, 3, "revoke" }, { 3, 4, "Helper" } }
		for _, row in rows do
			local w = fixture()
			t.expect(w.preview(row[1], row[2], row[3])).toBe(nil)
			t.expect(w.logs[1].phase).toBe("refused")
			t.expect(w.get().rev).toBe(3)
			t.expect(#w.pings).toBe(0)
		end
		local w = fixture()
		t.expect(w.commit(w.owner, w.preview(w.owner, 4, "Admin")).rev).toBe(4)
		t.expect(w.preview(1, 4, "revoke")).toBe(nil)
	end)
	t.test("RBAC-02 Handler refuses stale previews, revocation, filter failure and expired confirms", function()
		for _, fault in { "stale", "revoked", "filter", "expired" } do
			local w = fixture()
			local p = w.preview(1, 4, "Helper")
			if fault == "stale" then
				w.change(5, "Helper")
			elseif fault == "revoked" then
				w.change(1, "revoke")
			elseif fault == "filter" then
				w.filterDown = true
			else
				w.now += 121
			end
			t.expect(w.commit(1, p)).toBe(nil)
			t.expect(w.get().members["4"]).toBe(nil)
			t.expect(#w.pings).toBe(0)
			if fault == "stale" then
				t.expect(w.logs[2].why).toBe("roster changed")
			end
		end
	end)
end
