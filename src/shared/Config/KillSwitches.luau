--!strict
-- Kill switches (GAME_SPEC §4 Security "Containment: kill switches", spec rev 166, R49; SAFE-05). The ids an
-- admin (or the owner on Creator Hub) can pause, their kind and fail rule, and the propagation timings.
-- Logic/KillLogic holds the rules, Systems/KillSwitch applies them on every game server, Data/KillStore
-- writes the record from the admin place. Nothing here is secret: the switch state itself never leaves the
-- server (players only see a short neutral notice when they use a paused path).
--
-- Spec rev 168 (coordinator 2026-12-10): the daily reward is removed, so `daily` and `src.Daily` are not
-- switches; a stored or configured `daily` is an unknown id and is ignored.
-- Spec rev 173 (R27): the pet acts `flight` and `stun` (CAT-05, CAT-06) are switches of kind "act": silent and
-- fail-open. Nothing the player asked for is refused and no toast is sent; the escape code asks
-- `Systems/KillSwitch.isOn(id)` before a take-off or a stun tell and listens to `onChanged` to end a running
-- stun at once (a flight in the air lands as planned). Before the first read they are off (fail-open).

local KillSwitches = {}

KillSwitches.VERSION = 1
KillSwitches.KEY = "kill" -- the record's key in ThawPet_<channel>_LiveOps_v1 and the mirror's key in ThawPet_<channel>_Live
KillSwitches.CONFIG_KEY = "killswitch" -- ConfigService JSON key (owner, Creator Hub; can only pause)
KillSwitches.PING = "kill" -- MessagingService message type on the channel's ops topic

export type Kind = "mechanic" | "source" | "act"
-- `silent`: never a refusal or a toast (rev 173 pet acts); a paused act only stops new starts.
export type Switch = { id: string, kind: Kind, label: string, failClosed: boolean, silent: boolean? }

-- Order is the admin screen's order.
KillSwitches.LIST = {
	{ id = "trade", kind = "mechanic", label = "Trading (invite, offer, confirm)", failClosed = true },
	{ id = "tradeVouchers", kind = "mechanic", label = "Voucher trades (when vouchers ship)", failClosed = true },
	{ id = "release", kind = "mechanic", label = "Release pets", failClosed = false },
	{ id = "evolve", kind = "mechanic", label = "Evolve pets", failClosed = false },
	{ id = "rename", kind = "mechanic", label = "Rename pets", failClosed = false },
	{ id = "shop", kind = "mechanic", label = "Shop prompts (receipts are always granted)", failClosed = false },
	{ id = "voucherUse", kind = "mechanic", label = "Use vouchers (when vouchers ship)", failClosed = false },
	{ id = "vipDaily", kind = "mechanic", label = "VIP daily claim", failClosed = false },
	{ id = "staffInGame", kind = "mechanic", label = "In-game staff commands (RBAC-03)", failClosed = false },
	{ id = "flight", kind = "act", label = "Pet act: flight (CAT-05; silent)", failClosed = false, silent = true },
	{ id = "stun", kind = "act", label = "Pet act: stun (CAT-06; silent)", failClosed = false, silent = true },
	{ id = "src.Catch", kind = "source", label = "Coins: catches", failClosed = false },
	{ id = "src.Income", kind = "source", label = "Coins: exhibit income", failClosed = false },
	{ id = "src.CoreIce", kind = "source", label = "Coins: Core Ice", failClosed = false },
	{ id = "src.GreatIce", kind = "source", label = "Coins: Great Ice", failClosed = false },
	{ id = "src.Comet", kind = "source", label = "Coins: comets", failClosed = false },
	{ id = "src.Milestone", kind = "source", label = "Coins: milestones and achievements", failClosed = false },
	{ id = "src.VipDaily", kind = "source", label = "Coins: VIP daily", failClosed = false },
} :: { Switch }

KillSwitches.byId = {} :: { [string]: Switch }
for _, s in KillSwitches.LIST do
	KillSwitches.byId[s.id] = s
end

-- Wallet source type (Analytics.SOURCES) -> its switch. A source not listed here is never withheld.
KillSwitches.INCOME = {
	Catch = "src.Catch",
	Income = "src.Income",
	CoreIce = "src.CoreIce",
	GreatIce = "src.GreatIce",
	Comet = "src.Comet",
	Milestone = "src.Milestone",
	VipDaily = "src.VipDaily",
} :: { [string]: string }

-- Never switchable: a paid receipt is always processed (Roblox redelivers an unresolved one; §4 Shop).
KillSwitches.NEVER = {
	CoinPack = true,
	["src.CoinPack"] = true,
	receipts = true,
	receipt = true,
} :: { [string]: boolean }

KillSwitches.REASON_MIN = 5
KillSwitches.REASON_MAX = 200
KillSwitches.MAX_SECONDS = 30 * 86400 -- the longest timed switch (untilAt); longer pauses are untimed
KillSwitches.SCOPE_ALL = "all"
KillSwitches.SCOPE_MAX = 64 -- characters of a JobId scope

-- Propagation (§4 Security "Live in seconds"): the writer stores the record, then the mirror, then pings.
KillSwitches.MIRROR_POLL = 8 -- leave two seconds of the 10 s delivery budget for scheduling and the read
KillSwitches.RECORD_POLL = 60 -- s between reads of the DataStore record (+ up to RECORD_JITTER)
KillSwitches.RECORD_JITTER = 20
KillSwitches.PING_DELAY_MIN = 0.5 -- s of random delay before re-reading after a ping (servers spread out)
KillSwitches.PING_DELAY_MAX = 3
KillSwitches.MIRROR_EXPIRY = 3888000 -- s: the MemoryStore maximum (45 days); every write renews it
KillSwitches.CONFIG_RETRY = { 2, 5, 10, 20, 30, 60 } -- s between failed config loads (the last repeats)

return KillSwitches
