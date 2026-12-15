--!strict
-- The only door from a client into the server. Every remote has one contract (Net/Contracts: rate, burst,
-- argument specs, refusal classes; spec rev 166, SAFE-01). Guard.on / Guard.onInvoke connect a remote's
-- handler behind its per-player token bucket, its argument specs and a pcall; Guard.start refuses the
-- server-to-client remotes a client fires. A handler returns (ok, reason?): a refusal is logged as
-- `ActionRejected <remote> <reason>` and, unless the reason is marked quiet, sent to the client as a toast so
-- no request is dropped silently (RLT lesson F1). Every refusal reaches the Guard.onReject hooks with its
-- class (Contracts.classOf: stale, forge, args, rate, paused, error), which Detection (SAFE-03) consumes.
-- Calls over the rate limit are aggregated before the rejection hooks run (audit A9, `rateDrop`).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Net = require(game:GetService("ReplicatedStorage").Shared.Net)
local RateLimit = require(script.Parent.RateLimit)
local Validate = require(script.Parent.Validate)
local Contracts = require(script.Parent.Contracts)

local Guard = {}

export type Handler = (player: Player, ...any) -> (boolean?, string?)
-- A RemoteFunction handler: the answer, or (nil, reason) for a refusal the hooks should hear.
export type InvokeHandler = (player: Player, ...any) -> (any, string?)

-- Reasons the client does not need a toast for (spam, stale state the UI already reflects).
local QUIET: { [string]: boolean } = {
	rate = true,
	args = true,
	stale = true,
	quiet = true,
	-- rev 69 trace replay: the client re-syncs (traceSync) or picks the face again; no toast while tracing
	face = true,
	layer = true,
	moved = true, -- R21 movement check failed: the update is skipped, the server may return the player
	-- Seams block (ZON-05, ZON-09): the client draws the shell and the dim lines, the replay melted
	-- nothing there; no toast while tracing (counted for QA and ThawRejected)
	shell = true,
	rite = true,
	-- OVH-02 (R43): a power mode that is not unlocked (PowerSet, the trace reports): the client never
	-- offers one, so only a stale or forged call meets it; counted for ThawRejected, no toast
	power = true,
	-- OVH-01 (R42): TraceBegin on a block in the player's overheat cooldown (rev 128: no Thaw Charge); the client
	-- shows the draining ring on that block instead of a toast (§8); counted for ThawRejected
	cooldown = true,
}

-- Remotes whose quiet refusals still reach the client, as a `reject` with `quiet = true` (no toast, no
-- sound: HudController and FeedbackController skip it): a contract's `notifyQuiet` (Net/Contracts). Spec
-- rev 160 (fix/thaw-face-desync): a TraceBegin refused for a quiet reason (`face`, `rate`, `cooldown`,
-- `args`, ...) told the client nothing, so its Thaw focus melted locally for 5 s
-- (BeamController.CONFIRM_WAIT) that never counted and then threw the player out.
local function tellsQuiet(remote: string): boolean
	local contract = Contracts.REMOTES[remote]
	return contract ~= nil and contract.notifyQuiet == true
end

-- How a remote's pipeline listens: a RemoteFunction's OnServerInvoke, an UnreliableRemoteEvent's or a
-- RemoteEvent's OnServerEvent. Guard asks the transport for exactly this binding (the offline harness
-- records it; Codex test review 2026-12-10 #12).
export type Binding = "invoke" | "unreliable" | "event"

function Guard.bindingOf(contract: Contracts.Contract): Binding
	if contract.kind == "function" then
		return "invoke"
	end
	return if contract.unreliable then "unreliable" else "event"
end

-- Where pipelines listen and where refusals reach the client: the remotes in ReplicatedStorage.Remotes by
-- default. tests/SecurityContract.spec swaps in a double offline (Guard.setTransport) to drive every
-- contract's pipeline without the engine. `listen` raises when it cannot bind (a missing remote): the
-- remote then stays unregistered (Guard.missing).
export type Transport = {
	listen: (name: string, binding: Binding, pipeline: (Player, ...any) -> ...any) -> (),
	notify: (player: Player, payload: { [string]: any }) -> (),
	log: (line: string) -> (), -- `ActionRejected ...` lines (QA and the engine tests read them)
}

local transport: Transport = {
	listen = function(name: string, binding: Binding, pipeline: (Player, ...any) -> ...any)
		if binding == "invoke" then
			Net.func(name).OnServerInvoke = pipeline
		elseif binding == "unreliable" then
			Net.unreliable(name).OnServerEvent:Connect(pipeline)
		else
			Net.event(name).OnServerEvent:Connect(pipeline)
		end
	end,
	notify = function(player: Player, payload: { [string]: any })
		Net.event("Notify"):FireClient(player, "reject", payload)
	end,
	log = function(line: string)
		print(line)
	end,
}

