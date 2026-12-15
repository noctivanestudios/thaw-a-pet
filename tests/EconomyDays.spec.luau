--!strict
local Data = game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Data")
local Days = require(Data:WaitForChild("EconomyDays")) :: any
local Journal = require(Data:WaitForChild("JournalLogic")) :: any
local Store = require(Data:WaitForChild("StorePort")) :: any

return function(t: any)
	t.test("SAFE-08 spend followed by income at the exact wallet cap never creates an unexplained coin", function()
		local cap = 2 ^ 53 - 1
		local w = Journal.addCoins(nil, 61, "sink", 2, "Zone", "gate", cap - 2)
		Journal.addCoins(w, 62, "source", 2, "Income", "", cap)
		local closed = Journal.closeCoins(w)
		t.expect(Days.drift(closed.d)).toBe(0)
		closed.d.bal -= 1
		t.expect(Days.drift(closed.d)).toBe(-1)
		closed.d.b0 -= 2
		t.expect(Days.drift(closed.d)).toBe(1)
	end)
	t.test("SAFE-08 all source and sink types fit and round-trip without rounding", function()
		local v = nil :: any
		for i = 1, 35 do
			local rows = {}
			local d: any = { b0 = 9007199254740991, bal = 9007199254740991, inn = {}, out = {} }
			for _, k in
				{ "Income", "Catch", "Milestone", "VipDaily", "CoreIce", "GreatIce", "Comet", "CoinPack", "Admin" }
			do
				d.inn[k] = 1234567890123
			end
			for _, k in { "Zone", "Heater", "Beam", "Boots", "Net", "Slot", "Bestiary", "Tool", "Admin" } do
				d.out[k] = 1234567890123
			end
			Days.add(rows, { t = 1700000000 + i * 86400, d = d })
			v = Days.encode(Days.merge(Days.decode(v), 725, string.rep("a", 34) .. tostring(i), rows))
		end
		t.expect(Journal.size(v) < 12288).toBe(true)
		local r = Days.decode(v).days[35]
		t.expect(r.b0).toBe(9007199254740991)
		t.expect(r.inn.Comet).toBe(1234567890123)
		t.expect(r.out.Bestiary).toBe(1234567890123)
		t.expect(r.drift).toBe(0)
	end)
	t.test("SAFE-08 same-second reconnect preserves adjacent balances in either write order", function()
		local a, b = {}, {}
		Days.add(a, { t = 60, d = { b0 = 98, bal = 100, inn = { Income = 2 } } })
		Days.add(b, { t = 60, d = { b0 = 100, bal = 102, inn = { Income = 2 } } })
		for _, pair in { { a, b }, { b, a } } do
			local v = Days.merge(Days.merge(nil, 1, "a", pair[1]), 1, "b", pair[2])
			t.expect(v.days[1].b0).toBe(98)
			t.expect(v.days[1].bal).toBe(102)
		end
	end)
	t.test("SAFE-08 25 upgrades retain every debit", function()
		local a = nil :: any
		for i = 1, 25 do
			a = Journal.addCoins(a, 120 + i, "sink", 1, "Beam", tostring(i), 100 - i)
		end
		local d = Journal.closeCoins(a).d
		t.expect(d.out.Beam).toBe(25)
		t.expect(Days.drift(d)).toBe(0)
	end)
	t.test("SAFE-08 40 UTC days, 35 retained, retry, privacy and byte budget", function()
		local port = Store.memory("economy-test")
		local key = Days.key(725)
		t.expect(key).toBe("E_725")
		for i = 1, 40 do
			local rows = {}
			for j = 0, 1 do
				Days.add(rows, {
					t = i * 86400 + j * 60,
					d = {
						b0 = i + j,
						bal = i + j + 1,
						inn = {
							Income = 41233,
							Catch = 30,
							Milestone = 1,
							CoreIce = 3,
							VipDaily = 2,
							Comet = 1,
							GreatIce = 2,
							CoinPack = 30,
						},
						out = { ["Zone:A"] = 41300, ["Zone:B"] = 1 },
					},
				})
			end
			for _ = 1, 2 do
				t.expect(port.update(key, function(old: any)
					return Days.merge(old, 725, string.rep("a", 33) .. tostring(i), rows)
				end, 725)).toBe(true)
			end
		end
		local ok, v = port.get(key)
		t.expect(ok).toBe(true)
		t.expect(v.u).toBe(725)
		t.expect(#v.days).toBe(35)
		t.expect(v.days[35].day).toBe(6)
		t.expect(v.days[1].day).toBe(40)
		t.expect(v.days[1].n).toBe(2)
		t.expect(v.days[1].drift).toBe(0)
		t.expect(v.days[1].out.Zone).toBe(82602)
		t.expect(Journal.size(v) < 12288).toBe(true)
	end)
	t.test("SAFE-08 delayed leave, immutable transform, drift and old pages", function()
		local latest, early = {}, {}
		Days.add(latest, { t = 180, d = { b0 = 100, bal = 104, inn = { Catch = 4 } } })
		Days.add(early, { t = 60, d = { b0 = 10, bal = 100, inn = { Catch = 4 } } })
		local old = Days.merge(nil, 1, "a", latest)
		local v = Days.merge(old, 1, "b", early)
		t.expect(old.days[1].n).toBe(1)
		t.expect(v.days[1].b0).toBe(10)
		t.expect(v.days[1].bal).toBe(104)
		t.expect(v.days[1].drift).toBe(1)
		t.expect(Days.drift({ bal = 100 })).toBe(nil)
	end)
end
