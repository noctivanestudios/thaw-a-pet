--!strict
-- The admin console's UI (spec rev 164, ADM-01..ADM-06, OPS-01..OPS-05). Desktop first. The client only
-- asks: every read and write goes through the server's gate (one RemoteFunction, client -> server), and
-- every write is a preview, then a confirm with a typed reason (and the word LIVE on live data).
-- Tabs: Live-ops (boosts, events, announcements, schedule, servers), Kill switches (SAFE-05: pause or resume,
-- every server or one JobId, optional end; each server's state), Player (search, card), Journal, Trades (list,
-- ledger, revert), Actions (profile actions, kick, ban, rollback), Audit.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("AdminShared"):WaitForChild("AdminProtocol")
local AdminProtocol = require(ReplicatedStorage.AdminShared.AdminProtocol)

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild(AdminProtocol.REMOTE) :: RemoteFunction

local C = {
	bg = Color3.fromRGB(24, 27, 33),
	panel = Color3.fromRGB(34, 38, 46),
	field = Color3.fromRGB(46, 51, 61),
	button = Color3.fromRGB(62, 92, 140),
	danger = Color3.fromRGB(160, 52, 52),
	ok = Color3.fromRGB(46, 130, 76),
	text = Color3.fromRGB(232, 236, 242),
	dim = Color3.fromRGB(150, 158, 172),
	bad = Color3.fromRGB(255, 120, 110),
	good = Color3.fromRGB(130, 220, 150),
	dev = Color3.fromRGB(40, 120, 70),
	live = Color3.fromRGB(180, 40, 40),
}
local ROW = 34
local GAP = 8

-- Remote -------------------------------------------------------------------------------------------------

local function ask(name: string, args: { [string]: any }?): (boolean, any, string?)
	local ok, reply = pcall(function(): any
		return remote:InvokeServer(name, args or {})
	end)
	if not ok or type(reply) ~= "table" then
		return false, nil, "no answer from the server"
	end
	return reply.ok == true, reply.data, reply.err
end

-- Formatting ------------------------------------------------------------------------------------------------

local TIME_KEYS = {
	at = true,
	t = true,
	start = true,
	created = true,
	untilAt = true,
	lastSave = true,
	lastSeen = true,
	versionAt = true,
	ot = true,
	st = true,
	cancelled = true,
	nextStart = true,
	now = true,
	heatUntil = true,
	incomeUntil = true,
	endsAt = true,
} :: { [string]: boolean }

local function when(n: number): string
	return os.date("!%Y-%m-%d %H:%M:%S", math.floor(n)) .. " UTC"
end

local function scalar(k: any, v: any): string
	if type(v) == "number" and type(k) == "string" and TIME_KEYS[k] and v > 1e9 and v < 4e9 then
		return when(v)
	elseif type(v) == "number" then
		if v == math.floor(v) and math.abs(v) < 1e15 then
			return string.format("%d", v)
		end
		return string.format("%.2f", v)
	end
	return tostring(v)
end

local function sortedKeys(t: { [any]: any }): { any }
	local keys = {}
	for k in t do
		table.insert(keys, k)
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	return keys
end

-- One line: {a=1, b={c=2}}
local function inline(v: any, depth: number?): string
	local d = depth or 0
	if type(v) ~= "table" then
		return tostring(v)
	end
	if d > 3 then
		return "{...}"
	end
	local parts = {}
	if #v > 0 then
		for _, x in v do
			table.insert(parts, inline(x, d + 1))
		end
	else
		for _, k in sortedKeys(v) do
			local x = v[k]
			table.insert(parts, `{k}={if type(x) == "table" then inline(x, d + 1) else scalar(k, x)}`)
		end
	end
	return "{" .. table.concat(parts, ", ") .. "}"
end

-- Indented lines of a value.
local function dump(v: any, out: { string }?, indent: string?, depth: number?): { string }
	local result: { string } = out or {}
	local pad = indent or ""
	local d = depth or 0
	if type(v) ~= "table" then
		table.insert(result, pad .. tostring(v))
		return result
	end
	for _, k in sortedKeys(v) do
		local x = v[k]
		if type(x) == "table" and d < 3 and next(x) ~= nil then
			local flat = inline(x)
			if #flat <= 90 then
				table.insert(result, `{pad}{k}: {flat}`)
			else
				table.insert(result, `{pad}{k}:`)
				dump(x, result, pad .. "    ", d + 1)
			end
		else
			table.insert(result, `{pad}{k}: {if type(x) == "table" then inline(x) else scalar(k, x)}`)
		end
	end
	return result
end

-- Widgets ----------------------------------------------------------------------------------------------------

local function make(class: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(class) :: any
	for k, v in props do
		inst[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function corner(parent: Instance)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, parent)
end

local function hlist(parent: Instance)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, parent)
end

local function vlist(parent: Instance, gap: number?)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		Padding = UDim.new(0, gap or GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, parent)
end

local order = 0
local function nextOrder(): number
	order += 1
	return order
end

local function row(parent: Instance): Frame
	local f = make("Frame", {
		Size = UDim2.new(1, 0, 0, ROW),
		BackgroundTransparency = 1,
		LayoutOrder = nextOrder(),
	}, parent)
	hlist(f)
	return f
end

local function label(parent: Instance, text: string, width: number?, color: Color3?): TextLabel
	return make("TextLabel", {
		Size = UDim2.fromOffset(width or 120, ROW),
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = color or C.dim,
		Font = Enum.Font.BuilderSans,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		LayoutOrder = nextOrder(),
	}, parent)
end

