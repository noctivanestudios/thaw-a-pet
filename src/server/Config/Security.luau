--!strict
-- Detection: suspicion signals and score (GAME_SPEC §4 Security "Detection: signals and score", spec rev 166,
-- R49; rev 169 adds the hard signal `item.drift`; SAFE-03; design and table in docs/notes/ANTICHEAT-RBAC-166.md
-- 4.1). Server only (ServerScriptService): the weights, caps and thresholds are never replicated, so a client
-- cannot read how far it may go. Logic/SuspicionLogic applies them; Systems/Suspicion feeds the signals.
-- Every number here can be overridden without a restart by the experience config JSON key `security_tuning`
-- (SuspicionLogic.tune validates it; an invalid value is ignored and logged). Never a ban on a signal: the
-- score only marks tiers (watch, review, restrict); enforcement is SAFE-06 and SAFE-10 and always ends with a
-- human for bans.

local Security = {}

export type Signal = {
	cat: string, -- category: net | move | thaw | catch | econ | trade
	w: number, -- points per occurrence
	cap: number, -- most points this signal adds per CAP_WINDOW s (rolling)
	hard: boolean?, -- opens a case (SAFE-09) and asks for the asset to be frozen (SAFE-06)
}

-- The signal taxonomy (note 4.1). Hard signals add 50 each (rev 166); `item.drift` is rev 169's (INV-02).
Security.SIGNALS = {
	["net.args"] = { cat = "net", w = 1, cap = 5 }, -- Guard `args` refusal (old clients can send stale shapes)
	["net.flood"] = { cat = "net", w = 3, cap = 9 }, -- FLOOD_WINDOWS rate windows of one remote in FLOOD_SPAN s
	["net.forge"] = { cat = "net", w = 4, cap = 12 }, -- a handler refusal of class forge
	["move.return"] = { cat = "move", w = 2, cap = 10 }, -- R21 return (3 failed checks in 5 s)
	["move.teleport"] = { cat = "move", w = 6, cap = 18 }, -- one sample over TELEPORT_FACTOR x its budget
	["thaw.replay"] = { cat = "thaw", w = 1, cap = 5 }, -- more than REPLAY_LIMIT replay corrections in REPLAY_SPAN s
	["thaw.rate"] = { cat = "thaw", w = 6, cap = 18 }, -- beam time past the real time (RATE_EXCESS s in RATE_SPAN)
	["catch.reach"] = { cat = "catch", w = 3, cap = 9 }, -- in net range with no ground within reach (REACH_HOLD s)
	["econ.rate"] = { cat = "econ", w = 10, cap = 20 }, -- SAFE-04: a Coins window over 1.5x its model ceiling
	["econ.pets"] = { cat = "econ", w = 10, cap = 20 }, -- SAFE-04: pets in over the catch model
	["econ.drift"] = { cat = "econ", w = 50, cap = 50, hard = true }, -- SAFE-04: a window that does not reconcile
	["econ.impossible"] = { cat = "econ", w = 50, cap = 50, hard = true }, -- SAFE-04: over 3x, or one add over a cap
	["trade.anomaly"] = { cat = "trade", w = 50, cap = 50, hard = true }, -- a given pet gone at apply (Trade)
	["pet.dupe"] = { cat = "trade", w = 50, cap = 50, hard = true }, -- SAFE-07: registry hop mismatch
	["item.drift"] = { cat = "econ", w = 50, cap = 50, hard = true }, -- rev 169 INV-02: a stack over its counters
} :: { [string]: Signal }

-- Categories in a fixed order (records, QA).
Security.CATEGORIES = { "net", "move", "thaw", "catch", "econ", "trade" }

-- Categories under the lag rules: not counted while the ping is over PING_MAX (or was, LAG_HOLD s ago), for
-- SPAWN_GRACE s after a spawn, respawn or server move, or during a server hitch.
Security.LAG_CATEGORIES = { move = true, thaw = true } :: { [string]: boolean }

-- Score and tiers -----------------------------------------------------------------------------------------
Security.HALF_LIFE_DAYS = 7 -- the score halves in 7 days
Security.TIERS = { watch = 20, review = 50, restrict = 100 }
Security.TIER_ORDER = { "none", "watch", "review", "restrict" }
Security.RESTRICT_CATEGORIES = 2 -- restrict also needs signals from this many categories ...
Security.RESTRICT_SESSIONS = 2 -- ... in this many sessions
-- A category counts for restrict while its decayed points are at least this (one net.args counts 7 days).
Security.CATEGORY_MIN = 0.5
-- A session counts for restrict while its newest scored signal is at most this old (two half-lives).
Security.SESSION_DAYS = 14
Security.CAP_WINDOW = 600 -- s: "per 10 minutes", rolling
-- Restrict's 72 h trade restriction is applied by SAFE-06/SAFE-10 only when this is on (note §13 risk 8:
-- measured on the review list before automatic restriction is turned on for prod). SAFE-03 records the tier
-- and the ban-wave candidate either way.
Security.AUTO_RESTRICT = false

