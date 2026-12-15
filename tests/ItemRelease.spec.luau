--!strict
-- INV-02. Explicit item release must stay scoped to the reviewed case.
local Data = game:GetService("ServerScriptService").Server.Data
local Migrate = require(Data.Migrate)
local Actions = require(Data.AdminActions) :: any
local Security = require(Data.ItemSecurity)
local Items = require(game:GetService("ReplicatedStorage").Shared.Logic.VoucherLogic)

local function fixture(): (any, any)
	local p: any = { version = 6 }
	Migrate.run(p)
	Migrate.sanitize(p)
	assert(Items.add(p, "incomeRush", "paid", 3), "paid fixture")
	local function change(on: boolean, caseId: string?, auditId: string): any
		return Actions.apply(p, {
			k = "freeze",
			scope = "item",
			sku = "incomeRush",
			origin = "paid",
			n = if on then 1 else 0,
			on = on,
			caseId = caseId,
		}, { now = 100, auditId = auditId, reason = "reviewed paid item" })
	end
	assert(change(true, "c7", "seed").ok, "seed initial review")
	return p, change
end

return function(t: any)
	t.test("INV-02 an explicit release cannot clear a newer trade anomaly on the same paid stack", function()
		local p, change = fixture()
		t.expect(change(false, "c7", "first-lift").ok).toBe(true)
		assert(Security.anomaly(p, "incomeRush", 2, "new-trade", 110), "replacement review")
		local before = table.clone(p.sec.items["paid:incomeRush"])
		t.expect(before.c).toBe("new-trade")
		t.expect(before.n).toBe(2)
		local stale = change(false, "c7", "late-lift")
		t.expect(stale.ok).toBe(false)
		t.expect(p.sec.items["paid:incomeRush"]).toEqual(before)
		t.expect(Items.tradable(p, "incomeRush", 120)).toBe(1)
		t.expect(change(false, "new-trade", "current-lift").ok).toBe(true)
		t.expect(Items.tradable(p, "incomeRush", 120)).toBe(3)
	end)

	t.test("INV-02 an immediate staff release without a case ID uses an independent audit ID", function()
		local p, change = fixture()
		t.expect(change(false, nil, "staff-lift").ok).toBe(true)
		t.expect(p.sec.items["paid:incomeRush"]).toBe(nil)
		t.expect(p.vouchers.incomeRush).toBe(3)
	end)
end
