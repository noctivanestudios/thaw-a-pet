--!strict
-- In-memory ANL-02 witness. All parents and hops come from real evolution plans and trades.
local Shared = game:GetService("ReplicatedStorage").Shared
local Data = game:GetService("ServerScriptService").Server.Data
local Pets = require(Shared.Config.Pets) :: any
local Pet = require(Shared.Logic.PetLogic) :: any
local Economy = require(Shared.Logic.EconomyLogic) :: any
local Pv = require(Data.PetProvenance) :: any
local Journal = require(Data.JournalStore) :: any
local Port = require(Data.StorePort) :: any
local Trade = require(Data.TradeJournal) :: any

return function(display: string?, small: boolean?): any
	local seq = 0
	local function guid(): string
		seq += 1
		return string.format("0badcafe-ebb0-4123-a12b-%012d", seq)
	end
	local now = 1780000000
	local w: any = {
		profiles = {},
		backup = {},
		journal = Port.memory("journal"),
		trades = Port.memory("trades"),
		a = 5010000001,
		b = 5010000002,
		guid = guid,
	}
	local function profile(u: number): any
		if not w.profiles[u] then
			w.profiles[u] =
				{ coins = 0, pets = {}, exhibit = {}, followers = {}, album = {}, stats = {}, pendingTrade = "" }
		end
		return w.profiles[u]
	end
	local function party(u: number, give: { string }): any
		local name = "Player" .. tostring(u)
		return { userId = u, name = if u == w.a and display then display else name, uname = name, give = give }
	end
	local function index(users: { number }, id: string, at: number, state: string): boolean
		for i, u in users do
			assert(Journal.indexTrade(w.journal, u, { id = id, at = at, w = users[3 - i], s = state }), "index")
		end
		return true
	end
	local job = guid()
	local env: any = {
		cap = 500,
		profile = profile,
		now = function()
			return now
		end,
		step = function() end,
		save = function() end,
		budgetOk = function()
			return true
		end,
		discover = function()
			return false
		end,
		meta = function()
			return { job = job, place = 100000000001234, ch = "dev" }
		end,
		value = function(rec: any)
			local sp = Pets.byId[rec.sp]
			return Economy.petIncome(rec, sp), sp.rarity
		end,
		index = function(users: { number }, id: string, at: number)
			return index(users, id, at, "open")
		end,
		savePending = function(users: { number })
			local ok: any = {}
			for _, u in users do
				w.backup[u] = Port.deepCopy(profile(u))
				ok[u] = true
			end
			return ok
		end,
		decide = function(id: string, proposed: any)
			local key = Trade.key(id)
			local ok, prior = w.trades.get(key)
			assert(ok, "read decision")
			if prior then
				return prior.state, prior
			end
			assert(
				w.trades.update(key, function()
					return proposed
				end),
				"write decision"
			)
			return proposed.state, Port.deepCopy(proposed)
		end,
	}
	local function commit(u: number, v: number, give: { string }, take: { string }): any
		now += 7200
		local id = guid()
		local result = Trade.commit(env, id, { party(u, give), party(v, take) })
		assert(result.result == "done", result.reason or "trade")
		index({ u, v }, id, now, "committed")
		return result.ledger
	end
	local species = table.clone(Pets.list)
	table.sort(species, function(a: any, b: any)
		return if #a.id == #b.id then a.id < b.id else #a.id > #b.id
	end)
	local offers: { { string } } = { {}, {} }
	for i, final in { w.a, w.b } do
		for slot = 1, if small then 1 else 6 do
			local n = (i - 1) * 6 + slot
			local holder = 5100000000 + 10 * n
			local s = species[n]
			local parents = {}
			local p = profile(holder)
			for _ = 1, 3 do
				local uid = guid()
				table.insert(parents, uid)
				p.pets[uid] = {
					id = uid,
					sp = s.id,
					zn = s.biome,
					sz = 1.1,
					stars = 1,
					va = "normal",
					sk = 4,
					src = "thaw",
					at = now,
				}
			end
			local plan, why = Pet.planEvolve(p, parents, nil)
			assert(plan, why or "evolution")
			for _, uid in plan.ids do
				p.pets[uid] = nil
			end
			local pet = plan.result
			local id = guid()
			pet.id, pet.at, pet.src, pet.zn = id, now, "evolve", s.biome
			pet.pv = Pv.origin("evolve", now, s.biome, job, plan.ids)
			p.pets[id] = pet
			for hop = 1, 6 do
				local target = if hop == 6 then final else holder + 1
				commit(holder, target, { id }, {})
				holder = target
			end
			table.insert(offers[i], id)
		end
	end
	w.ledger = commit(w.a, w.b, offers[1], offers[2])
	w.now = now
	w.read = function(id: string): any
		local ok, record = w.trades.get(Trade.key(id))
		assert(ok, "ledger read")
		return record
	end
	return w
end