-- Lag rules (note 4.1 "False-positive safety") ---------------------------------------------------------------
Security.PING_MAX = 0.35 -- s: Player:GetNetworkPing() (round trip)
Security.LAG_HOLD = 5 -- s a ping over PING_MAX keeps holding (reports from a stall arrive after it)
Security.SPAWN_GRACE = 10 -- s after a spawn, respawn or server move (Movement.sincePlaced)
Security.HITCH_FRAME = 0.25 -- s: a server frame this long is a hitch ...
Security.HITCH_HOLD = 3 -- ... and holds this many s after it ended

-- Detectors (Systems/Suspicion; SuspicionLogic.burst / excess / reach / teleport) --------------------------
Security.FLOOD_WINDOWS = 3 -- aggregated rate windows of one remote (Net/RateLimit.DROP_WINDOW) ...
Security.FLOOD_SPAN = 60 -- ... within this many s
Security.TELEPORT_FACTOR = 4 -- a sample's move over this x (MoveLogic.cap + the sample's refill)
-- Thaw replay corrections (Systems/Ice: the server's replay disagreed with a report it took): more than
-- REPLAY_LIMIT in REPLAY_SPAN s. Guard refusals (stale, error) are never counted here.
Security.REPLAY_REASONS = { scaled = true, drift = true } :: { [string]: boolean }
Security.REPLAY_LIMIT = 30
Security.REPLAY_SPAN = 60
-- Beam time a player's reports claimed past what the server's bank held (TraceLogic.replay scaled it):
-- more than RATE_EXCESS s within RATE_SPAN s. A stall over the bank (Trace.BANK_MAX 3 s) adds its excess
-- once; a doubled beam clock adds about 1 s every second.
Security.RATE_EXCESS = 6
Security.RATE_SPAN = 60
-- Catch reach: the owner's validated position within the net radius (horizontal) of their runner with no
-- ground within CatchLogic.STAND + JUMP_REACH below, for this many s in a row (a fall takes well under 1 s).
Security.REACH_HOLD = 3

-- Persistence (ThawPet_<channel>_Security_v1) ---------------------------------------------------------------
Security.RECORD_VERSION = 1
Security.KEY_PREFIX = "S_" -- S_<UserId>
Security.REVIEW_KEY = "review"
Security.WRITE_GAP = 60 -- s: at most one S_ write per player per minute
Security.SHUTDOWN_WAIT = 25 -- s: keep headroom inside the server close deadline
Security.LEAVE_MOVE = 5 -- points added since the last write that make a leave write
Security.LOG_MAX = 50 -- newest scored signals kept (and every hard one)
Security.CASES_MAX = 20 -- cases per record (SAFE-09)
Security.SESSIONS_MAX = 8 -- sessions with scored signals kept
-- Sessions that wrote (key, number, newest merged event): a session's number is handed out inside the
-- write's UpdateAsync from its key (server JobId + join time + a counter), so two joins that read the same
-- record never share a number, and a write retried after an unclear failure never merges an event twice.
Security.KEYS_MAX = 8
Security.KEY_MAX = 64 -- characters of a session key
Security.REF_MAX = 40 -- characters of a signal's reference (remote:reason, a trade id, a pet uid: a GUID is 36-38)
Security.REVIEW_MAX = 500 -- review list entries (newest kept)
Security.REVIEW_DAYS = 30 -- review list entries older than this are pruned
Security.QUEUE_MAX = 100 -- signals held per player until the record has been read

-- Live tuning ---------------------------------------------------------------------------------------------
Security.CONFIG_KEY = "security_tuning" -- ConfigService JSON key
Security.CONFIG_RETRY = { 10, 30, 60 } -- s between attempts to load the experience config

-- What a `security_tuning` value may set, with its bounds (SuspicionLogic.tune; anything else is invalid).
Security.TUNABLE = {
	halfLifeDays = { min = 0.5, max = 90 },
	restrictCategories = { min = 1, max = 6, int = true },
	restrictSessions = { min = 1, max = 10, int = true },
	pingMax = { min = 0.05, max = 5 },
	spawnGrace = { min = 0, max = 60 },
	autoRestrict = { bool = true },
} :: { [string]: { min: number?, max: number?, int: boolean?, bool: boolean? } }
Security.WEIGHT_MAX = 200
Security.CAP_MAX = 500
Security.TIER_MAX = 10000

return Security