-- Every bound pipeline by remote name (Guard.dispatch, Guard.invoke), and its counts: `passed` the token
-- bucket, `handled` reached the handler (after the argument specs and, for a RemoteFunction, the busy check).
-- A name is recorded only once its transport bound it (Codex test review 2026-12-10 #4: a bind failure
-- used to look registered).
local pipelines: { [string]: (Player, ...any) -> ...any } = {}
local kinds: { [string]: Contracts.Kind } = {}
local stats: { [string]: { passed: number, handled: number } } = {}
-- RemoteFunctions in flight per player: a second call of the same function while the first still runs
-- (GetProfile waits for the profile load) is answered nil and refused "busy" (stale), silently.
local busy: { [Player]: { [string]: boolean } } = {}

function Guard.setTransport(t: Transport)
	assert(not RunService:IsRunning(), "Guard.setTransport is for offline tests")
	assert(next(pipelines) == nil, "Guard.setTransport must come before any registration")
	transport = t
end

-- Runs `fn` with refusals neither logged nor sent to clients; the hooks still hear every one, and handler
-- errors and unclassified reasons still warn. tests/SecurityFuzz.spec sends thousands of refused calls in
-- one run. `sinks` (optional) receive what would have been logged or sent (the engine tests read the
-- argument detail and the client payload). Returns pcall's (ok, error).
export type Sinks = {
	log: ((line: string) -> ())?,
	notify: ((player: Player, payload: { [string]: any }) -> ())?,
}

function Guard.muted(fn: () -> (), sinks: Sinks?): (boolean, any)
	local saved = transport
	local quiet: Transport = {
		listen = saved.listen,
		notify = if sinks and sinks.notify then sinks.notify else function() end,
		log = if sinks and sinks.log then sinks.log else function() end,
	}
	transport = quiet
	local ok, err = pcall(fn :: any)
	transport = saved
	return ok, err
end

-- A hook gets (player, remote, reason, count, class): `count` is how many refusals this call stands for
-- (1, or more for aggregated rate drops; audit A9), `class` its Contracts class. Returns a function that
-- removes the hook.
export type RejectHook = (Player, string, string, number, Contracts.Class) -> ()
local rejectHooks: { RejectHook } = {}

function Guard.onReject(callback: RejectHook): () -> ()
	table.insert(rejectHooks, callback)
	return function()
		local i = table.find(rejectHooks, callback)
		if i then
			table.remove(rejectHooks, i)
		end
	end
end

-- SAFE-03 (Detection, `net.flood`): `fn(player, remote)` each time a player's over-limit calls of one remote
-- open an aggregated drop window (RateLimit.drop), so a flood counts its windows, not its calls. Returns a
-- function that removes the hook.
export type WindowHook = (Player, string) -> ()
local windowHooks: { WindowHook } = {}

function Guard.onRateWindow(callback: WindowHook): () -> ()
	table.insert(windowHooks, callback)
	return function()
		local i = table.find(windowHooks, callback)
		if i then
			table.remove(windowHooks, i)
		end
	end
end

-- Refusal reasons no contract classifies ("<remote> <reason>"): counted as "error" (never scored) and
-- warned once each; tests/SecurityFuzz.spec requires none.
local unclassified: { [string]: boolean } = {}

function Guard.classOf(remote: string, reason: string): Contracts.Class
	local class = Contracts.classOf(remote, reason)
	if class then
		return class :: Contracts.Class
	end
	local key = `{remote} {reason}`
	if not unclassified[key] then
		unclassified[key] = true
		warn(`[Guard] unclassified refusal "{key}" (counted as error: classify it in Net/Contracts)`)
	end
	return "error"
end

function Guard.unclassified(): { string }
	local out = {}
	for key in unclassified do
		table.insert(out, key)
	end
	table.sort(out)
	return out
end

