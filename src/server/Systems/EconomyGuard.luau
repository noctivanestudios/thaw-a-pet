--!strict
-- Server-only journal observer. No additional network requests or persistent writes.
local Logic = require(script.Parent.Parent.Logic.EconomyGuardLogic)
local Suspicion = require(script.Parent.Suspicion)
local Guard = {}

type Watch = {
	checks: Logic.Checks,
	debit: any?,
	day: number?,
	expected: { [string]: boolean },
	since: number,
	catches: number,
	profile: any,
}
local active: { [Player]: Watch } = {}
local seconds: { [number]: { at: number, sums: { [string]: number }, credited: { [number]: boolean } } } = {}

local function owners(pets: any): { [string]: boolean }
	local ids: { [string]: boolean } = {}
	for id in pets do
		ids[id] = true
	end
	return ids
end
function Guard.join(player: Player, profile: any, now: number)
	active[player] =
		{ profile = profile, expected = owners(profile.pets), since = now, catches = 0, checks = Logic.window() }
end

function Guard.debit(player: Player, debit: any?)
	local st = active[player]
	if st then
		st.debit = debit
	end
end

function Guard.credit(player: Player, now: number, kind: string, sku: string, amount: number, ref: string?)
	local st = active[player]
	if not st then
		return
	end
	local day = math.floor(now / 86400)
	local verified = false
	if kind == "CoinPack" then
		local debit = st.debit
		st.debit = nil
		verified = Logic.matchesDebit(st.profile, debit, sku, amount, ref)
	end
	Logic.credit(st.checks, kind, sku, amount, ref, st.day == day, verified)
	if kind == "VipDaily" then
		st.day = day
	end
	local slot = now % 60
	local bucket = seconds[slot]
	if not bucket or bucket.at ~= now then
		seconds[slot] = { at = now, sums = {}, credited = {} }
	end
	seconds[slot].credited[player.UserId] = true
	local sums = seconds[slot].sums
	sums[kind] = (sums[kind] or 0) + amount
end

function Guard.window(player: Player, event: any)
	local st = active[player]
	if not st then
		return
	end
	local checks = st.checks
	st.checks = Logic.window()
	for signal, ref in Logic.check(event.d, checks) do
		Suspicion.signal(player, signal, { ref = `{event.t} {ref}` })
	end
end

function Guard.pet(player: Player, kind: string, data: any)
	local st = active[player]
	if not st or not data or type(data.id) ~= "string" then
		return
	end
	if kind == "petIn" then
		st.expected[data.id] = true
		if data.src == "thaw" then
			st.catches += 1
		end
	elseif kind == "petOut" then
		st.expected[data.id] = nil
	end
end

function Guard.poll(player: Player, now: number, leaving: boolean)
	local st = active[player]
	if not st then
		return
	end
	if leaving or now - st.since >= 60 then
		local mismatch = Logic.petMismatch(st.expected, st.profile.pets, st.catches)
		if mismatch then
			Suspicion.signal(player, "econ.pets", { ref = `{st.since} {mismatch}` })
			st.expected = owners(st.profile.pets)
		end
		st.catches = 0
		st.since = now
	end
	if leaving then
		active[player] = nil
	end
end

function Guard.heartbeat(now: number): any
	local sums: { [string]: number } = {}
	-- Count an account once across reconnects. Its credits and model both
	-- stay visible until the last contributing second rolls out.
	local accounts: { [number]: boolean } = {}
	for player in active do
		accounts[player.UserId] = true
	end
	for _, bucket in seconds do
		if now - bucket.at < 60 and now >= bucket.at then
			for uid in bucket.credited do
				accounts[uid] = true
			end
			for kind, amount in bucket.sums do
				sums[kind] = (sums[kind] or 0) + amount
			end
		end
	end
	local population = 0
	for _ in accounts do
		population += 1
	end
	return { sums = sums, cap = Logic.model.minute, population = population }
end
return Guard
