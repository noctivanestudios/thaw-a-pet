--!strict
-- One wrapper for AnalyticsService (GAME_SPEC §12, CORE-10). Every event name is checked against the
-- spec lists below, so a typo is refused (and warned in Studio) instead of creating a stray event.
-- Events only record on published servers, so Studio also prints each accepted payload as
-- "[analytics] ...". Calls into AnalyticsService are pcall-guarded. Tests swap the backend.

local AnalyticsService = game:GetService("AnalyticsService")
local RunService = game:GetService("RunService")

local Analytics = {}

local IS_STUDIO = RunService:IsStudio()

-- Onboarding funnel "FTUE", strictly ordered (§12). Roblox counts a skipped earlier step as done,
-- so `funnel` logs every step up to the reached one, each once per player. Rev 63 (FTU-01): FirstPet
-- is the first catch (the pet follows), SecondPet the second (it goes on show and income starts);
-- FirstCatch was folded into FirstPet.
Analytics.FUNNEL = {
	"Spawned",
	"IceTargeted",
	"TraceStarted",
	"TraceCompleted",
	"FirstPet",
	"SecondPet",
	"FirstUpgrade",
	"SecondZone",
}

-- Custom events (§12). Optional or unordered beats (Core Ice, trade, purchase) live here.
Analytics.CUSTOM = {
	TitleUnlocked = true,
	WeatherChanged = true,
	PetCaught = true,
	CatchRefrozen = true,
	NewSpecies = true,
	ZoneUnlocked = true,
	HeaterBought = true,
	CoreIceJoined = true,
	CoreIceRewarded = true,
	CometClaimed = true,
	TradeCompleted = true,
	EvolveDone = true,
	PurchaseConfirmed = true,
	VoucherDiscount = true,
	VoucherTraded = true,
	EarnedItemUsed = true,
	-- rev 128 (§10, §12): a receipt of a retired product (Starter Pack, Thaw Charge) resolved with nothing
	-- granted (value = Robux spent, field = the product key; Systems/Purchases)
	PurchaseRetired = true,
	ThawRejected = true,
	SparkBest = true, -- rev 39 (R26): a species' best Spark grade went up (value = the grade 1..9)
	-- Pet meta (rev 55, §12; Systems/Bonuses)
	HuddleRevealed = true, -- (id, stage "half" | "complete"): once per huddle and stage
	HuddleShown = true, -- (id): first time active in a session
	BonusSnapshot = true, -- capped totals and the applied skills, once per session at leave
	-- Trade agent (trade security audit M3): a committed trade found a given pet already gone at
	-- apply time (value = how many; field = the trade id). Must never fire; any hit is investigated.
	TradeAnomaly = true,
	-- ZON-07 (R31, §12 rev 39): a helper earned the co-thaw reward (value = the class's order, fields =
	-- zone, class)
	CoThawHelped = true,
	-- Spawns agent, RAR-01 (rev 55, §12): a Legendary-or-rarer shared block or Core Ice reward (value =
	-- its tier, fields zone, tier, class), and the rolls that fell to an open tier while their tier
	-- rested, summed per zone and tier every 10 minutes (value = the count, fields zone, tier)
	RareSpawn = true,
	RareRested = true,
	-- OVH-02 (R43, §12 rev 106; replaces rev 39's OverdriveUsed and OverdriveOverheat): beam seconds in
	-- a power mode (value = seconds, field = mode), at leave, one per mode used (Systems/Power)
	ThawModes = true,
	-- OVH-01 (R42, §12 rev 106): an overheat (value = the attempt's progress %, fields zone, class, mode),
	-- and a crack in zones 2-8 with a meter (value = the attempt's peak meter %, fields zone, mode, class)
	ThawOverheat = true,
	ThawHeat = true,
	-- ACH-01 (R28, §12 rev 111; replaces ZON-03's FieldNoteDone): a tier done (value = the tier; fields
	-- id, scope zone / general / secret, zone index or "0"), a chain secret's step (value = the step;
	-- field id; SEC-01) and the worn style at leave (fields beam look or "heater", decor shown, title)
	AchievementDone = true,
	SecretStep = true,
	StyleSnapshot = true,
	-- FOL-06 (spec rev 133, §12): a pet build applied from the Pets panel (value = the build's pets in place;
	-- fields kind "follow" | "base", the build 1..3, the build's pets left out: gone, in a trade or beyond
	-- the slots; Systems/Loadouts)
	LoadoutApplied = true,
	-- SCAR-04 (R46, §12 spec rev 147): the Heartwood opened for this player, once (value = species found;
	-- fields the Overworld set's size, play hours rounded down; Systems/Zones)
	HeartwoodOpened = true,
	-- COR-02 (spec rev 147, §12): one per Core Ice event at its end (value = seconds from the rise;
	-- fields the participants at the end, outcome "cracked" | "faded"; Systems/CoreIce)
	CoreIceEnd = true,
	-- spec rev 156 (R12, §12): a Core Ice contributor on the per-account cooldown got no reward (value =
	-- seconds of cooldown left at the rise; Systems/CoreIce). Its rate against the rewards shows hopping
	CoreIceRested = true,
	-- SCAR-06 (R47, §12 spec rev 147; Systems/GreatIce): the rise (value = eligible players in the Heartwood;
	-- fields n set for, lines per layer), the end once per event (value = seconds from the rise; fields the
	-- participants at the end, phases done, outcome "cracked" | "sunk") and one per rewarded melter (value =
	-- share %; fields kind "full" | "coins", reason "ok" | "presence" | "cap" | "share")
	GreatIceRise = true,
	GreatIceEnd = true,
	GreatIceReward = true,
	-- spec rev 150 (R13, §12): a player stood at the next zone's frost barrier (or asked to unlock it) while its
	-- species gate was short, once per player, zone and reason a session (value = species found; fields zone
	-- id, reason "species" (Coins in hand) | "both" (Coins short too), the gate's count; Systems/Zones)
	ZoneGateBlocked = true,
	-- spec rev 150 (R8, §12): at leave, the share of the session's play time under active play (value = %;
	-- fields the session's minutes, the zones unlocked; Systems/Activity), once eligible (Amber Quarry)
	ActivePlay = true,
	-- spec rev 153 (§4 Hazards, §12): the Radiant Scar's molten pool killed a player, once per character
	-- (value = seconds in the pool; fields the hazard's kind "moltenPool", the zone id; Systems/Hazards)
	HazardDeath = true,
} :: { [string]: boolean }

-- Economy transaction types (§12): Roblox allows 20 per experience; these are 16 (spec rev 168: the
-- source Daily went with the daily reward).
Analytics.SOURCES = {
	Catch = true,
	Income = true,
	CoreIce = true,
	GreatIce = true, -- SCAR-06 (R47, spec rev 147): the Great Ice Coins (sku "reward")
	Comet = true,
	Milestone = true,
	VipDaily = true,
	CoinPack = true,
} :: { [string]: boolean }
Analytics.SINKS = {
	Heater = true,
	Beam = true,
	Boots = true,
	Net = true,
	Slot = true,
	Zone = true,
	Bestiary = true, -- ALB-01 research levels (GAME_SPEC §4 Bestiary)
	Tool = true, -- OVH-03 (rev 106, R44): the tool rows Cooling, Overheat Limit; 16 types in all
} :: { [string]: boolean }
Analytics.CURRENCY = "Coins"

local stepIndex: { [string]: number } = {}
for i, name in Analytics.FUNNEL do
	stepIndex[name] = i
end

export type Backend = {
	onboarding: (player: Player, step: number, name: string) -> boolean?, -- false: the call failed
	economy: (
		player: Player,
		flow: "source" | "sink",
		currency: string,
		amount: number,
		balance: number,
		transactionType: string,
		sku: string
	) -> (),
	custom: (player: Player, name: string, value: number, fields: { [string]: string }?) -> (),
}

local FIELD_KEYS = {
	Enum.AnalyticsCustomFieldKeys.CustomField01.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField02.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField03.Name,
}

-- The last AnalyticsService error (nil when every call went through); tests read it.
Analytics.lastError = nil :: string?

local function call(fn: () -> ...any): boolean
	local ok: boolean, err: any = pcall(fn)
	if not ok then
		Analytics.lastError = tostring(err)
		if IS_STUDIO then
			warn(`[analytics] {err}`)
		end
	end
	return ok
end

local robloxBackend: Backend = {
	onboarding = function(player, step, name)
		return call(function()
			AnalyticsService:LogOnboardingFunnelStepEvent(player, step, name)
		end)
	end,
	economy = function(player, flow, currency, amount, balance, transactionType, sku)
		call(function()
			local flowType = if flow == "source"
				then Enum.AnalyticsEconomyFlowType.Source
				else Enum.AnalyticsEconomyFlowType.Sink
			AnalyticsService:LogEconomyEvent(player, flowType, currency, amount, balance, transactionType, sku)
		end)
	end,
	custom = function(player, name, value, fields)
		call(function()
			AnalyticsService:LogCustomEvent(player, name, value, fields)
		end)
	end,
}

local backend: Backend = robloxBackend

-- Tests pass a recorder; nil restores AnalyticsService.
function Analytics.setBackend(b: Backend?)
	backend = b or robloxBackend
end

local function log(text: string)
	if IS_STUDIO then
		print(`[analytics] {text}`)
	end
end

local function refuse(what: string): boolean
	if IS_STUDIO then
		warn(`[analytics] refused {what}`)
	end
	return false
end

local function finitePositive(n: any): boolean
	return type(n) == "number" and n == n and n > 0 and n ~= math.huge
end

-- Logs the funnel up to `step`, each step once per player, in order. `progress` is the player's
-- saved `profile.ftue` (its `step` is the highest logged index). Returns true if it logged anything.
function Analytics.funnel(player: Player, step: string, progress: { step: number }): boolean
	local index = stepIndex[step]
	if not index then
		return refuse(`funnel step {step}`)
	end
	local from = progress.step
	if index <= from then
		return false
	end
	-- the saved cursor only moves past steps that were accepted; a failed step is retried the next
	-- time the player reaches this or a later step
	for i = from + 1, index do
		local name = Analytics.FUNNEL[i]
		log(`funnel {name} ({i})`)
		if backend.onboarding(player, i, name) == false then
			return false
		end
		progress.step = i
	end
	return true
end

-- flow "source" | "sink"; transactionType from SOURCES / SINKS; sku names the item (rarity, tier, slot).
function Analytics.economy(
	player: Player,
	flow: "source" | "sink",
	amount: number,
	balance: number,
	transactionType: string,
	sku: string
): boolean
	local list = if flow == "source" then Analytics.SOURCES else Analytics.SINKS
	if not list[transactionType] then
		return refuse(`economy {flow} type {transactionType}`)
	end
	if not finitePositive(amount) or type(balance) ~= "number" or balance ~= balance then
		return false
	end
	log(`economy {flow} {Analytics.CURRENCY} {amount} -> {balance} ({transactionType}/{sku})`)
	backend.economy(player, flow, Analytics.CURRENCY, amount, balance, transactionType, sku)
	return true
end

function Analytics.voucher(player: Player, flow: "source" | "sink", balance: number, key: string)
	pcall(backend.economy, player, flow, "Vouchers", 1, balance, if flow == "source" then "IAP" else "Redeem", key)
end

-- Up to three string fields (Roblox custom fields 01..03).
function Analytics.custom(player: Player, name: string, value: number?, fields: { string }?): boolean
	if not Analytics.CUSTOM[name] then
		return refuse(`custom event {name}`)
	end
	local dict: { [string]: string }? = nil
	if fields then
		local d: { [string]: string } = {}
		for i, v in fields do
			if i > 3 then
				break
			end
			d[FIELD_KEYS[i]] = string.sub(tostring(v), 1, 50)
		end
		dict = d
	end
	local v = if type(value) == "number" and value == value then value else 1
	log(`custom {name} value={v} fields={if fields then table.concat(fields, ",") else ""}`)
	backend.custom(player, name, v, dict)
	return true
end

function Analytics.voucherTraded(
	player: Player,
	given: { [string]: number },
	received: { [string]: number },
	gift: boolean
)
	local out, inc = 0, 0
	local keys: { string } = {}
	for k, n in given do
		out += n
		table.insert(keys, k)
	end
	for _, n in received do
		inc += n
	end
	if out + inc == 0 then
		return
	end
	table.sort(keys)
	Analytics.custom(
		player,
		"VoucherTraded",
		out,
		{ if #keys == 0 then "none" else table.concat(keys, ","), tostring(inc), if gift then "gift" else "swap" }
	)
end

return Analytics