local function button(parent: Instance, text: string, onClick: () -> (), color: Color3?, width: number?): TextButton
	local b = make("TextButton", {
		Size = UDim2.fromOffset(width or math.max(80, #text * 8 + 24), ROW),
		BackgroundColor3 = color or C.button,
		Text = text,
		TextColor3 = C.text,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 16,
		AutoButtonColor = true,
		LayoutOrder = nextOrder(),
	}, parent)
	corner(b)
	b.Activated:Connect(onClick)
	return b
end

local function box(parent: Instance, placeholder: string, width: number?, text: string?): TextBox
	local b = make("TextBox", {
		Size = UDim2.fromOffset(width or 140, ROW),
		BackgroundColor3 = C.field,
		PlaceholderText = placeholder,
		PlaceholderColor3 = C.dim,
		Text = text or "",
		TextColor3 = C.text,
		Font = Enum.Font.BuilderSans,
		TextSize = 16,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = nextOrder(),
	}, parent)
	corner(b)
	make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, b)
	return b
end

-- A button that cycles through options. Returns the getter and a setter.
local function cycle(
	parent: Instance,
	options: { string },
	width: number?,
	onChange: ((string) -> ())?
): (() -> string, (string) -> ())
	local i = 1
	local b: TextButton
	local function paint()
		b.Text = `{options[i] or "-"} ▾`
		if onChange then
			onChange(options[i])
		end
	end
	b = button(parent, `{options[1] or "-"} ▾`, function()
		if #options == 0 then
			return
		end
		i = i % #options + 1
		paint()
	end, C.field, width or 150)
	local function set(value: string)
		local at = table.find(options, value)
		if at then
			i = at
			paint()
		end
	end
	return function(): string
		return options[i] or ""
	end, set
end

local function clear(list: Instance)
	for _, c in list:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function textBlock(list: Instance, text: string, color: Color3?)
	make("TextLabel", {
		Size = UDim2.new(1, -12, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = color or C.text,
		Font = Enum.Font.RobotoMono,
		TextSize = 15,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		LayoutOrder = nextOrder(),
	}, list)
end

local function lines(list: Instance, ls: { string }, color: Color3?)
	-- Wrapped labels can stop growing at the viewport height. Keep each chunk
	-- below that bound so the canvas includes the final operation and its target.
	local chunk = {}
	for _, l in ls do
		table.insert(chunk, l)
		if #chunk >= 6 then
			textBlock(list, table.concat(chunk, "\n"), color)
			chunk = {}
		end
	end
	if #chunk > 0 then
		textBlock(list, table.concat(chunk, "\n"), color)
	end
end

type ButtonSpec = { text: string, fn: () -> (), color: Color3? }

-- A row in a list: a text and buttons on the right.
local function itemRow(list: Instance, text: string, buttons: { ButtonSpec }?, color: Color3?)
	local f = make("Frame", {
		Size = UDim2.new(1, -12, 0, ROW),
		BackgroundColor3 = C.panel,
		LayoutOrder = nextOrder(),
	}, list)
	corner(f)
	local specs: { ButtonSpec } = buttons or {}
	local n = #specs
	make("TextLabel", {
		Size = UDim2.new(1, -(n * 118) - 12, 1, 0),
		Position = UDim2.fromOffset(8, 0),
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = color or C.text,
		Font = Enum.Font.RobotoMono,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, f)
	for i, spec in specs do
		local b = make("TextButton", {
			Size = UDim2.fromOffset(110, ROW - 6),
			Position = UDim2.new(1, -(n - i + 1) * 118, 0, 3),
			BackgroundColor3 = spec.color or C.button,
			Text = spec.text,
			TextColor3 = C.text,
			Font = Enum.Font.BuilderSansBold,
			TextSize = 14,
		}, f)
		corner(b)
		b.Activated:Connect(spec.fn)
	end
end

-- Layout --------------------------------------------------------------------------------------------------------

local gui = make("ScreenGui", {
	Name = "AdminConsole",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui"))
local root = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.bg }, gui)

local banner = make("Frame", { Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = C.dev }, root)
make("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16) }, banner)
hlist(banner)
local bannerText = label(banner, "DEV DATA", 520, C.text)
bannerText.Font = Enum.Font.BuilderSansBold
bannerText.TextSize = 22
local whoText = label(banner, "", 320, C.text)

local nav = make("Frame", {
	Size = UDim2.new(0, 170, 1, -84),
	Position = UDim2.fromOffset(0, 52),
	BackgroundColor3 = C.panel,
}, root)
make("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, nav)
vlist(nav)

local content = make("Frame", {
	Size = UDim2.new(1, -190, 1, -96),
	Position = UDim2.fromOffset(180, 60),
	BackgroundTransparency = 1,
}, root)

local statusBar = make("TextLabel", {
	Size = UDim2.new(1, -20, 0, 28),
	Position = UDim2.new(0, 10, 1, -30),
	BackgroundTransparency = 1,
	Text = "",
	TextColor3 = C.dim,
	Font = Enum.Font.BuilderSans,
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
}, root)

local function status(text: string, kind: string?)
	statusBar.Text = text
	statusBar.TextColor3 = if kind == "bad" then C.bad elseif kind == "good" then C.good else C.dim
end

type Tab = { frame: Frame, controls: Frame, list: ScrollingFrame, navButton: TextButton }
local tabs: { [string]: Tab } = {}

local function showTab(name: string)
	for id, t in tabs do
		t.frame.Visible = id == name
		t.navButton.BackgroundColor3 = if id == name then C.button else C.field
	end
end

local function newTab(name: string, controlRows: number): Tab
	local frame = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, content)
	local h = controlRows * (ROW + GAP)
	local controls = make("Frame", { Size = UDim2.new(1, 0, 0, h), BackgroundTransparency = 1 }, frame)
	vlist(controls)
	local list = make("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, -h - GAP),
		Position = UDim2.fromOffset(0, h + GAP),
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 10,
	}, frame)
	corner(list)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 8),
		PaddingLeft = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 8),
	}, list)
	vlist(list, 4)
	local navButton = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = C.field,
		Text = name,
		TextColor3 = C.text,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 17,
		LayoutOrder = nextOrder(),
	}, nav)
	corner(navButton)
	local t: Tab = { frame = frame, controls = controls, list = list, navButton = navButton }
	tabs[name] = t
	navButton.Activated:Connect(function()
		showTab(name)
	end)
	return t
end

-- Dialog ----------------------------------------------------------------------------------------------------------

local hello: any = nil
local channel = "dev"
local invalidateLive = function() end