-- `detail` (optional): more fields for the client's `reject` payload, from the remote's echo (Guard.on):
-- e.g. TraceBegin's block id, so a client acts only on the refusal of the block it asked for (review
-- 2026-12-08 low 7). `remote` and `reason` are never overwritten. `silent`: the client is not told
-- (RemoteFunctions answer nil themselves; server-to-client remotes a client fired).
local function reject(
	player: Player,
	remote: string,
	reason: string,
	count: number?,
	detail: { [string]: any }?,
	silent: boolean?
)
	local quiet = QUIET[reason] == true
	if not silent and (not quiet or tellsQuiet(remote)) then
		if not quiet then
			transport.log(`ActionRejected {remote} {reason} ({player.Name})`)
		end
		local payload: { [string]: any } = { remote = remote, reason = reason, quiet = if quiet then true else nil }
		if detail then
			for k, v in detail do
				if payload[k] == nil then
					payload[k] = v
				end
			end
		end
		transport.notify(player, payload)
	end
	local n = count or 1
	local class = Guard.classOf(remote, reason)
	for _, hook in rejectHooks do
		task.spawn(hook :: any, player, remote, reason, n, class)
	end
end
Guard.reject = reject

-- Over-limit calls (Codex audit A9): a flood used to run every rejection hook once per call. The
-- drops of one player and remote are aggregated (RateLimit.drop): the first of a window notifies the
-- hooks at once, the rest of that window together once when it ends, so the logs QA and the engine
-- tests read still count every drop. `detail` (the dropped call's echo) goes with the first, the one
-- refusal that stands for that call (spec rev 160: a client matches a TraceBegin refusal to its focus
-- by the entry it names; the window's sum names no call).
local function rateDrop(player: Player, name: string, detail: { [string]: any }?, silent: boolean?)
	local n, opened = RateLimit.drop(player, name)
	if n then
		reject(player, name, "rate", n, detail, silent)
	end
	if opened then
		for _, hook in windowHooks do
			task.spawn(hook :: any, player, name)
		end
		task.delay(RateLimit.DROP_WINDOW, function()
			local left = RateLimit.takeDrops(player, name)
			if left > 0 then
				reject(player, name, "rate", left, nil, silent)
			end
		end)
	end
end

-- Reports a player's aggregated rate drops now instead of at the end of their window (engine tests
-- that read the refusal logs right after a burst).
function Guard.flushDrops(player: Player)
	for name, n in RateLimit.takeAllDrops(player) do
		reject(player, name, "rate", n, nil, kinds[name] ~= "event")
	end
end

-- What a remote adds to its refusals' client payload, from the call's arguments (validated by the echo
-- itself; nil: nothing). Guard.on's `echo`.
export type Echo = (...any) -> { [string]: any }?

local function detailOf(echo: Echo?, ...: any): { [string]: any }?
	if not echo then
		return nil
	end
	local ok, detail = pcall(echo, ...)
	return if ok and type(detail) == "table" then detail else nil
end

-- The remote's contract, checked for its kind; a second registration is an error.
local function claim(name: string, kind: Contracts.Kind): Contracts.Contract
	local contract = Contracts.REMOTES[name]
	assert(contract, `[Guard] remote {name} has no contract in Net/Contracts`)
	assert(contract.kind == kind, `[Guard] remote {name} is a {contract.kind} remote, not {kind}`)
	assert(pipelines[name] == nil, `[Guard] remote {name} is registered twice`)
	return contract
end

-- Assigning OnServerInvoke can immediately deliver an already queued request during cold boot.
-- Counters must exist before listen. Only a successful bind publishes the registration.
local function bind(
	name: string,
	kind: Contracts.Kind,
	contract: Contracts.Contract,
	pipeline: (Player, ...any) -> ...any
)
	stats[name] = { passed = 0, handled = 0 }
	transport.listen(name, Guard.bindingOf(contract), pipeline)
	kinds[name] = kind
	pipelines[name] = pipeline
end

-- The token bucket, then the argument specs. True when the call passed both (the caller counts `handled`
-- when its handler runs). An argument refusal carries the call's echo like a handler's refusal (Codex test
-- review 2026-12-10 #10: TraceBegin's focus entry, so the client ends that focus at once).
local function admit(
	player: Player,
	name: string,
	contract: Contracts.Contract,
	echo: Echo?,
	silent: boolean,
	...: any
): boolean
	if not RateLimit.allow(player, name, contract.rate, contract.burst) then
		rateDrop(player, name, detailOf(echo, ...), silent)
		return false
	end
	local st = stats[name]
	st.passed += 1
	local ok, why = Validate.args(contract.args, ...)
	if not ok then
		transport.log(`ActionRejected {name} args {why} ({player.Name})`)
		reject(player, name, "args", nil, detailOf(echo, ...), silent)
		return false
	end
	return true
end

local function run(player: Player, name: string, handler: Handler, echo: Echo?, ...: any)
	local ok, result, reason = pcall(handler, player, ...)
	if not ok then
		warn(`[Guard] {name} handler error: {result}`)
		reject(player, name, "error", nil, detailOf(echo, ...))
	elseif result == false then
		reject(player, name, if type(reason) == "string" then reason else "refused", nil, detailOf(echo, ...))
	end
end

-- A client-to-server RemoteEvent. `echo` (optional): fields the remote's refusals (arguments, handler,
-- the first rate drop of a window) add to the client's `reject` payload (Echo); the contract's own `echo`
-- by default.
function Guard.on(name: string, handler: Handler, echo: Echo?)
	local contract = claim(name, "event")
	local echoOf: Echo? = echo or contract.echo
	local function pipeline(player: Player, ...: any)
		if admit(player, name, contract, echoOf, false, ...) then
			stats[name].handled += 1
			run(player, name, handler, echoOf, ...)
		end
	end
	bind(name, "event", contract, pipeline)
end

-- Ends a player's in-flight RemoteFunction call (never re-creates an entry the player's departure cleared).
local function settle(player: Player, name: string)
	local mine = busy[player]
	if mine then
		mine[name] = nil
		if next(mine) == nil then
			busy[player] = nil
		end
	end
