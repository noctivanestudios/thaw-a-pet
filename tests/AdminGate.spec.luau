--!strict
-- ADM-01 and ADM-04 (spec rev 164): the admin console's access gate (Data/AdminGate). Only allowlisted
-- UserIds have a role; writes need the write role, live data needs the live role and the typed word LIVE
-- (to switch, and again at every commit); a write is a preview token that is single use, bound to the
-- admin and the channel, and expires; every commit needs a typed reason; requests are rate limited per
-- admin and class; argument helpers refuse NaN, fractions and out-of-range values.
-- Runs offline: lune run tools/sim/run_specs.luau AdminGate.spec

local ServerScriptService = game:GetService("ServerScriptService")

local AdminGate =
	require(ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("AdminGate")) :: any

local OWNER, READER, NOBODY = 1001, 1002, 1003
local ALLOW = {
	[OWNER] = { name = "owner", write = true, live = true },
	[READER] = { name = "reader", write = false, live = false },
}

return function(t: any)
	t.test("ADM-01: only allowlisted UserIds have a role", function()
		t.expect(AdminGate.role(ALLOW, OWNER).name).toBe("owner")
		t.expect(AdminGate.role(ALLOW, NOBODY)).toBe(nil)
		t.expect(AdminGate.role(ALLOW, 0 / 0)).toBe(nil)
		t.expect(AdminGate.role(ALLOW, -1)).toBe(nil)
		t.expect(AdminGate.role(ALLOW, "1001")).toBe(nil)
		t.expect(AdminGate.role(ALLOW, 1001.5)).toBe(nil)
	end)

	t.test("ADM-01: reads for every admin, writes for the write role, live writes for the live role", function()
		local owner, reader = ALLOW[OWNER], ALLOW[READER]
		t.expect(AdminGate.permits(nil, "profile", nil, "dev")).toBe(false)
		t.expect(AdminGate.permits(reader, "profile", nil, "dev")).toBe(true)
		t.expect(AdminGate.permits(reader, "journal", nil, "prod")).toBe(true)
		t.expect((AdminGate.permits(reader, "preview", "act", "dev"))).toBe(false)
		t.expect(AdminGate.permits(owner, "preview", "act", "dev")).toBe(true)
		t.expect(AdminGate.permits(owner, "preview", "opAdd", "prod")).toBe(true)
		t.expect((AdminGate.permits(owner, "preview", "dropTables", "dev"))).toBe(false)
		t.expect((AdminGate.permits(owner, "nosuchrequest", nil, "dev"))).toBe(false)
		t.expect((AdminGate.permits(owner, "profile", nil, "staging"))).toBe(false)
		local devWriter = { name = "dev", write = true, live = false }
		t.expect((AdminGate.permits(devWriter, "preview", "act", "prod"))).toBe(false)
		t.expect((AdminGate.permits(devWriter, "commit", nil, "prod"))).toBe(false)
	end)

	t.test("ADM-04: switching to live data needs the live role and the typed word", function()
		local owner, reader = ALLOW[OWNER], ALLOW[READER]
		t.expect(AdminGate.channelSwitch(owner, "dev", nil)).toBe(true)
		t.expect((AdminGate.channelSwitch(owner, "prod", "live"))).toBe(false)
		t.expect(AdminGate.channelSwitch(owner, "prod", "LIVE")).toBe(true)
		t.expect((AdminGate.channelSwitch(reader, "prod", "LIVE"))).toBe(false)
		t.expect((AdminGate.channelSwitch(owner, "other", "LIVE"))).toBe(false)
	end)

	t.test("ADM-04: every commit needs a typed reason, and LIVE again on live data", function()
		t.expect((AdminGate.commitOk("dev", "", nil))).toBe(false)
		t.expect((AdminGate.commitOk("dev", "oops", nil))).toBe(false)
		t.expect(AdminGate.commitOk("dev", "refund for a lost pet", nil)).toBe(true)
		t.expect((AdminGate.commitOk("dev", string.rep("r", 201), nil))).toBe(false)
		t.expect((AdminGate.commitOk("prod", "refund for a lost pet", nil))).toBe(false)
		t.expect(AdminGate.commitOk("prod", "refund for a lost pet", "LIVE")).toBe(true)
	end)

	t.test("ADM-04: preview tokens are single use, per admin and channel, and expire", function()
		local tokens: { [string]: any } = {}
		AdminGate.issue(tokens, "tok1", OWNER, "dev", "act", { x = 1 }, 1000)
		t.expect((AdminGate.consume(tokens, "tok1", READER, "dev", 1001))).toBe(nil) -- not theirs
		AdminGate.issue(tokens, "tok1", OWNER, "dev", "act", { x = 1 }, 1000)
		t.expect((AdminGate.consume(tokens, "tok1", OWNER, "prod", 1001))).toBe(nil) -- channel changed
		AdminGate.issue(tokens, "tok1", OWNER, "dev", "act", { x = 1 }, 1000)
		local p = AdminGate.consume(tokens, "tok1", OWNER, "dev", 1001)
		t.expect(p.payload.x).toBe(1)
		t.expect(p.kind).toBe("act")
		t.expect((AdminGate.consume(tokens, "tok1", OWNER, "dev", 1002))).toBe(nil) -- used
		AdminGate.issue(tokens, "tok2", OWNER, "dev", "act", {}, 1000)
		t.expect((AdminGate.consume(tokens, "tok2", OWNER, "dev", 1000 + AdminGate.TOKEN_TTL))).toBe(nil)
		-- a new preview replaces the admin's last one
		AdminGate.issue(tokens, "a", OWNER, "dev", "act", {}, 2000)
		AdminGate.issue(tokens, "b", OWNER, "dev", "ban", {}, 2001)
		t.expect(tokens.a).toBe(nil)
		t.expect(tokens.b ~= nil).toBe(true)
		t.expect((AdminGate.consume(tokens, 42, OWNER, "dev", 2002))).toBe(nil)
	end)

	t.test("ADM-04: requests are rate limited per admin and class", function()
		local buckets = {}
		local okCount = 0
		for _ = 1, 20 do
			if AdminGate.allow(buckets, OWNER, "commit", 100) then
				okCount += 1
			end
		end
		t.expect(okCount).toBe(AdminGate.RATES.commit[2])
		t.expect(AdminGate.allow(buckets, OWNER, "commit", 100.5)).toBe(false)
		t.expect(AdminGate.allow(buckets, OWNER, "commit", 104)).toBe(true) -- refilled
		t.expect(AdminGate.allow(buckets, READER, "commit", 100)).toBe(true) -- another admin
		local reads = 0
		for _ = 1, 30 do
			if AdminGate.allow(buckets, OWNER, "read", 200) then
				reads += 1
			end
		end
		t.expect(reads).toBe(AdminGate.RATES.read[2])
		t.expect(AdminGate.class("preview")).toBe("preview")
		t.expect(AdminGate.class("commit")).toBe("commit")
		t.expect(AdminGate.class("journal")).toBe("read")
	end)

	t.test("ADM-04: argument helpers refuse NaN, fractions, out-of-range and wrong types", function()
		t.expect(AdminGate.userId(12094198501)).toBe(12094198501)
		t.expect(AdminGate.userId(0)).toBe(nil)
		t.expect(AdminGate.userId(0 / 0)).toBe(nil)
		t.expect(AdminGate.userId(1.5)).toBe(nil)
		t.expect(AdminGate.userId("5")).toBe(nil)
		t.expect(AdminGate.int(5, 1, 10)).toBe(5)
		t.expect(AdminGate.int(11, 1, 10)).toBe(nil)
		t.expect(AdminGate.int(math.huge, 1, 10)).toBe(nil)
		t.expect(AdminGate.text("abc", 1, 3)).toBe("abc")
		t.expect(AdminGate.text("abcd", 1, 3)).toBe(nil)
		t.expect(AdminGate.reasonOk("valid reason")).toBe(true)
	end)
end