local overlay = make("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.35,
	Visible = false,
	ZIndex = 20,
}, gui)
local dialog = make("Frame", {
	Size = UDim2.new(0, 780, 0.82, 0),
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = C.bg,
	ZIndex = 21,
}, overlay)
corner(dialog)
make("UIPadding", {
	PaddingTop = UDim.new(0, 14),
	PaddingBottom = UDim.new(0, 14),
	PaddingLeft = UDim.new(0, 14),
	PaddingRight = UDim.new(0, 14),
}, dialog)
local dialogTitle = make("TextLabel", {
	Size = UDim2.new(1, 0, 0, 30),
	BackgroundTransparency = 1,
	Text = "",
	TextColor3 = C.text,
	Font = Enum.Font.BuilderSansBold,
	TextSize = 22,
	TextXAlignment = Enum.TextXAlignment.Left,
}, dialog)
local dialogBody = make("ScrollingFrame", {
	Size = UDim2.new(1, 0, 1, -170),
	Position = UDim2.fromOffset(0, 38),
	BackgroundColor3 = C.panel,
	BorderSizePixel = 0,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollBarThickness = 10,
}, dialog)
make("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10) }, dialogBody)
vlist(dialogBody, 4)
local dialogForm = make("Frame", {
	Size = UDim2.new(1, 0, 0, 3 * ROW + 2 * GAP),
	Position = UDim2.new(0, 0, 1, -(3 * ROW + 2 * GAP)),
	BackgroundTransparency = 1,
}, dialog)
vlist(dialogForm)
local reasonRow = row(dialogForm)
label(reasonRow, "Reason", 90, C.text)
local reasonBox = box(reasonRow, "why (5-200 characters, saved in the audit log)", 600)
local liveRow = row(dialogForm)
label(liveRow, "Type LIVE", 90, C.bad)
local liveBox = box(liveRow, "LIVE (this changes live data)", 300)
local buttonRow = row(dialogForm)
local confirmHandler: (() -> ())? = nil
local confirmButton = button(buttonRow, "Confirm", function()
	local fn = confirmHandler
	if fn then
		fn()
	end
end, C.ok, 160)
button(buttonRow, "Close", function()
	overlay.Visible = false
	confirmHandler = nil
end, C.field, 120)

local function lift(frame: Instance)
	for _, d in frame:GetDescendants() do
		if d:IsA("GuiObject") then
			d.ZIndex = 23
		end
	end
end
lift(dialog)

-- Opens the dialog: `body` lines, optional extra rows, and a confirm step (`onConfirm` nil: read only).
local function openDialog(
	title: string,
	body: { string },
	needReason: boolean,
	needLive: boolean,
	onConfirm: ((reason: string, typed: string) -> ())?,
	extra: ((list: Instance) -> ())?
)
	dialogTitle.Text = title
	clear(dialogBody)
	dialogBody.CanvasPosition = Vector2.zero
	lines(dialogBody, body)
	if extra then
		extra(dialogBody)
	end
	lift(dialogBody)
	reasonRow.Visible = needReason
	liveRow.Visible = needLive
	reasonBox.Text = ""
	liveBox.Text = ""
	confirmButton.Visible = onConfirm ~= nil
	confirmHandler = if onConfirm
		then function()
			onConfirm(reasonBox.Text, liveBox.Text)
		end
		else nil
	overlay.Visible = true
end

local function closeDialog()
	overlay.Visible = false
	confirmHandler = nil
end

-- Preview -> confirm -> commit. `after` runs on success (a refresh).
local applyFix: (target: number, act: any) -> () = function(_target: number, _act: any) end

local function write(kind: string, args: { [string]: any }, title: string, after: (() -> ())?)
	status(`Previewing {title}...`)
	local ok, data, err = ask("preview", { kind = kind, args = args })
	if not ok then
		status(`{title}: {err}`, "bad")
		local view = if type(data) == "table" then data.view else nil
		if type(view) == "table" then
			local body = { `Refused: {err}`, "" }
			local fixes = view.fixes
			view.fixes = nil
			dump(view, body)
			openDialog(`{title}: cannot run`, body, false, false, nil, function(list: Instance)
				if type(fixes) == "table" and #fixes > 0 then
					textBlock(list, "\nPer-pet fixes (each one is its own previewed action):", C.dim)
					for _, fix in fixes do
						itemRow(list, fix.label, {
							{
								text = "Use",
								fn = function()
									closeDialog()
									applyFix(fix.target, fix.act)
								end,
							},
						})
					end
				end
			end)
		end
		return
	end
	local body = {}
	if data.live then
		table.insert(body, "LIVE DATA: this changes the live game for real players.")
		table.insert(body, "")
	end
	dump(data.view, body)
	status("")
	openDialog(`Confirm: {title}`, body, true, data.live == true, function(reason: string, typed: string)
		local cOk, result, cErr = ask("commit", { token = data.token, reason = reason, typed = typed })
		if not cOk then
			if kind == "recovery" and type(result) == "table" and result.failed then
				closeDialog()
				local report = {
					"Open Cases again to review and retry pending steps.",
					"Completed steps keep their receipts.",
					"",
				}
				dump(result, report)
				openDialog("Recovery progress", report, false, false, nil)
				return
			end
			status(`{title}: {cErr}`, "bad")
			if cErr and (string.find(cErr, "reason") or string.find(cErr, "LIVE")) then
				-- the token was used: preview again
				closeDialog()
				status(`{title}: {cErr}. Preview again.`, "bad")
				return
			end
			closeDialog()
			return
		end
		closeDialog()
		status(`{title}: done {inline(result)}`, "good")
		if after then
			after()
		end
	end)
end

-- Channel switch ----------------------------------------------------------------------------------------------------

local switchButton: TextButton

local function paintChannel()
	if channel == "prod" then
		banner.BackgroundColor3 = C.live
		bannerText.Text = "LIVE DATA: changes reach real players"
		switchButton.Text = "Switch to DEV"
	else
		banner.BackgroundColor3 = C.dev
		bannerText.Text = `DEV DATA{if hello and hello.mock then " (mock stores)" else ""}`
		switchButton.Text = "Switch to LIVE"
	end
end

switchButton = button(banner, "Switch to LIVE", function()
	if channel == "prod" then
		local ok, data, err = ask("setChannel", { channel = "dev" })
		if ok then
			channel = data.channel
			invalidateLive()
			paintChannel()
			status("Now on DEV data", "good")
		else
			status(err or "switch failed", "bad")
		end
		return
	end
	openDialog(
		"Switch to LIVE data",
		{ "Reads and changes will use the live game's stores.", "Every change still needs its own LIVE confirm." },
		false,
		true,
		function(_reason: string, typed: string)
			local ok, data, err = ask("setChannel", { channel = "prod", typed = typed })
			closeDialog()
			if ok then
				channel = data.channel
				invalidateLive()
				paintChannel()
				status("Now on LIVE data", "bad")
			else
				status(err or "switch failed", "bad")
			end
		end
	)
end, Color3.fromRGB(20, 20, 24), 170)

-- Current player ------------------------------------------------------------------------------------------------------

local current: { userId: number, name: string? }? = nil
local currentLabels: { TextLabel } = {}

local function setCurrent(userId: number, name: string?)
	current = { userId = userId, name = name }
	for _, l in currentLabels do
		l.Text = `Player: {name or "?"} ({userId})`
	end
end

local function currentLabel(parent: Instance): TextLabel
	local l = label(parent, "Player: none (search on the Player tab)", 330, C.text)
	table.insert(currentLabels, l)
	return l
end

local function needPlayer(): number?
	local cur = current
	if not cur then
		status("Find a player on the Player tab first", "bad")
		return nil
	end
	return cur.userId
end

local function trim(text: string): string
	return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

-- Start time: "" / "now", "+90" (minutes from now), or "YYYY-MM-DD HH:MM" (UTC).
local function parseStart(text: string): (number?, string?)
	local t = trim(text)
	if t == "" or string.lower(t) == "now" then
		return nil, nil
	end
	local plus = tonumber(string.match(t, "^%+(%d+)$"))
	if plus then
		return os.time() + plus * 60, nil
	end
	local y, mo, d, h, mi = string.match(t, "^(%d%d%d%d)%-(%d%d)%-(%d%d)%s+(%d%d):(%d%d)$")
	if y and mo and d and h and mi then
		local dt = DateTime.fromUniversalTime(
			tonumber(y) or 0,
			tonumber(mo) or 1,
			tonumber(d) or 1,
			tonumber(h) or 0,
			tonumber(mi) or 0,
			0
		)
		return dt.UnixTimestamp, nil
	end
	return nil, "start: now, +minutes, or YYYY-MM-DD HH:MM (UTC)"
end

local function parseDay(text: string, endOfDay: boolean): number?
	local y, mo, d = string.match(text, "^%s*(%d%d%d%d)%-(%d%d)%-(%d%d)%s*$")
	if not (y and mo and d) then
		return nil
	end
	local dt = DateTime.fromUniversalTime(tonumber(y) or 0, tonumber(mo) or 1, tonumber(d) or 1, 0, 0, 0)
	return dt.UnixTimestamp + (if endOfDay then 86399 else 0)
end

-- Live-ops tab ----------------------------------------------------------------------------------------------------------

local liveTab = newTab("Live-ops", 5)
local refreshLive: () -> () = function() end
local targetJob = ""
local liveRevision = 0

do
	local c = liveTab.controls
	local r1 = row(c)
	label(r1, "Boost", 70, C.text)
	local boostKind = cycle(r1, { "coins", "thaw", "catch", "income" }, 110)
	local multBox = box(r1, "x (1.25-2)", 90, "2")
	local minBox = box(r1, "minutes", 90, "60")
	local startBox = box(r1, "start: now / +min / UTC date", 220)
	local repeatKind = cycle(r1, { "none", "daily", "weekly" }, 100)
	local untilBox = box(r1, "repeat days", 100)
	local nameBox = box(r1, "name (optional)", 150)
	button(r1, "Preview boost", function()
		local start, why = parseStart(startBox.Text)
		if why then
			status(why, "bad")
			return
		end
		local minutes = tonumber(minBox.Text)
		local rep = repeatKind()
		local days = tonumber(untilBox.Text)
		local s = start or os.time()
		write("opAdd", {
			kind = "boost",
			boost = boostKind(),
			mult = tonumber(multBox.Text),
			seconds = if minutes then math.floor(minutes * 60) else nil,
			start = start,
			rep = rep,
			untilAt = if rep ~= "none" and days then s + math.floor(days * 86400) else nil,
			name = if nameBox.Text ~= "" then nameBox.Text else nil,
			job = if targetJob ~= "" then targetJob else nil,
		}, "server-wide boost", refreshLive)
	end, C.ok)

	local r2 = row(c)
	label(r2, "Event", 70, C.text)
	local hints = {
		coreIce = "Core Ice: warning seconds 0-60 (default 30)",
		greatIce = "Great Ice: warning seconds 0-60 (default 30)",
		comet = "Comet: zone id (blank: random)",
		starfall = "Starfall comet: zone id (blank: random); needs Admin override",
		weather = "Weather: weather id + seconds 60-3600",
		aurora = "Aurora: seconds 60-3600; needs Admin override",
		rareOpen = "Rare rests: zone id or lobby; needs Admin override",
	} :: { [string]: string }
	local hintLabel: TextLabel? = nil
	local eventKind = cycle(
		r2,
		{ "coreIce", "greatIce", "comet", "starfall", "weather", "aurora", "rareOpen" },
		120,
		function(id: string)
			if hintLabel then
				hintLabel.Text = hints[id] or ""
			end
		end
	)
	local argBox = box(r2, "zone / weather id", 160)
	local secBox = box(r2, "seconds", 90)
	local startEvent = box(r2, "start: now / +min / UTC date", 220)
	local override = false
	local overrideButton: TextButton
	overrideButton = button(r2, "Admin override: off", function()
		override = not override
		overrideButton.Text = `Admin override: {if override then "ON" else "off"}`
		overrideButton.BackgroundColor3 = if override then C.danger else C.field
	end, C.field, 180)
	button(r2, "Preview event", function()
		local start, why = parseStart(startEvent.Text)
		if why then
			status(why, "bad")
			return
		end
		local id = eventKind()
		local a: { [string]: any } = {}
		local n = tonumber(secBox.Text)
		local arg = (string.gsub(argBox.Text, "%s", ""))
		if id == "coreIce" or id == "greatIce" then
			a.lead = n or tonumber(arg)
		elseif id == "comet" or id == "starfall" then
			a.zone = if arg ~= "" then arg else nil
		elseif id == "weather" then
			a.id = arg
			a.seconds = n
		elseif id == "aurora" then
			a.seconds = n or tonumber(arg)
		elseif id == "rareOpen" then
			a.zone = arg
		end
		write("opAdd", {
			kind = "event",
			event = id,
			args = a,
			override = override,
			start = start,
			job = if targetJob ~= "" then targetJob else nil,
		}, `event {id}`, refreshLive)
	end, C.ok)
	local r3 = row(c)
	label(r3, "", 70)
	hintLabel = label(r3, hints.coreIce, 700)

	local r4 = row(c)
	label(r4, "Announce", 70, C.text)
	local textBox = box(r4, "announcement to players (1-140 characters, filtered)", 620)
	local startAnn = box(r4, "start: now / +min / UTC date", 220)
	button(r4, "Preview announcement", function()
		local start, why = parseStart(startAnn.Text)
		if why then
			status(why, "bad")
			return
		end
		write("opAdd", {
			kind = "announce",
			text = textBox.Text,
			start = start,
			job = if targetJob ~= "" then targetJob else nil,
		}, "announcement", refreshLive)
	end, C.ok)

	local r5 = row(c)
	button(r5, "Refresh ops", function()
		refreshLive()
	end)
	local jobLabel = label(r5, "Target: every server", 360, C.text)
	button(r5, "Every server", function()
		targetJob = ""
		jobLabel.Text = "Target: every server"
	end, C.field)
	invalidateLive = function()
		liveRevision += 1
		targetJob = ""
		jobLabel.Text = "Target: every server"
		clear(liveTab.list)
	end
	local function servers(revision: number)
		local list = liveTab.list
		local ok, data, err = ask("servers")
		if liveRevision ~= revision then
			return
		end
		clear(list)
		if not ok then
			status(err or "servers failed", "bad")
			return
		end
		textBlock(
			list,
			`Running servers: {#data.servers}{if data.mock then " (mock stores: none)" else ""}. Each reports every 30 s.`,
			C.dim
		)
		local totals: { [string]: number } = {}
		local limits: { [string]: number } = {}
		local function summary(sums: any, caps: any): string
			local parts = {}
			for _, kind in sortedKeys(sums) do
				table.insert(parts, `{kind} {sums[kind]} / {caps[kind] or "-"}`)
			end
			return if #parts > 0 then table.concat(parts, " | ") else "0"
		end
		for _, s in data.servers do
			local ops = {}
			for _, r in (if type(s.ops) == "table" then s.ops else {}) do
				table.insert(ops, `{string.sub(tostring(r.id), 1, 6)}:{if r.ok then "ok" else tostring(r.why)}`)
			end
			local up = if type(s.started) == "number" then when(s.started) else "?"
			itemRow(
				list,
				`{s.job}  players {s.players}/{s.max}  v{s.version}  up since {up}{if s.paused then "  PAUSED" else ""}  {table.concat(
					ops,
					" "
				)}`,
				{
					{
						text = "Target",
						fn = function()
							targetJob = s.job
							jobLabel.Text = `Target: server {string.sub(s.job, 1, 12)}...`
						end,
					},
				}
			)
			local econ = s.economy
			if econ and econ.sums and econ.cap then
				local cap: { [string]: number } = {}
				-- Older servers expose only the current headcount.
				local population = econ.population or s.players
				for key, n in econ.cap do
					cap[key] = n * population
					limits[key] = (limits[key] or 0) + cap[key]
				end
				for key, n in econ.sums do
					totals[key] = (totals[key] or 0) + n
				end
				textBlock(list, `Coins/min | actual / model ({population} players) | {summary(econ.sums, cap)}`, C.dim)
			else
				textBlock(list, "Coins/min | unavailable", C.dim)
			end
		end
		textBlock(list, `Reporting servers | Coins/min | {summary(totals, limits)}`, C.dim)
	end
	button(r5, "Show servers", function()
		liveRevision += 1
		local revision = liveRevision
		while revision == liveRevision and liveTab.frame.Parent do
			if liveTab.frame.Visible then
				servers(revision)
			end
			task.wait(30)
		end
	end)
end

refreshLive = function()
	liveRevision += 1
	local revision = liveRevision
	local list = liveTab.list
	clear(list)
	local ok, data, err = ask("liveops")
	if revision ~= liveRevision then
		return
	end
	if not ok then
		status(err or "live-ops failed", "bad")
		return
	end
	local active = {}
	for kind, a in data.active do
		table.insert(active, `{kind} x{a.mult} until {when(a.endsAt)}`)
	end
	textBlock(
		list,
		`Active boosts now: {if #active > 0 then table.concat(active, "; ") else "none"}   (record rev {data.rev}, {when(
			data.now
		)})`,
		C.good
	)
	for _, op in data.ops do
		local what
		if op.kind == "boost" then
			local rep = if op.rep and op.rep ~= "none" then " " .. op.rep else ""
			local name = if op.name then ` '{op.name}'` else ""
			what = `boost {op.boost} x{op.mult} {math.floor((op.seconds or 0) / 60)} min{rep}{name}`
		elseif op.kind == "event" then
			what = `event {op.event} {inline(op.args or {})}{if op.override then " OVERRIDE" else ""}`
		else
			what = `announce "{op.text}"`
		end
		local server = if op.job then " server " .. string.sub(op.job, 1, 8) else ""
		local text = `[{op.status}] {what}  start {when(op.start)}{server}  by {op.byName or op.by}: {op.reason}`
		local buttons: { ButtonSpec } = {}
		if op.status ~= "ended" and op.status ~= "cancelled" then
			table.insert(buttons, {
				text = "Cancel",
				fn = function()
					write("opCancel", { id = op.id }, "cancel op", refreshLive)
				end,
				color = C.danger,
			})
		end
		itemRow(list, text, buttons, if op.status == "active" then C.good else nil)
	end
	status(`Live-ops: {#data.ops} op(s)`)
end

-- Kill switches tab (spec rev 166, SAFE-05) ---------------------------------------------------------------------------------

local killTab = newTab("Kill switches", 2)
local refreshKill: () -> () = function() end

do
	local KillSwitches = require(ReplicatedStorage.Shared.Config.KillSwitches) :: any
	local ids = {}
	for _, s in KillSwitches.LIST do
		table.insert(ids, s.id)
	end
	local c = killTab.controls
	local r1 = row(c)
	label(r1, "Switch", 70, C.text)
	local switchId, setSwitch = cycle(r1, ids, 170)
	local action = cycle(r1, { "pause", "resume" }, 110)
	local minBox = box(r1, "minutes (blank: until resumed)", 230)
	local jobBox = box(r1, "JobId (blank: every server)", 300)
	button(r1, "Preview", function()
		local minutes = if minBox.Text ~= "" then tonumber(minBox.Text) else nil
		if minBox.Text ~= "" and minutes == nil then
			status("minutes: a number", "bad")
			return
		end
		local on = action() == "pause"
		write("kill", {
			id = switchId(),
			on = on,
			minutes = if on then minutes else nil,
			scope = trim(jobBox.Text),
		}, `{action()} {switchId()}`, refreshKill)
	end, C.danger)

	local r2 = row(c)
	button(r2, "Refresh", function()
		refreshKill()
	end)
	button(r2, "Server states", function()
		local list = killTab.list
		clear(list)
		local ok, data, err = ask("servers")
		if not ok then
			status(err or "servers failed", "bad")
			return
		end
		textBlock(
			list,
			`Running servers: {#data.servers}. Each reports every 30 s (record rev, read yet, switches on).`,
			C.dim
		)
		for _, s in data.servers do
			local k = if type(s.kill) == "table" then s.kill else {}
			local on = if type(k.on) == "string" and k.on ~= "" then k.on else "none"
			itemRow(
				list,
				`{s.job}  players {s.players}/{s.max}  rev {k.r or "?"}  {if k.k
					then "read"
					else "NOT READ (trade held)"}  on: {on}`,
				{
					{
						text = "Use JobId",
						fn = function()
							jobBox.Text = tostring(s.job)
						end,
					},
				},
				if on ~= "none" then C.bad else nil
			)
		end
	end)
	label(
		r2,
		"Pausing never stops Coin Packs or receipts. The owner can also pause through the Creator Hub config `killswitch`.",
		760,
		C.dim
	)

	refreshKill = function()
		local list = killTab.list
		clear(list)
		local ok, data, err = ask("kill")
		if not ok then
			status(err or "kill switches failed", "bad")
			return
		end
		textBlock(
			list,
			`Record rev {data.rev}, mirror rev {if data.mirrorOk then tostring(data.mirrorRev) else "unreadable"}, config {if data.configOk
				then "read"
				else "unreadable"}  ({when(data.now)})`,
			if data.mirrorOk and data.mirrorRev == data.rev then C.good else C.bad
		)
		for _, sw in data.switches do
			local e = sw.entry
			local state = if sw.active then "PAUSED" else "on"
			local scope = if e and e.on and e.scope ~= "all" then ` server {string.sub(e.scope, 1, 12)}` else ""
			local ends = if e and e.on and e.untilAt then ` until {when(e.untilAt)}` else ""
			local by = if e then `  by {e.by}: {e.reason}` else ""
			local cfg = if sw.config then "  CONFIG PAUSE" else ""
			local text = `[{state}{scope}{ends}] {sw.id}  {sw.label}{cfg}{by}`
			itemRow(list, text, {
				{
					text = if sw.active then "Resume" else "Pause",
					fn = function()
						setSwitch(sw.id)
						write(
							"kill",
							{ id = sw.id, on = not sw.active, scope = "all" },
							`{if sw.active then "resume" else "pause"} {sw.id}`,
							refreshKill
						)
					end,
					color = if sw.active then C.ok else C.danger,
				},
			}, if sw.active or sw.config then C.bad else nil)
		end
		status(`Kill switches: record rev {data.rev}`)
	end
end

-- Player tab ----------------------------------------------------------------------------------------------------------------

local playerTab = newTab("Player", 1)
local actionsPrefill: (k: string, values: { string }) -> () = function(_k: string, _values: { string }) end
local loadProfile: () -> () = function() end

do
	local r = row(playerTab.controls)
	local searchBox = box(r, "UserId or username", 260)
	button(r, "Find", function()
		local ok, data, err = ask("findUser", { query = searchBox.Text })
		if not ok then
			status(err or "not found", "bad")
			return
		end
		setCurrent(data.userId, data.name)
		loadProfile()
	end, C.ok)
	button(r, "Refresh", function()
		loadProfile()
	end)
	currentLabel(r)
end

local function showOrigin(p: any, id: string?)
	local body = { "Origin | " .. tostring(p.origin) .. " | " .. when(p.originAt) }
	if p.audit then
		table.insert(body, "Audit | " .. p.audit)
	end
	local nextId = nil :: string?
	if id then
		local ok, data, why = ask("ledger", { id = id, uid = p.id })
		if not ok then
			status(why or "Ledger unavailable", "bad")
			return
		end
		for _, hop in data.hops do
			table.insert(
				body,
				when(hop.at) .. " | " .. tostring(hop.from) .. " -> " .. tostring(hop.to) .. " | " .. hop.id
			)
		end
		if data.issue then
			table.insert(body, "Incomplete | " .. data.issue)
		else
			nextId = data.nextId
		end
	end
	openDialog("Ownership | " .. p.id, body, false, false, nil, function(list: Instance)
		if nextId then
			itemRow(list, "Earlier transfers", {
				{
					text = "Earlier",
					fn = function()
						closeDialog()
						showOrigin(p, nextId)
					end,
				},
			})
		end
	end)
end

loadProfile = function()
	local userId = needPlayer()
	if not userId then
		return
	end
	local list = playerTab.list
	clear(list)
	local ok, card, err = ask("profile", { userId = userId })
	if not ok then
		status(err or "profile failed", "bad")
		return
	end
	local who = if current and current.name then current.name else "?"
	if not card.exists then
		textBlock(list, `No save on the {channel} channel for {who} ({userId}).`, C.bad)
		if card.ban then
			lines(list, dump({ ban = card.ban }))
		end
		return
	end
	if card.summaryOnly then
		textBlock(list, `{who} ({userId}) | Moderation summary`, C.text)
		lines(list, dump(card))
		return
	end
	local boosts = if type(card.boosts) == "table" then card.boosts else {}
	local stats = if type(card.stats) == "table" then card.stats else {}
	local online = if card.session then "ONLINE in " .. tostring(card.session.job) else "offline"
	local head = {
		`{who} ({userId})   channel {channel}   save version {card.version}`,
		`Status: {online}{if card.banned then "   BANNED" else ""}`,
		`Coins {scalar("coins", card.coins)}   Heater {card.heater} ({card.heaterName}, Heat {card.heat})   gear {inline(
			card.gear
		)}`,
		`Boosts: Heat Rush until {scalar("heatUntil", boosts.heatUntil)}, Income Rush until {scalar(
			"incomeUntil",
			boosts.incomeUntil
		)}`,
		`Zones: {table.concat(card.zones, ", ")}   areas {inline(card.areas)}`,
		`Purchases {card.purchases}   pending grants {card.pendingGrants}   pending trade "{card.pendingTrade}"`,
		`Last save {scalar("lastSave", card.lastSave)}   last seen {scalar("lastSeen", card.lastSeen)}`,
		`Stats: freed {stats.freed}, trades {stats.trades}, coins earned {scalar("c", stats.coinsEarned)}, play {math.floor(
			(tonumber(stats.playSeconds) or 0) / 3600
		)} h`,
		"",
		`Pets ({card.petCount}), newest first:  name  rarity  variant  size  stars  Spark  L(ocked)B(ound)  source  obtained  uid`,
	}
	local petsTitle = table.remove(head)
	if card.tradeBlock then
		table.insert(head, "Trade review | " .. inline(card.tradeBlock))
	end
	if card.items then
		table.insert(head, "Items | last save | offers sampled within 45 s")
		for _, r in card.items do
			table.insert(
				head,
				`{r.sku} | paid {r.paid} (free {r.free}, held {r.held}, offered {r.offered}, frozen {r.paidFrozen}) | earned {r.earned} (frozen {r.earnedFrozen})`
			)
			table.insert(head, `  Paid {inline(r.paidStats)} | Earned {inline(r.earnedStats)}`)
		end
	end
	if petsTitle then
		table.insert(head, petsTitle)
	end
	lines(list, head)
	for _, p in card.pets do
		local text = string.format(
			"%-22s %-10s %-9s sz %.2f  %d*  sk %s  %s%s %-8s %s  %s",
			string.sub(tostring(p.name), 1, 22),
			tostring(p.rarity),
			tostring(p.va),
			tonumber(p.sz) or 0,
			tonumber(p.stars) or 0,
			tostring(p.sk),
			if p.lk then "L" else "-",
			if p.bd then "B" else "-",
			tostring(p.src),
			if type(p.at) == "number" then os.date("!%Y-%m-%d", p.at) else "?",
			tostring(p.id)
		)
		itemRow(list, text, {
			{
				text = "Origin",
				fn = function()
					showOrigin(p, p.latest)
				end,
			},
			{
				text = if p.fz then "Unlock..." else "Freeze...",
				fn = function()
					actionsPrefill(
						"freeze",
						{ p.id, if p.fz then "off" else "on", if type(p.fz) == "table" then p.fz.c or "" else "" }
					)
				end,
			},
			{
				text = "Remove...",
				fn = function()
					actionsPrefill("petRemove", { p.id })
				end,
				color = C.danger,
			},
		})
	end
	status(`Loaded {who} ({userId})`, "good")
end

-- Journal tab ------------------------------------------------------------------------------------------------------------------

local journalTab = newTab("Journal", 2)
do
	local c = journalTab.controls
	local r1 = row(c)
	currentLabel(r1)
	local kindsBox = box(r1, "kinds: coins,buy,petIn (blank: all)", 300)
	local fromBox = box(r1, "from YYYY-MM-DD", 150)
	local toBox = box(r1, "to YYYY-MM-DD", 150)
	local page = 1
	local pages = 1
	local pageLabel: TextLabel? = nil
	local function load(fresh: boolean)
		local userId = needPlayer()
		if not userId then
			return
		end
		local kinds = {}
		for k in string.gmatch(kindsBox.Text, "[%w]+") do
			table.insert(kinds, k)
		end
		local ok, data, err = ask("journal", {
			userId = userId,
			kinds = if #kinds > 0 then kinds else nil,
			from = parseDay(fromBox.Text, false),
			to = parseDay(toBox.Text, true),
			page = page,
			fresh = fresh,
		})
		local list = journalTab.list
		clear(list)
		if not ok then
			status(err or "journal failed", "bad")
			return
		end
		pages = data.pages
		if pageLabel then
			local missing = if data.missing > 0 then `, {data.missing} unreadable` else ""
			pageLabel.Text = `page {data.page}/{data.pages}  ({data.total} events, {data.stored} stored pages{missing})`
		end
		local out = {}
		if data.daysUnavailable then
			table.insert(out, "Daily history unavailable | showing journal windows")
		elseif data.days then
			table.insert(out, "UTC days | start to end | windows | drift | sources and sinks")
			for _, r in data.days do
				table.insert(
					out,
					`{os.date("!%Y-%m-%d", r.day * 86400)} | {r.b0} to {r.bal} | {r.n} windows | {r.drift} drift`
				)
				table.insert(out, `   In {inline(r.inn)} | Out {inline(r.out)}`)
			end
			table.insert(out, "Journal windows and large movements")
		end
		for i, e in data.events do
			local check = data.reconciled[tostring(i)] or ""
			table.insert(
				out,
				`{os.date("!%Y-%m-%d %H:%M:%S", e.t)}  {string.format("%-8s", e.k)} {check} {inline(e.d or {})}`
			)
		end
		if #out == 0 then
			table.insert(out, "No events. (An online player's last minutes are still in their server's buffer.)")
		end
		table.insert(out, "")
		table.insert(out, `Kinds: {table.concat(data.kinds, ", ")}`)
		lines(list, out)
		status(`Journal of {userId}: {data.total} event(s)`)
	end
	local r2 = row(c)
	button(r2, "Load", function()
		page = 1
		load(true)
	end, C.ok)
	button(r2, "Newer", function()
		page = math.max(1, page - 1)
		load(false)
	end)
	button(r2, "Older", function()
		page = math.min(pages, page + 1)
		load(false)
	end)
	button(r2, "Coins", function()
		kindsBox.Text = "coins,coinBig"
		page = 1
		load(true)
	end)
	pageLabel = label(r2, "", 430)
end

-- Trades tab ----------------------------------------------------------------------------------------------------------------------

local tradesTab = newTab("Trades", 2)
local openLedger: (id: string) -> () = function(_id: string) end
do
	local c = tradesTab.controls
	local r1 = row(c)
	currentLabel(r1)
	local page = 1
	local pages = 1
	local pageLabel: TextLabel? = nil
	local function load()
		local userId = needPlayer()
		if not userId then
			return
		end
		local ok, data, err = ask("trades", { userId = userId, page = page })
		local list = tradesTab.list
		clear(list)
		if not ok then
			status(err or "trades failed", "bad")
			return
		end
		pages = data.pages
		if pageLabel then
			local dropped = if (data.dropped or 0) > 0 then `, {data.dropped} oldest dropped` else ""
			pageLabel.Text = `page {data.page}/{data.pages} ({data.total} trades{dropped})`
		end
		for _, e in data.trades do
			itemRow(list, `{when(e.at)}  {e.id}  with {e.w}  {e.s}`, {
				{
					text = "Ledger",
					fn = function()
						openLedger(e.id)
					end,
				},
			})
		end
	end
	button(r1, "Load trades", function()
		page = 1
		load()
	end, C.ok)
	button(r1, "Newer", function()
		page = math.max(1, page - 1)
		load()
	end)
	button(r1, "Older", function()
		page = math.min(pages, page + 1)
		load()
	end)
	pageLabel = label(r1, "", 300)
	local r2 = row(c)
	local idBox = box(r2, "trade id", 420)
	button(r2, "Open ledger", function()
		openLedger((string.gsub(idBox.Text, "%s", "")))
	end)
	button(r2, "Revert trade...", function()
		local id = string.gsub(idBox.Text, "%s", "")
		write("revert", { id = id }, `revert {id}`, nil)
	end, C.danger)
end

openLedger = function(id: string)
	local ok, data, err = ask("ledger", { id = id })
	if not ok then
		status(err or "ledger failed", "bad")
		return
	end
	local l = data.ledger
	local body = {
		`Trade {data.id}   {l.state}   {if type(l.at) == "number" then when(l.at) else "?"}`,
		`Decided: {inline(l.m or {})}`,
	}
	for _, sideKey in { "a", "b" } do
		local side = l[sideKey]
		if type(side) == "table" then
			table.insert(body, "")
			table.insert(body, `{string.upper(sideKey)}: {side.n} @{side.un or "?"} ({side.u}) gave {#side.give}:`)
			for _, rec in side.give do
				local got = if type(rec.ot) == "number" then os.date("!%Y-%m-%d", rec.ot) else "?"
				table.insert(
					body,
					`  {data.names[rec.id] or rec.sp}  {rec.ra or "?"}  {rec.va} sz {rec.sz} {rec.stars}* sk {rec.sk}  inc {rec.inc or "?"}/s  src {rec.src or "?"}  got {got}  {rec.id}`
				)
			end
		end
	end
	if #data.reverts > 0 then
		table.insert(body, "")
		table.insert(body, "Reverts:")
		for _, r in data.reverts do
			table.insert(body, `  {r.id}  {r.state}  {if type(r.at) == "number" then when(r.at) else ""}`)
		end
	end
	openDialog(`Ledger {id}`, body, false, false, nil, function(list: Instance)
		if l.state == "committed" and not string.find(id, "-R%d$") then
			itemRow(list, "Revert this trade (both players must be offline)", {
				{
					text = "Revert...",
					fn = function()
						closeDialog()
						write("revert", { id = id }, `revert {id}`, nil)
					end,
					color = C.danger,
				},
			})
		end
	end)
end

-- Actions tab -------------------------------------------------------------------------------------------------------------------------

local actionsTab = newTab("Actions", 4)
do
	local c = actionsTab.controls
	local r0 = row(c)
	currentLabel(r0)
	local hintLabel = label(r0, "", 640)
	local r1 = row(c)
	local fieldHints = {
		coins = { "delta (+/-)", "", "", "", "" },
		heater = { "tier 1-12", "", "", "", "" },
		petAdd = { "species id or name", "variant (normal)", "size 0.8-2.6", "stars 1-5", "Spark 1-9" },
		item = { "item key", "earned / paid", "signed change", "", "" },
		itemLock = { "item key", "earned / paid", "freeze qty / 0 lift", "case id", "" },
		freeze = { "pet uid or account", "on / off / hold", "case id", "minutes (optional)", "" },
		petRemove = { "pet uid", "", "", "", "" },
		boost = { "heatRush / incomeRush", "minutes (0 clears)", "", "", "" },
	} :: { [string]: { string } }
	local fields: { TextBox } = {}
	local function paint(k: string)
		local hints: { string } = fieldHints[k] or {}
		for i, f in fields do
			local h = hints[i] or ""
			f.PlaceholderText = h
			f.Visible = h ~= ""
		end
		local shown = {}
		for _, h in hints do
			if h ~= "" then
				table.insert(shown, h)
			end
		end
		hintLabel.Text = `{k}: {table.concat(shown, " | ")}`
	end
	local actionKind, setActionKind = cycle(
		r1,
		{ "coins", "heater", "petAdd", "petRemove", "boost", "freeze", "item", "itemLock", "warn", "note" },
		130,
		function(k: string)
			paint(k)
		end
	)
	for i = 1, 5 do
		fields[i] = box(r1, "", if i == 1 then 220 else 140)
	end
	local function speciesId(text: string): string
		local t = string.lower(trim(text))
		for _, sp in (if hello then hello.species else {}) do
			if string.lower(sp.id) == t or string.lower(sp.name) == t then
				return sp.id
			end
		end
		return trim(text)
	end
	button(r1, "Preview action", function()
		local userId = needPlayer()
		if not userId then
			return
		end
		local k = actionKind()
		local function v(i: number): string
			return trim(fields[i].Text)
		end
		local act: { [string]: any } = { k = k }
		if k == "coins" then
			act.delta = tonumber(v(1))
		elseif k == "heater" then
			act.tier = tonumber(v(1))
		elseif k == "petAdd" then
			act.sp = speciesId(v(1))
			act.va = if v(2) ~= "" then v(2) else "normal"
			act.sz = tonumber(v(3)) or 1
			act.stars = tonumber(v(4))
			act.sk = tonumber(v(5))
		elseif k == "item" or k == "itemLock" then
			act.sku = v(1)
			act.origin = if v(2) == "" then "earned" else v(2)
			if k == "item" then
				act.delta = tonumber(v(3))
			else
				act.k = "freeze"
				act.scope = "item"
				act.n = tonumber(v(3))
				act.on = act.n ~= 0
				act.caseId = if v(4) ~= "" then v(4) else nil
			end
		elseif k == "freeze" then
			local mode = v(2)
			if mode ~= "on" and mode ~= "off" and mode ~= "hold" then
				status("Choose on, hold or off", "bad")
				return
			end
			act.scope = if v(1) == "account" then "account" else "pet"
			act.uid = if act.scope == "pet" then v(1) else nil
			act.on = mode ~= "off"
			if mode == "hold" then
				act.hold = true
			end
			if v(3) ~= "" then
				act.caseId = v(3)
			end
			if v(4) ~= "" then
				local minutes = tonumber(v(4))
				if not minutes or minutes < 1 or minutes % 1 ~= 0 then
					status("Whole minutes required", "bad")
					return
				end
				act.untilAt = os.time() + 60 * minutes
			end
		elseif k == "petRemove" then
			act.uid = v(1)
		elseif k == "boost" then
			act.b = v(1)
			act.minutes = tonumber(v(2))
		end
		write("act", { target = userId, act = act }, `{k} for {userId}`, loadProfile)
	end, C.ok)
	paint("coins")

	local r2 = row(c)
	label(r2, "Moderation", 100, C.text)
	button(r2, "Kick...", function()
		local userId = needPlayer()
		if userId then
			write("kick", { target = userId }, `kick {userId}`, nil)
		end
	end, C.danger)
	local banBox = box(r2, "ban hours (0 = until unbanned)", 240, "24")
	button(r2, "Ban...", function()
		local userId = needPlayer()
		local hours = tonumber(banBox.Text)
		if not hours then
			status("ban hours: a number (0 = until unbanned)", "bad")
			return
		end
		if userId then
			write("ban", { target = userId, seconds = math.floor(hours * 3600) }, `ban {userId}`, loadProfile)
		end
	end, C.danger)
	button(r2, "Unban...", function()
		local userId = needPlayer()
		if userId then
			write("unban", { target = userId }, `unban {userId}`, loadProfile)
		end
	end)

	local staffRole = cycle(r2, { "Helper", "Moderator", "Admin", "revoke" }, 120)
	button(r2, "Staff...", function()
		local uid = needPlayer()
		if uid then
			write("staff", { target = uid, role = staffRole() }, `staff role for {uid}`, nil)
		end
	end)
	local r3 = row(c)
	label(r3, "Rollback", 100, C.text)
	local versionBox = box(r3, "version id", 420)
	button(r3, "List versions", function()
		local userId = needPlayer()
		if not userId then
			return
		end
		local ok, data, err = ask("versions", { userId = userId })
		local list = actionsTab.list
		clear(list)
		if not ok then
			status(err or "versions failed", "bad")
			return
		end
		textBlock(list, "Stored versions, newest first (one backup per UTC hour, kept 30 days after overwrite):", C.dim)
		for _, ver in data.versions do
			itemRow(
				list,
				`{when(ver.created)}  coins {ver.coins}  heater {ver.heater}  pets {ver.pets}  save v{ver.ver}  {ver.version}`,
				{
					{
						text = "Use",
						fn = function()
							versionBox.Text = ver.version
						end,
					},
				}
			)
		end
	end)
	button(r3, "Roll back...", function()
		local userId = needPlayer()
		if userId then
			write("rollback", { target = userId, version = trim(versionBox.Text) }, `rollback {userId}`, loadProfile)
		end
	end, C.danger)

	local function listCases()
		local uid = needPlayer()
		if not uid then
			return
		end
		local ok, rows, err = ask("cases", { userId = uid })
		if not current or current.userId ~= uid then
			return
		end
		local list = actionsTab.list
		clear(list)
		if not ok then
			status(err or "Cases unavailable", "bad")
			return
		end
		textBlock(
			list,
			`Evidence for {uid} | {#rows} cases | Decisions do not change a profile or impose a ban.`,
			C.dim
		)
		for _, case in rows do
			local function decide(confirm: boolean)
				if not current or current.userId ~= uid then
					status("Select this player again", "bad")
					return
				end
				write(
					"confirmCase",
					{ target = uid, caseId = case.id, confirm = confirm },
					`Review {case.id} for {uid}`,
					listCases
				)
			end
			local choices: { ButtonSpec } = {}
			if case.state == "open" or case.recheck then
				table.insert(choices, {
					text = if case.recheck then "Recheck..." else "Confirm...",
					fn = function()
						decide(true)
					end,
				})
			end
			if case.recoverable then
				table.insert(choices, {
					text = "Recovery...",
					fn = function()
						if current and current.userId == uid then
							write(
								"recovery",
								{ target = uid, caseId = case.id },
								`Recovery {case.id} for {uid}`,
								listCases
							)
						end
					end,
				})
			end
			if case.state ~= "overturned" then
				table.insert(choices, {
					text = "Overturn...",
					fn = function()
						decide(false)
					end,
				})
			end
			itemRow(list, `{case.id} | {case.state} | {case.signal} | {when(case.at)}`, choices)
			if case.reference then
				textBlock(list, tostring(case.reference), C.dim)
			end
		end
	end
	button(r3, "Cases", listCases)

	actionsPrefill = function(k: string, values: { string })
		showTab("Actions")
		setActionKind(k)
		for i, f in fields do
			f.Text = values[i] or ""
		end
		status(`Prefilled {k}: check the fields, then Preview action`)
	end
end

applyFix = function(target: number, act: any)
	setCurrent(target, nil)
	if act.k == "petRemove" then
		actionsPrefill("petRemove", { act.uid })
	elseif act.k == "petAdd" then
		actionsPrefill("petAdd", {
			act.sp,
			act.va or "normal",
			tostring(act.sz or 1),
			tostring(act.stars or 1),
			if act.sk then tostring(act.sk) else "",
		})
	end
end

-- Audit tab ------------------------------------------------------------------------------------------------------------------------------

local auditTab = newTab("Audit", 1)
do
	local r = row(auditTab.controls)
	local function load(userId: number?)
		local ok, data, err = ask("audit", { userId = userId })
		local list = auditTab.list
		clear(list)
		if not ok then
			status(err or "audit failed", "bad")
			return
		end
		textBlock(
			list,
			`{if userId then "Player " .. userId else "All admin actions"} ({data.total}), newest first`,
			C.dim
		)
		for _, e in data.entries do
			lines(list, {
				`{when(e.at)}  [{e.phase}]  {e.byName or e.by} -> {e.target or "live-ops"}  {inline(e.act)}`,
				`    reason: {e.reason or ""}{if e.note then "   note: " .. e.note else ""}`,
				`    before {inline(e.before or {})}   after {inline(e.after or {})}`,
			})
		end
	end
	button(r, "All actions", function()
		load(nil)
	end, C.ok)
	button(r, "This player", function()
		local userId = needPlayer()
		if userId then
			load(userId)
		end
	end)
	currentLabel(r)
end

-- Start ------------------------------------------------------------------------------------------------------------------------------------

local ok, data, err = ask("hello")
-- Roster initialization can outlast LocalScript startup on a cold server.
for _ = 1, 45 do
	if ok or err ~= "not an admin" then
		break
	end
	task.wait(1)
	ok, data, err = ask("hello")
end
if not ok then
	status(`Not available: {err}`, "bad")
	bannerText.Text = "NO ACCESS"
	return
end
hello = data
channel = data.channel
local roleText = `{data.role.name}{if data.role.live then ", live" else ""}{if data.studio then ", Studio" else ""}`
whoText.Text = `{data.name} ({roleText})`
paintChannel()
showTab("Live-ops")
refreshLive()