end

-- A client-to-server RemoteFunction: nil to a refused call (the client handles a nil answer). One call per
-- player and function at a time: a call while that player's previous one still runs is refused "busy"
-- (stale), silently (Codex test review 2026-12-10 #9; GetProfile waits for the profile load).
function Guard.onInvoke(name: string, handler: InvokeHandler)
	local contract = claim(name, "function")
	local function pipeline(player: Player, ...: any): any
		if not admit(player, name, contract, nil, true, ...) then
			return nil
		end
		local mine: { [string]: boolean } = busy[player] or {}
		if mine[name] then
			reject(player, name, "busy", nil, nil, true)
			return nil
		end
		busy[player] = mine
		mine[name] = true
		stats[name].handled += 1
		local ok, result, reason = pcall(handler, player, ...)
		settle(player, name)
		if not ok then
			warn(`[Guard] {name} invoke error: {result}`)
			reject(player, name, "error", nil, nil, true)
			return nil
		end
		if result == nil and type(reason) == "string" then
			reject(player, name, reason, nil, nil, true)
		end
		return result
	end
	bind(name, "function", contract, pipeline)
end

-- Server-to-client remotes: a client that fires one is refused "direction" (forge) behind the same bucket,
-- quietly, so nothing queues on a remote with no listener. Once, at startup, after Net.setup. A sink that
-- cannot bind is warned and stays in Guard.missing(); the others still bind.
function Guard.start()
	for name, contract in Contracts.REMOTES do
		if contract.kind ~= "s2c" then
			continue
		end
		local ok, err = pcall(function()
			claim(name, "s2c")
			local function pipeline(player: Player)
				if not RateLimit.allow(player, name, contract.rate, contract.burst) then
					rateDrop(player, name, nil, true)
					return
				end
				stats[name].passed += 1
				reject(player, name, "direction", nil, nil, true)
			end
			bind(name, "s2c", contract, pipeline)
		end)
		if not ok then
			warn(`[Guard] server-to-client remote {name} not bound: {err}`)
		end
	end
end

-- Sends a call through a RemoteEvent's pipeline exactly as a client's would arrive (engine tests, QA).
function Guard.dispatch(name: string, player: Player, ...: any)
	local pipeline = pipelines[name]
	assert(pipeline and kinds[name] ~= "function", `no Guard event remote {name}`)
	pipeline(player, ...)
end

-- Invokes a RemoteFunction's pipeline as a client's InvokeServer would (engine tests): its answer.
function Guard.invoke(name: string, player: Player, ...: any): any
	local pipeline = pipelines[name]
	assert(pipeline and kinds[name] == "function", `no Guard function remote {name}`)
	return pipeline(player, ...)
end

-- Registered remotes and their kind.
function Guard.registered(): { [string]: Contracts.Kind }
	return table.clone(kinds)
end

-- Contracts with no bound registration (sorted): the server warns at startup; the engine tests require none.
function Guard.missing(): { string }
	local out = {}
	for name in Contracts.REMOTES do
		if pipelines[name] == nil then
			table.insert(out, name)
		end
	end
	table.sort(out)
	return out
end

-- Calls of `name` past the token bucket (`passed`) and into the handler (`handled`) since startup.
function Guard.stats(name: string): { passed: number, handled: number }
	local st = stats[name]
	return if st then table.clone(st) else { passed = 0, handled = 0 }
end

-- A player's buckets, drop windows and in-flight calls end with the player (PlayerRemoving).
function Guard.playerLeft(player: Player)
	RateLimit.clear(player)
	busy[player] = nil
end

Players.PlayerRemoving:Connect(Guard.playerLeft)

return Guard
