--!strict
-- The admin console's request handler (spec rev 164, ADM-01, ADM-04), moved out of init.server.luau so
-- tests/KillAdmin.spec drives the real trust boundary offline (Codex test review S5-M2). Each request passes
-- Data/AdminGate: the role (write, live), the channel (dev by default; prod needs the live role and the typed
-- word LIVE), per-admin rate limits, and for writes a preview that stores the server's payload under a
-- single-use token, then a commit with that token and a typed reason. The commit runs the stored payload only:
-- nothing in the commit request but the token, the reason and the typed word is read.

local ServerScriptService = game:GetService("ServerScriptService")

local AdminGate = require(ServerScriptService.GameData.AdminGate)

local Handler = {}

export type Admin = { userId: number, name: string, channel: string }
export type Kind = {
	preview: (admin: Admin, ch: any, args: any) -> (any?, any?, string?), -- (payload, view) or (nil, view?, err)
	commit: (admin: Admin, ch: any, payload: any, reason: string) -> (any?, string?),
}
export type Session = { channel: string, channelRevision: number, busy: boolean }
export type Read = (ch: any, args: { [string]: any }) -> (any, string?)
export type Deps = {
	filter: (string, number) -> string?,
	roleOf: (player: Player, channel: string) -> AdminGate.Role?,
	authorize: (
		player: Player,
		channel: string,
		name: string,
		kind: string?,
		payload: any,
		token: string?
	) -> (boolean, string?),
	audit: (
		admin: Admin,
		id: string,
		kind: string,
		payload: any,
		phase: string,
		detail: string?,
		reason: string?
	) -> boolean,
	channel: (id: string) -> any,
	kind: (name: string) -> Kind?,
	reads: { [string]: Read },
	hello: (player: Player, role: AdminGate.Role, s: Session) -> any,
	newId: () -> string,
	now: () -> number, -- os.time (tokens)
	clock: () -> number, -- os.clock (rate limits)
	defaultChannel: string,
	log: (line: string) -> (),
	warn: (line: string) -> (),
}
export type State = { sessions: { [Player]: Session }, tokens: AdminGate.Tokens, buckets: AdminGate.Buckets }

