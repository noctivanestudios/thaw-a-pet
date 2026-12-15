--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Data = game:GetService("ServerScriptService").Server.Data
local Logic = Shared.Logic
local Trade = require(Logic.TradeLogic) :: any
local Pet = require(Logic.PetLogic) :: any
local Place = require(Logic.PlaceLogic) :: any
local Exhibit = require(Logic.ExhibitLogic) :: any
local Economy = require(Logic.EconomyLogic) :: any
local Freeze = require(Logic.FreezeLogic) :: any
local Voucher = require(Logic.VoucherLogic) :: any
local Migrate = require(Data.Migrate) :: any
local Provenance = require(Data.PetProvenance) :: any
local Actions = require(Data.AdminActions) :: any
local Species = require(Shared.Config.Pets) :: any
local function fresh(): any
	local p: any = { version = 6, sec = { items = {} }, pets = {} }
	for _, uid in { "a", "b", "c" } do
		p.pets[uid] = { id = uid, sp = Species.list[1].id, sz = 1, va = "normal", stars = 1, sk = 5, at = 7 }
	end
	Migrate.run(p)
	return p
end
local function review(p: any, act: any, reason: string?): any
	act.k = "freeze"
	return Actions.apply(p, act, {
		now = 80,
		newId = function()
			return "id"
		end,
		reason = reason,
		auditId = "case-a",
	})
end
return function(t: any)
	t.test("SAFE-06 v6 backfill is repeatable, preserves vouchers and rejects corrupt security state", function()
		local p = fresh()
		t.expect(p.version).toBe(7)
		t.expect(p.sec.items ~= nil).toBe(true)
		t.expect(p.pets.a.pv.t).toBe(7)
		p.pets.a.at = 98
		Migrate.run(p)
		t.expect(p.pets.a.pv.t).toBe(7)
		t.expect(p.pets.a.pv.o).toBe("legacy")
		p.sec = "bad"
		t.expect((pcall(Migrate.run, p))).toBe(false)
	end)
	t.test(
		"SAFE-06 freeze protects both parent positions, offer and bulk release but not show, follow or income",
		function()
			local p = fresh()
			local r = p.pets.a
			local sp = Species.byId[r.sp]
			local income = Economy.petIncome(r, sp)
			t.expect(income > 0).toBe(true)
			t.expect(Pet.planEvolve(p, { "b", "a", "c" }) ~= nil).toBe(true)
			t.expect(review(p, { scope = "pet", uid = "a", on = true }, "verify trade").ok).toBe(true)
			t.expect(Trade.offerBlock(p, "a")).toBe("locked")
			t.expect(Pet.evolvePicks(p.pets, "a").reason).toBe("Under review")
			t.expect(Pet.evolvePicks(p.pets, "b").lockedMatches).toBe(0)
			t.expect((Pet.planEvolve(p, { "b", "a", "c" })) == nil).toBe(true)
			t.expect((Pet.planEvolve(p, { "a", "b", "c" })) == nil).toBe(true)
			local plan = Pet.planRelease(p.pets, { "a", "b" }, Pet.guards(p))
			t.expect(plan.keptBy.locked).toBe(1)
			t.expect(plan.ids[1]).toBe("b")
			t.expect(Economy.petIncome(r, sp)).toBe(income)
			t.expect((Place.follow(p, "a"))).toBe(true)
			Place.unfollow(p, "a")
			p.exhibit = Exhibit.place(p.exhibit, "a", 1)
			t.expect(Place.slotOf(p, "a") ~= nil).toBe(true)
			local public = Provenance.publicPets(p.pets)
			t.expect(public.a.fz).toBe(true)
			t.expect(public.a.pv == nil).toBe(true)
			t.expect(r.fz.c).toBe("case-a")
			local unlock = { scope = "pet", uid = "a", on = false }
			for _, why in { "", "four", "      ", string.rep("x", 201) } do
				t.expect(review(p, unlock, why).ok).toBe(false)
			end
			t.expect(review(p, unlock, "clear").ok).toBe(true)
			t.expect(Trade.offerBlock(p, "a") == nil).toBe(true)
		end
	)
	t.test("SAFE-06 trade-only, hold, expiry and concurrent hard signals", function()
		local p = fresh()
		local act = { scope = "account", on = true }
		t.expect(review(p, act, "check").ok).toBe(true)
		t.expect((Trade.checkOffer(p, {}))).toBe(false)
		t.expect(Trade.checkVouchers(p, {}, 81)).toBe("locked")
		t.expect(Pet.planEvolve(p, { "a", "b", "c" }) ~= nil).toBe(true)
		t.expect(review(p, { scope = "account", on = true, hold = true, caseId = "hold1" }, "check").ok).toBe(true)
		t.expect(review(p, act, "automatic alert").ok).toBe(false)
		t.expect(p.sec.tradeBlock.c).toBe("hold1")
		t.expect(Freeze.held(p, 81)).toBe(true)
		t.expect(Pet.planRelease(p.pets, { "a" }, Pet.guards(p)) == nil).toBe(true)
		t.expect(Pet.planEvolve(p, { "a", "b", "c" }) == nil).toBe(true)
		p.sec.tradeBlock.untilAt = 99
		t.expect(Freeze.blocked(p, 98)).toBe(true)
		t.expect(Freeze.held(p, 99)).toBe(false)
		t.expect(Voucher.frozen(p, "income", "paid")).toBe(0)
		t.expect((Trade.checkOffer(p, { "a" }))).toBe(true)
	end)
	t.test("SAFE-04 quarantine before repair and never thaw a staff freeze during sanitization", function()
		local p = fresh()
		p.pets.a.sk = 999
		p.pets.b.sz = math.huge
		p.pets.c.fz = { r = "staff", at = 7 }
		p.pets.c.stars = -2
		Migrate.sanitize(p)
		t.expect(p.pets.a.fz.r).toBe("invalid")
		t.expect(p.pets.b.sz).toBe(1)
		t.expect(p.pets.b.fz.r).toBe("invalid")
		t.expect(p.pets.c.fz.r).toBe("staff")
		t.expect(p.pets.c.stars).toBe(1)
	end)
end
