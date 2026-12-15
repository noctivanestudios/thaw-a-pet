--!strict
local Data = game:GetService("ServerScriptService").Server.Data
local S = require(Data.Sanctions) :: any
local Port = require(Data.StorePort) :: any
local B = require(Data.BanLogic) :: any
return function(t: any)
	t.test("SAFE-10 ladder escalates, automatic paths stop at restriction", function()
		t.expect(S.next(nil, false, 0)).toBe("note")
		t.expect(S.next("warn", false, 0)).toBe("restrict72")
		t.expect(S.next("warn", false, 1)).toBe("week")
		for _, step in { "restrict72", "restrict7", "hold", "day", "week", "month", "permanent" } do
			t.expect(S.next(step, true, 14)).toBe("restrict72")
		end
	end)
	t.test(
		"SAFE-10 platform config rejects malformed durations, references, missing appeals and oversized batches",
		function()
			local function cfg(ids: any, d: number): any
				return S.config(ids, d, "c4", "review", "the test form")
			end
			local ids = {}
			for i = 1, 50 do
				table.insert(ids, i)
			end
			local value = cfg(ids, -1)
			t.expect(#value.UserIds == 50 and value.Duration == -1 and value.ApplyToUniverse).toBe(true)
			t.expect(value.ExcludeAltAccounts and not value.ApplyDeviceBlock).toBe(true)
			t.expect(value.PrivateReason).toBe("c4 | review")
			t.expect(#value.DisplayReason <= 400).toBe(true)
			table.insert(ids, 51)
			t.expect(cfg(ids, 10) == nil and cfg({ 1, 1 }, 10) == nil and cfg({}, 10) == nil).toBe(true)
			for _, d in { 0, -2, 0.5, math.huge, 0 / 0 } do
				t.expect(cfg({ 1 }, d) == nil).toBe(true)
			end
			t.expect(S.config({ 1 }, 5, "c1", "trade", "") == nil).toBe(true)
			t.expect(S.config({ 1 }, 5, "person", "trade", "support") == nil).toBe(true)
		end
	)
	t.test("RBAC-02 shared writer never shortens active bans and survives acknowledgement loss", function()
		for _, dur in { 0, 86400 * 7 } do
			local p = Port.memory("ban")
			local original = p.update
			p.update = function(key: string, transform: any, uid: number): boolean
				original(key, transform, uid)
				return original(key, transform, uid)
			end
			local saved = S.record(p, 10, 12, "reason", dur, 100, "r1", false)
			t.expect(saved.replayed).toBe(true)
			local changed, why = S.record(p, 10, 14, "other", 60, 110, "r2", false)
			t.expect(changed == nil and why == "existing ban").toBe(true)
			local row = p.dump()[B.key(10)]
			t.expect(#row.history == 1 and B.banned(row, 171)).toBe(true)
			local lifted = S.record(p, 10, 12, "lifted", 0, 180, "r3", true)
			t.expect(lifted.replayed).toBe(true)
			t.expect(S.record(p, 10, 12, "reason", dur, 100, "r1", false) == nil).toBe(true)
			t.expect(B.banned(p.dump()[B.key(10)], 181)).toBe(false)
		end
	end)
end