function Handler.new(deps: Deps)
	local state: State = { sessions = {}, tokens = {}, buckets = {} }

	local function dropTokens(userId: number)
		for t, pending in state.tokens do
			if pending.admin == userId then
				state.tokens[t] = nil
			end
		end
	end

	local self = { state = state }

	-- An allowlisted player joined (init.server kicks everyone else first).
	function self.join(player: Player)
		state.sessions[player] = { channel = deps.defaultChannel, channelRevision = 0, busy = false }
	end

	function self.leave(player: Player)
		state.sessions[player] = nil
		dropTokens(player.UserId)
	end

	-- One request: (data, err?).
	function self.handle(player: Player, name: string, args: { [string]: any }): (any, string?)
		local s = state.sessions[player]
		local role = if s then deps.roleOf(player, s.channel) else nil
		if not role or not s then
			return nil, "not an admin"
		end
		if not AdminGate.allow(state.buckets, player.UserId, AdminGate.class(name), deps.clock()) then
			return nil, "too many requests: wait a moment"
		end
		local kind = if name == "preview" and type(args.kind) == "string" then args.kind else nil
		local permitted, why = AdminGate.permits(role, name, kind, s.channel)
		if not permitted then
			return nil, why
		end
		local admin: Admin = { userId = player.UserId, name = player.Name, channel = s.channel }
		if name ~= "commit" then
			local request = if name == "preview" and type(args.args) == "table" then args.args else {}
			local allowed, issue = deps.authorize(player, admin.channel, name, kind, request, nil)
			if not allowed then
				if name == "preview" and kind then
					deps.audit(
						admin,
						deps.newId(),
						kind,
						{ target = AdminGate.userId(request.target) },
						"refused",
						issue,
						nil
					)
				end
				return nil, issue or "permission"
			end
		end
		if name == "hello" then
			return deps.hello(player, role, s), nil
		elseif name == "setChannel" then
			local ok, switchWhy = AdminGate.channelSwitch(role, args.channel, args.typed)
			if not ok then
				return nil, switchWhy
			end
			local allowed, issue = deps.authorize(player, args.channel, name, nil, {}, nil)
			if not allowed then
				return nil, issue or "no access to channel"
			end
			s.channel = args.channel
			s.channelRevision += 1
			dropTokens(player.UserId)
			deps.log(`[Admin] {player.Name} switched to channel {s.channel}`)
			return { channel = s.channel }, nil
		elseif name == "preview" then
			local k = if kind then deps.kind(kind) else nil
			if not k then
				return nil, "unknown write"
			end
			local channelRevision = s.channelRevision
			local payload, view, err =
				k.preview(admin, deps.channel(admin.channel), if type(args.args) == "table" then args.args else {})
			-- A store-backed preview may yield while the player changes channels or leaves.
			if state.sessions[player] ~= s or s.channelRevision ~= channelRevision then
				return nil, "the admin session changed: preview again"
			end
			if payload == nil then
				return { view = view }, err or "refused"
			end
			local allowed, issue = deps.authorize(player, admin.channel, name, kind, payload, nil)
			if not allowed then
				return nil, issue or "permission"
			end
			local token = deps.newId()
			AdminGate.issue(state.tokens, token, player.UserId, admin.channel, kind :: string, payload, deps.now())
			return { token = token, kind = kind, view = view, live = s.channel == AdminGate.LIVE_CHANNEL }, nil
		elseif name == "commit" then
			if s.busy then
				return nil, "another change of yours is still running"
			end
			local pending, consumeWhy =
				AdminGate.consume(state.tokens, args.token, player.UserId, s.channel, deps.now())
			if not pending then
				return nil, consumeWhy
			end
			local ok, commitWhy = AdminGate.commitOk(s.channel, args.reason, args.typed)
			if not ok then
				return nil, commitWhy
			end
			local k = deps.kind(pending.kind)
			if not k then
				return nil, "unknown write"
			end
			s.busy = true
			local rev = s.channelRevision
			local id = deps.newId()
			local reason: string? = nil
			local function record(phase: string, detail: string?): boolean
				return deps.audit(admin, id, pending.kind, pending.payload, phase, detail, reason)
			end
			local done, result, err = pcall(function(): (any, string?)
				local filtered = deps.filter(args.reason, player.UserId)
				if not filtered or not AdminGate.reasonOk(filtered) then
					return nil, "text filter unavailable"
				end
				reason = filtered
				if record("queued", nil) ~= true then
					return nil, "audit unavailable"
				end
				local allowed, issue =
					deps.authorize(player, admin.channel, name, pending.kind, pending.payload, args.token)
				if not allowed then
					return nil, issue or "permission"
				end
				if state.sessions[player] ~= s or rev ~= s.channelRevision then
					return nil, "session changed"
				end
				return k.commit(admin, deps.channel(admin.channel), pending.payload, filtered)
			end)
			s.busy = false
			record(
				if not done
					then "failed"
					elseif err then "refused"
					elseif pending.kind == "act" or pending.kind == "kick" then "submitted"
					else "applied",
				if done then err else "command failed"
			)
			if not done then
				deps.warn(`[Admin] {pending.kind} by {player.Name} failed: {result}`)
				return nil, `error: {result}`
			end
			deps.log(
				`[Admin] {player.Name} {pending.kind} on {admin.channel}: {if err then "refused: " .. err else "done"}`
			)
			return result, err
		end
		local read = deps.reads[name]
		if read then
			local result, issue = read(deps.channel(s.channel), args)
			if name == "profile" and result and role.name == "Helper" then
				return {
					summaryOnly = true,
					exists = result.exists,
					userId = result.userId,
					tradeBlock = result.tradeBlock,
					banned = result.banned,
					heater = result.heater,
					security = result.security,
				},
					issue
			end
			return result, issue
		end
		return nil, "unknown request"
	end

	return self
end

return Handler
