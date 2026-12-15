--!strict
-- Pet nicknames (GAME_SPEC rev 50, owner playtest 2026-12-04: "add the ability to rename pets").
-- Unit (also offline under Lune):
-- * Logic/PetNameLogic.sanitize, the one validator: "" clears; trimmed, runs of any kind of space
--   collapsed; at most 20 characters counted as code points (multi-byte letters too) and 200 bytes
--   as sent; valid UTF-8 only (truncated, overlong, surrogates refused); no control characters
--   (newlines, tabs, DEL, C1), no invisible or text-direction characters, at most two combining marks
--   in a row; spaces only refused ("name blank"). A random sweep: the result is always clean and
--   sanitizing it again changes nothing. `repair` (load): a stored name that is no longer valid is
--   dropped; Data/Migrate.sanitize applies it to every pet.
-- * Display rules: the nickname titles the pet with its species as a chip; evolution keeps the chosen
--   pet's nickname (else the first other input's); a trade drops it; the pen's names attribute keeps
--   names with ';', '=' and '%' intact per slot.
-- * Logic/RenameLayout on the HUD device frames, keyboard down and up (half the screen's height, more
--   than the 181 of 402 px Studio gives the iPhone 17 Pro): 48 px controls, one 12 px gap, nothing
--   overlaps, everything inside the body, and the name box above the keyboard on every touch frame.
-- * The detail's Rename button (CollectionLayout.detail) on the same frames: 48 x 48, inside, one gap
--   after the name (pane, landscape page) or beside the model above the chips (narrow page), clear
--   of the name, chips, model, Back, lines and actions with a 20-character nickname.
-- Engine (Play with a player, t.skip otherwise; the filter is a stub except in the TextService test):
-- rename own pet (raw text saved, the filtered text published to the pen and follower tags), refuse
-- another player's uid, an oversize string, a number, spam, a pet in a trade, a filter error, a pet
-- released while the filter ran and a second request in flight; evolution keeps the nickname.
-- Codex audit 2026-12-09 M6: Guard's cap and the handler's limit are separate buckets (offline and engine).

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

-- Engine services, read only when a test needs them (the offline Lune runner has none).
local function service(name: string): any
	local ok, s = pcall(function()
		return game:GetService(name)
	end)
	return if ok then s else nil
end

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetNameLogic = require(Shared.Logic.PetNameLogic) :: any
local RenameLayout = require(Shared.Logic.RenameLayout) :: any
local CollectionLayout = require(Shared.Logic.CollectionLayout) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local PetInfo = require(Shared.Logic.PetInfo) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local UiText = require(Shared.Config.UiText) :: any
local Migrate = require(ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("Migrate")) :: any

local EPS = 1e-6
local G = 12
local LONG, INVALID, BLANK = PetNameLogic.LONG, PetNameLogic.INVALID, PetNameLogic.BLANK

-- HUD device frames (as tests/PetsPanel.spec) with the screen height (px) for the keyboard check.
local DEVICES: { any } = {
	{ name = "320 px safe width (small portrait phone)", w = 320, h = 548, touch = true },
	{ name = "667x375 phone", w = 666, h = 316, touch = true, screenH = 375 },
	{ name = "Galaxy A06 800x360", w = 705, h = 280, touch = true, screenH = 360 },
	{ name = "Galaxy A16", w = 685, h = 280, touch = true, screenH = 360 },
	{ name = "iPhone 17 Pro", w = 750, h = 323, touch = true, screenH = 402 },
	{ name = "iPhone 16 Pro Max", w = 832, h = 361, touch = true, screenH = 440 },
	{ name = "Fire HD 10", w = 959, h = 541, touch = true, screenH = 600 },
	{ name = "iPad 10th gen", w = 1179, h = 761, touch = true, screenH = 820 },
	{ name = "Average Windows", w = 1365, h = 710, touch = false },
	{ name = "HD 1080", w = 1919, h = 1021, touch = false },
	{ name = "Console 1080 (Large)", w = 1919, h = 1021, touch = false, large = true },
	{ name = "portrait phone 390x750", w = 390, h = 750, touch = true },
	{ name = "narrow desktop window 560x800", w = 560, h = 800, touch = false },
}
local TOP_BAR = 58 -- px above the safe frame (Studio presets in Play)

-- The panel body in logical px and its top edge in the safe frame (HudController: card insets 16 /
-- 64 / 16 / 16, the card centred), and the HUD scale.
local function bodyOf(dev: any): (number, number, number, number)
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
	local cw, ch = HudLayout.card(l)
	local card = HudLayout.cardRect(l)
	return cw - 32, ch - 80, card.y + 64, scale
end

-- The keyboard's top edge in body px when it takes half of the screen's height.
local function keyTopOf(dev: any): number
	local w, h, top, scale = bodyOf(dev)
	local _ = w + h
	local screenH = dev.screenH or (dev.h + TOP_BAR + 21)
	local kbTopSafe = screenH * 0.5 - TOP_BAR -- px from the safe frame's top
	return kbTopSafe / scale - top
end

local function near(a: number, b: number): boolean
	return math.abs(a - b) < EPS
end

local function inside(r: any, w: number, h: number): boolean
	return r.x >= -EPS and r.y >= -EPS and r.x + r.w <= w + EPS and r.y + r.h <= h + EPS and r.w >= 0 and r.h >= 0
end

local function apart(a: any, b: any): boolean
	return not HudLayout.overlaps(a, b)
end

local function checker(t: any, tag: string): (string, boolean) -> ()
	return function(what: string, ok: boolean)
		t.expect(`{tag} {what}:{ok}`).toBe(`{tag} {what}:true`)
	end
end

-- 0.45 em a character (as PetsPanel.spec measureReal), greedy word wrap.
local function measureReal(text: string, width: number, titleSize: number?): (number, number)
	local size = titleSize or 18
	local cw = 0.45 * size
	local lines, widest = 0, 0
	for _, para in string.split(text, "\n") do
		local x = 0
		lines += 1
		for _, word in string.split(para, " ") do
			local ww = (utf8.len(word) or #word) * cw
			if x > 0 and x + cw + ww > width then
				lines += 1
				widest = math.max(widest, x)
				x = ww
			else
				x += (if x > 0 then cw else 0) + ww
			end
		end
		widest = math.max(widest, x)
	end
	return widest, lines * size
end

local function sanitized(raw: any): string
	local clean, why = PetNameLogic.sanitize(raw)
	return if clean ~= nil then `ok:{clean}` else `no:{why}`
end

return function(t: any)
	t.test("Rename validator: lengths, UTF-8, control characters, trimming, empty clears", function()
		local cases: { { any } } = {
			{ "", "ok:" }, -- clears the name
			{ "Biscuit", "ok:Biscuit" },
			{ "  Biscuit  ", "ok:Biscuit" },
			{ "Mr   Fluffy", "ok:Mr Fluffy" },
			{ "Mr\u{A0}\u{3000}\u{2003}Fluffy", "ok:Mr Fluffy" }, -- no-break, ideographic, em space
			{ "   ", `no:{BLANK}` },
			{ "\u{3000}\u{A0}", `no:{BLANK}` },
			{ string.rep("a", 20), `ok:{string.rep("a", 20)}` },
			{ string.rep("a", 21), `no:{LONG}` },
			{ " " .. string.rep("a", 20) .. "   ", `ok:{string.rep("a", 20)}` }, -- trimmed first
			{ string.rep("ü", 20), `ok:{string.rep("ü", 20)}` }, -- 40 bytes, 20 characters
			{ string.rep("雪", 20), `ok:{string.rep("雪", 20)}` }, -- 60 bytes
			{ string.rep("雪", 21), `no:{LONG}` },
			{ string.rep(" ", 201), `no:{LONG}` }, -- over 200 bytes as sent
			{ string.rep("a", 201), `no:{LONG}` },
			{ "a\nb", `no:{INVALID}` },
			{ "a\rb", `no:{INVALID}` },
			{ "a\tb", `no:{INVALID}` },
			{ "\0", `no:{INVALID}` },
			{ "a\u{7F}b", `no:{INVALID}` }, -- DEL
			{ "a\u{85}b", `no:{INVALID}` }, -- C1 next line
			{ "a\u{2028}b", `no:{INVALID}` }, -- line separator
			{ "a\u{200B}b", `no:{INVALID}` }, -- zero-width space
			{ "\u{202E}tac", `no:{INVALID}` }, -- right-to-left override
			{ "a\u{2066}b", `no:{INVALID}` }, -- isolate
			{ "\u{FEFF}abc", `no:{INVALID}` }, -- byte-order mark
			{ "a\u{AD}b", `no:{INVALID}` }, -- soft hyphen
			{ "\u{3164}", `no:{INVALID}` }, -- Hangul filler (looks blank)
			{ "\xFF", `no:{INVALID}` },
			{ "abc\xC3", `no:{INVALID}` }, -- truncated sequence
			{ "\xC0\xAF", `no:{INVALID}` }, -- overlong '/'
			{ "\xED\xA0\x80", `no:{INVALID}` }, -- a surrogate
			{ "e\u{301}", "ok:e\u{301}" },
			{ "e\u{301}\u{302}", "ok:e\u{301}\u{302}" },
			{ "e\u{301}\u{302}\u{303}", `no:{INVALID}` }, -- stacked marks
			{ "50% off; =x", "ok:50% off; =x" },
		}
		for i, c in cases do
			t.expect(`{i} {sanitized(c[1])}`).toBe(`{i} {c[2]}`)
		end
		for _, bad in { 5, true, {}, false } :: { any } do
			t.expect(sanitized(bad)).toBe(`no:{INVALID}`)
		end
		t.expect(PetNameLogic.MAX_CHARS).toBe(20)
		-- every reason has a toast, and the length one names the limit
		for _, code in { LONG, INVALID, BLANK, "name filter", "renaming" } do
			t.expect(type(UiText.reason[code])).toBe("string")
		end
		t.expect(string.find(UiText.reason[LONG], tostring(PetNameLogic.MAX_CHARS), 1, true) ~= nil).toBe(true)

		-- random sweep: whatever comes in, a clean name goes out, and a second pass changes nothing
		local POOL = { "a", "Z", " ", "  ", "\u{A0}", "\u{3000}", "ü", "雪", "\u{301}", "\n", "\u{200B}", "%", ";" }
		local rng = Random.new(50)
		for _ = 1, 600 do
			local parts = {}
			for _ = 1, rng:NextInteger(0, 26) do
				table.insert(parts, POOL[rng:NextInteger(1, #POOL)])
			end
			local raw = table.concat(parts)
			local clean = PetNameLogic.sanitize(raw)
			if clean ~= nil and clean ~= "" then
				local again = PetNameLogic.sanitize(clean)
				t.expect(again).toBe(clean)
				t.expect((utf8.len(clean) :: number) <= PetNameLogic.MAX_CHARS).toBe(true)
				t.expect(string.sub(clean, 1, 1) ~= " " and string.sub(clean, -1) ~= " ").toBe(true)
				t.expect(string.find(clean, "  ", 1, true)).toBe(nil)
				t.expect(string.find(clean, "\n", 1, true)).toBe(nil)
			end
		end

		-- load repair: a stored name that is not valid any more is dropped or cleaned
		local function repaired(nk: any): string
			local value, fixed = PetNameLogic.repair(nk)
			return `{tostring(value)}|{fixed}`
		end
		t.expect(repaired(nil)).toBe("nil|false")
		t.expect(repaired("Biscuit")).toBe("Biscuit|false")
		t.expect(repaired("  Biscuit ")).toBe("Biscuit|true")
		t.expect(repaired("")).toBe("nil|true")
		t.expect(repaired(5)).toBe("nil|true")
		t.expect(repaired("a\nb")).toBe("nil|true")
		t.expect(repaired(string.rep("a", 25))).toBe("nil|true")

		-- Data/Migrate.sanitize applies it on load (additive field, no version bump)
		local data: any = {
			version = 2,
			pets = {
				a = { id = "a", sp = PetsConfig.list[1].id, sz = 1, va = "normal", stars = 1, nk = "Pebble" },
				b = { id = "b", sp = PetsConfig.list[1].id, sz = 1, va = "normal", stars = 1, nk = "x\ny" },
				c = { id = "c", sp = PetsConfig.list[1].id, sz = 1, va = "normal", stars = 1 },
			},
		}
		Migrate.run(data)
		t.expect(data.version).toBe(Migrate.CURRENT)
		local fixes = Migrate.sanitize(data)
		t.expect(data.pets.a.nk).toBe("Pebble")
		t.expect(data.pets.b.nk).toBe(nil)
		t.expect(data.pets.c.nk).toBe(nil)
		t.expect(table.find(fixes, "pets[b].nk") ~= nil).toBe(true)
		t.expect(table.find(fixes, "pets[a].nk")).toBe(nil)
	end)

	t.test("Rename display: title and species chip, evolution keeps the chosen name, a trade drops it", function()
		t.expect(PetNameLogic.title(nil, "Mossbun")).toBe("Mossbun")
		t.expect(PetNameLogic.title("", "Mossbun")).toBe("Mossbun")
		t.expect(PetNameLogic.title("Pebble", "Mossbun")).toBe("Pebble")
		local title, chip = PetNameLogic.heading("Pebble", "Mossbun")
		t.expect(`{title}|{chip}`).toBe("Pebble|Mossbun")
		title, chip = PetNameLogic.heading(nil, "Mossbun")
		t.expect(`{title}|{tostring(chip)}`).toBe("Mossbun|nil")
		-- the chosen pet (first) wins; else the first other input with a name; "" is no name
		t.expect(PetNameLogic.evolvedName({ { nk = "A" }, { nk = "B" }, { nk = "C" } })).toBe("A")
		t.expect(PetNameLogic.evolvedName({ {}, { nk = "B" }, { nk = "C" } } :: { any })).toBe("B")
		t.expect(PetNameLogic.evolvedName({ { nk = "" }, {}, { nk = "C" } } :: { any })).toBe("C")
		t.expect(PetNameLogic.evolvedName({ {}, {}, {} })).toBe(nil)
		-- a trade: the moved copy has no name, the sender's record is untouched
		local rec = { id = "x", sp = "s", nk = "Pebble", stars = 2 }
		local moved = PetNameLogic.forTransfer(rec)
		t.expect(moved.nk).toBe(nil)
		t.expect(moved.stars).toBe(2)
		t.expect(rec.nk).toBe("Pebble")
	end)

	t.test("Rename pen names attribute: per slot, active slots only, any text round-trips", function()
		local exhibit = { ["1"] = "a", ["3"] = "b", ["4"] = "c", ["9"] = "d" }
		local shown = { a = "Pebble", b = "50% off; =x", c = "", d = "Late" }
		local text = PetNameLogic.encodeShow(exhibit, 4, function(id: string): string?
			return shown[id]
		end)
		t.expect(text).toBe("1=Pebble;3=50%25 off%3B %3Dx") -- slot 4 has no name, slot 9 is not active
		local back = PetNameLogic.decodeShow(text)
		t.expect(back[1]).toBe("Pebble")
		t.expect(back[3]).toBe("50% off; =x")
		t.expect(back[4]).toBe(nil)
		t.expect(back[9]).toBe(nil)
		-- malformed entries are skipped
		local odd = PetNameLogic.decodeShow("0=a;15=b;x=y;2=;5=ok;;7")
		t.expect(odd[5]).toBe("ok")
		local n = 0
		for _ in odd do
			n += 1
		end
		t.expect(n).toBe(1)
		t.expect(next(PetNameLogic.decodeShow(nil))).toBe(nil)
		-- random names from awkward characters survive the trip on every slot
		local POOL = { "a", "%", ";", "=", "%3B", " ", "雪", "#", "%%" }
		local rng = Random.new(7)
		for _ = 1, 200 do
			local names: { [string]: string } = {}
			local map: { [string]: string } = {}
			for slot = 1, 14 do
				local parts = {}
				for _ = 1, rng:NextInteger(1, 8) do
					table.insert(parts, POOL[rng:NextInteger(1, #POOL)])
				end
				map[tostring(slot)] = `p{slot}`
				names[`p{slot}`] = table.concat(parts)
			end
			local decoded = PetNameLogic.decodeShow(PetNameLogic.encodeShow(map, 14, function(id: string): string?
				return names[id]
			end))
			for slot = 1, 14 do
				t.expect(decoded[slot]).toBe(names[`p{slot}`])
			end
		end
	end)

	t.test("Rename step layout on the HUD device frames, with and without a phone keyboard", function()
		t.expect(RenameLayout.GAP).toBe(G)
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local keys: { any } = { false }
			if dev.touch then
				table.insert(keys, keyTopOf(dev))
			end
			for _, key in keys do
				local keyTop = if key == false then nil else key :: number
				local L = RenameLayout.step(w, h, keyTop)
				local check = checker(t, `{dev.name} {if keyTop then "keyboard" else "no keyboard"}`)
				check("box 48 tall", near(L.box.h, 48))
				check("buttons 48 tall", near(L.cancel.h, 48) and near(L.save.h, 48))
				check("buttons same width", near(L.cancel.w, L.save.w))
				check("buttons >= 96", L.cancel.w >= RenameLayout.BUTTON_MIN - EPS)
				check(
					"buttons one gap apart",
					near(L.save.x - (L.cancel.x + L.cancel.w), G) and near(L.save.y, L.cancel.y)
				)
				check("box >= 200 wide in a row", L.form ~= "row" or L.box.w >= RenameLayout.BOX_MIN - EPS)
				if L.form == "row" then
					check("row: box, Cancel, Save one gap apart", near(L.cancel.x - (L.box.x + L.box.w), G))
					check("row: one line", near(L.box.y, L.cancel.y))
				else
					check("stack: buttons one gap under the box", near(L.cancel.y - (L.box.y + 48), G))
				end
				local parts = { L.box, L.cancel, L.save }
				if L.title then
					table.insert(parts, L.title)
					check("title above the box", L.title.y + L.title.h + G <= L.box.y + EPS)
				end
				if L.hint then
					table.insert(parts, L.hint)
					check("hint under the buttons", L.hint.y >= L.save.y + 48 + G - EPS)
				end
				for i, a in parts do
					check(`part {i} inside the body`, inside(a, w, h))
					for j, b in parts do
						if j > i then
							check(`parts {i}/{j} apart`, apart(a, b))
						end
					end
				end
				if keyTop then
					check("keyboard leaves room for the box", keyTop >= 48)
					check("box above the keyboard", not L.covered and L.box.y + 48 <= keyTop + EPS)
					check("buttons above the keyboard in a row", L.form ~= "row" or L.save.y + 48 <= keyTop + EPS)
				else
					check("title and hint without a keyboard", L.title ~= nil and L.hint ~= nil)
				end
			end
		end
		-- a keyboard over the whole body: the box first, at the top, flagged as covered
		local L = RenameLayout.step(568, 184, 0)
		t.expect(L.box.y).toBe(0)
		t.expect(L.title).toBe(nil)
		t.expect(L.hint).toBe(nil)
		t.expect(L.covered).toBe(true)
		-- landscape phones get one row; the 320 px portrait phone the stack
		local A06w, A06h = bodyOf(DEVICES[3])
		t.expect(RenameLayout.step(A06w, A06h, nil).form).toBe("row")
		local Pw, Ph = bodyOf(DEVICES[1])
		t.expect(RenameLayout.step(Pw, Ph, nil).form).toBe("stack")
	end)

	t.test("Rename button in the Pets detail: 48 px, one gap from the name, clear of everything", function()
		local longestSpecies = PetsConfig.list[1]
		for _, s in PetsConfig.list do
			if utf8.len(s.name) > utf8.len(longestSpecies.name) then
				longestSpecies = s
			end
		end
		local ref = PetInfo.reference()
		local nick = string.rep("W", PetNameLogic.MAX_CHARS)
		-- a nicknamed pet: the species chip first, then the worst-case chips
		local chipTexts = { longestSpecies.name }
		local chipExtra = { 0 }
		for i, c in ref.chips do
			table.insert(chipTexts, c)
			table.insert(chipExtra, ref.chipExtra[i] or 0)
		end
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local form = CollectionLayout.choose(w, h, ref, measureReal)
			local L = CollectionLayout.panel(w, h, { form = form })
			local box = L.pane or { x = 0, y = 0, w = w, h = h }
			local D = CollectionLayout.detail(box.w, box.h, not L.wide)
			local check = checker(t, dev.name)
			local r = D.rename
			check("Rename is 48 x 48", near(r.w, 48) and near(r.h, 48))
			check("Rename inside the detail", inside(r, box.w, box.h))
			if D.form == "row" or D.back == nil then
				check("one gap after the name", near(r.x - (D.title.x + D.title.w), G) and near(r.y, D.title.y))
			else
				check(
					"beside the model, at its top",
					near(r.x, D.preview.x + D.preview.w + G) and near(r.y, D.preview.y)
				)
			end
			local others = { D.preview, D.title, D.info }
			if D.back then
				table.insert(others, D.back)
				check("Back one gap away", HudLayout.distance(r, D.back) >= G - EPS)
			end
			for _, a in D.actions do
				table.insert(others, a)
			end
			for i, o in others do
				check(`apart from part {i}`, apart(r, o))
			end
			for _, title in { nick, "Pebble", longestSpecies.name } do
				local S = CollectionLayout.stats(D, title, chipTexts, ref.values, measureReal, chipExtra)
				check(`{title}: name clear of Rename`, apart(S.title, r))
				check(`{title}: lines under Rename`, S.info.y >= r.y + r.h - EPS or S.info.x >= r.x + r.w)
				local cb = S.chipsBox
				if not S.chipsInInfo then
					check(`{title}: chips clear of Rename`, apart(cb, r))
				end
				-- visual review 2026-12-08: the pane and the row page place the plate-less pencil one gap
				-- after the name's text (S.rename), never past D.rename's place at the row's end
				local sr = S.rename
				check(`{title}: placed Rename 48 x 48`, near(sr.w, 48) and near(sr.h, 48))
				check(`{title}: placed Rename inside`, inside(sr, box.w, box.h) and sr.x <= r.x + EPS)
				check(`{title}: name clear of the placed Rename`, apart(S.title, sr))
				if not S.chipsInInfo then
					check(`{title}: chips clear of the placed Rename`, apart(cb, sr))
				end
				if (D.back == nil and D.chips) or D.form == "row" then
					check(
						`{title}: placed Rename one gap after the name`,
						near(sr.x - (S.title.x + S.title.w), G) and near(sr.y, S.title.y)
					)
				end
			end
		end
	end)

	t.test("Codex M6: a rename charges Guard's bucket and the handler's once each (burst 3, then cooldown)", function()
		local RateLimit =
			require(ServerScriptService:WaitForChild("Server"):WaitForChild("Net"):WaitForChild("RateLimit")) :: any
		local L = PetNameLogic.LIMITS
		t.expect(L.accept ~= L.remote).toBe(true)
		-- six requests at one instant, each through the remote's pipeline: Guard's cap, then the handler's
		local fake: any = {}
		local out = {}
		RateLimit.setClock(function(): number
			return 100
		end)
		local ok, err = pcall(function()
			for _ = 1, 6 do
				if not RateLimit.allow(fake, L.remote, L.remoteRate, L.remoteBurst) then
					table.insert(out, "rate")
				elseif not RateLimit.allow(fake, L.accept, L.rate, L.burst) then
					table.insert(out, "cooldown")
				else
					table.insert(out, "ok")
				end
			end
		end)
		RateLimit.clear(fake)
		RateLimit.setClock(os.clock)
		if not ok then
			error(err, 0)
		end
		-- one shared key gave "ok,ok,rate,rate,rate,rate": the third rename was dropped by Guard
		t.expect(table.concat(out, ",")).toBe("ok,ok,ok,cooldown,rate,rate")
	end)

	-- Engine ----------------------------------------------------------------------------------------

	local function engine(): any?
		local Players = service("Players")
		local RunService = service("RunService")
		local p = QaTarget.player()
		if not RunService or not RunService:IsRunning() or not RunService:IsServer() or not p then
			return nil
		end
		local Server = ServerScriptService:WaitForChild("Server")
		return {
			p = p,
			Players = Players,
			PlayerData = require(Server.Data.PlayerData) :: any,
			Pets = require(Server.Systems.Pets) :: any,
			PetNames = require(Server.Systems.PetNames) :: any,
			Exhibit = require(Server.Systems.Exhibit) :: any,
			Sync = require(Server.Systems.Sync) :: any,
			RateLimit = require(Server.Net.RateLimit) :: any,
			Validate = require(Server.Net.Validate) :: any,
		}
	end

	-- Runs `body` on the tester's live profile with a stub filter ("bad" -> "###"), then restores the
	-- pets, the exhibit, the follower, the filter and the rate limits, pass or fail (LESSONS: grants
	-- leak into later tests).
	local function withProfile(e: any, body: (profile: any) -> ())
		local p = e.p
		local profile = e.PlayerData.get(p)
		t.expect(profile ~= nil).toBe(true)
		e.PlayerData.markQA(p)
		local saved = {
			pets = e.PlayerData.deepCopy(profile.pets),
			album = e.PlayerData.deepCopy(profile.album),
			exhibit = e.PlayerData.deepCopy(profile.exhibit),
			followers = table.clone(profile.followers),
			followSlots = profile.followSlots,
			fused = profile.stats.fused,
		}
		e.PetNames.setFilterForTests(function(_player: Player, text: string): string
			return (string.gsub(text, "[Bb]ad", "###"))
		end)
		e.RateLimit.clear(p)
		local ok, err = (pcall :: any)(body, profile)
		e.PetNames.setFilterForTests(nil)
		e.Pets.setTradeLocked(p, nil)
		e.RateLimit.clear(p)
		profile.pets = saved.pets
		profile.album = saved.album
		table.clear(profile.exhibit)
		for k, v in saved.exhibit do
			profile.exhibit[k] = v
		end
		profile.followers = saved.followers
		profile.followSlots = saved.followSlots
		profile.stats.fused = saved.fused
		e.Sync.petsFull(p)
		e.Exhibit.refresh(p)
		e.Sync.markDirty(p)
		if not ok then
			error(err, 0)
		end
	end

	local function grant(e: any, sp: string?): any
		local species = sp or PetsConfig.list[1].id
		local rec = e.Pets.grant(e.p, { sp = species, sz = 1, va = "normal", sk = 4 }, "qa")
		t.expect(rec ~= nil).toBe(true)
		return rec
	end

	t.test("Rename engine: own pet renamed; the filtered name reaches the follower and pen tags", function()
		local e = engine()
		if not e then
			t.skip("needs Play with a player")
		end
		withProfile(e, function(profile)
			local p = e.p
			local rec = grant(e)
			local ok, why = e.PetNames.rename(p, rec.id, "  Biscuit  ")
			t.expect(`{ok}|{tostring(why)}`).toBe("true|nil")
			t.expect(profile.pets[rec.id].nk).toBe("Biscuit")
			t.expect(e.PetNames.shown(p, rec.id)).toBe("Biscuit")
			-- the follower tag and the pen tag read the replicated attributes (R40: one place each, so
			-- the follower tag is read first, then the pet goes on show)
			profile.followers = { rec.id }
			e.Exhibit.refresh(p)
			t.expect(PetNameLogic.decodeShow(p:GetAttribute("FollowerNames"))[1]).toBe("Biscuit")
			profile.followers = {}
			profile.exhibit["1"] = rec.id
			e.Exhibit.refresh(p)
			if e.Exhibit.slotCount(p) >= 1 then
				t.expect(PetNameLogic.decodeShow(p:GetAttribute("ExhibitNames"))[1]).toBe("Biscuit")
			end
			profile.exhibit["1"] = nil
			profile.followers = { rec.id }
			e.Exhibit.refresh(p)
			-- the raw text is saved; only the filtered one is published
			e.RateLimit.clear(p)
			ok = e.PetNames.rename(p, rec.id, "Bad Cat")
			t.expect(ok).toBe(true)
			t.expect(profile.pets[rec.id].nk).toBe("Bad Cat")
			t.expect(e.PetNames.shown(p, rec.id)).toBe("### Cat")
			t.expect(PetNameLogic.decodeShow(p:GetAttribute("FollowerNames"))[1]).toBe("### Cat")
			-- Player attributes replicate to every client; a second client's tag text is checked in the
			-- two-client Studio step (docs/notes/RENAME.md), a server test cannot see it
			-- "" clears: the species name shows again
			e.RateLimit.clear(p)
			ok = e.PetNames.rename(p, rec.id, "")
			t.expect(ok).toBe(true)
			t.expect(profile.pets[rec.id].nk).toBe(nil)
			t.expect(e.PetNames.shown(p, rec.id)).toBe(nil)
			t.expect(PetNameLogic.decodeShow(p:GetAttribute("FollowerNames"))[1]).toBe(nil)
		end)
	end)

	-- Codex audit A11: the filter cache kept one entry per distinct rename until the player left. It
	-- now keeps only texts a current record holds as its nickname.
	t.test("audit A11 engine: 40 renames leave only the names current pets hold in the filter cache", function()
		local e = engine()
		if not e then
			t.skip("needs Play with a player")
		end
		withProfile(e, function(profile)
			local p = e.p
			local a, b = grant(e), grant(e)
			e.RateLimit.clear(p)
			t.expect((e.PetNames.rename(p, b.id, "Keeper"))).toBe(true)
			for i = 1, 40 do
				e.RateLimit.clear(p)
				local ok, why = e.PetNames.rename(p, a.id, `Name{i}`)
				t.expect(`{i} {ok} {tostring(why)}`).toBe(`{i} true nil`)
			end
			-- the names records hold: a's latest, b's and any the tester's own pets had cached
			local held: { [string]: boolean } = {}
			for _, rec in profile.pets do
				if type(rec.nk) == "string" then
					held[rec.nk] = true
				end
			end
			local n = 0
			for _ in held do
				n += 1
			end
			t.expect(e.PetNames.cacheSize(p) <= n).toBe(true)
			t.expect(e.PetNames.shown(p, a.id)).toBe("Name40")
			t.expect(e.PetNames.shown(p, b.id)).toBe("Keeper")
			-- clearing a name drops its entry too
			e.RateLimit.clear(p)
			local before = e.PetNames.cacheSize(p)
			t.expect((e.PetNames.rename(p, a.id, ""))).toBe(true)
			t.expect(e.PetNames.cacheSize(p)).toBe(before - 1)
		end)
	end)

	t.test("Rename engine: foreign uid, oversize, a number, spam, trade, filter error and races refused", function()
		local e = engine()
		if not e then
			t.skip("needs Play with a player")
		end
		withProfile(e, function(profile)
			local p = e.p
			local rec = grant(e)
			-- one request with a full bucket (the rate check comes first; the spam case calls rename directly)
			local function try(uid: any, name: any): string
				e.RateLimit.clear(p)
				local ok, why = e.PetNames.rename(p, uid, name)
				return `{ok}|{tostring(why)}`
			end
			-- another player's pet (or any uid not in this profile)
			local foreign = "00000000-0000-0000-0000-000000000000"
			local other = e.Players:GetPlayers()[2]
			local otherProfile = other and e.PlayerData.get(other)
			if otherProfile then
				foreign = next(otherProfile.pets) or foreign
			end
			t.expect(try(foreign, "Thief")).toBe("false|not owned")
			-- the remote's argument specs: an oversize string and a number never reach the handler
			t.expect((e.Validate.args(e.PetNames.SPECS, rec.id, string.rep("a", 201)))).toBe(false)
			t.expect((e.Validate.args(e.PetNames.SPECS, rec.id, 5))).toBe(false)
			t.expect((e.Validate.args(e.PetNames.SPECS, 5, "x"))).toBe(false)
			t.expect((e.Validate.args(e.PetNames.SPECS, rec.id, "x", "extra"))).toBe(false)
			t.expect((e.Validate.args(e.PetNames.SPECS, rec.id, ""))).toBe(true)
			-- and the handler refuses them too
			t.expect(try(rec.id, string.rep("a", 21))).toBe(`false|{LONG}`)
			t.expect(try(rec.id, 5)).toBe(`false|{INVALID}`)
			t.expect(try(rec.id, "a\nb")).toBe(`false|{INVALID}`)
			t.expect(profile.pets[rec.id].nk).toBe(nil)
			-- spam: the burst, then "cooldown"
			e.RateLimit.clear(p)
			local accepted, cooled = 0, 0
			for i = 1, 6 do
				local ok, why = e.PetNames.rename(p, rec.id, `Name{i}`)
				if ok then
					accepted += 1
				elseif why == "cooldown" then
					cooled += 1
				end
			end
			t.expect(`{accepted}|{cooled}`).toBe(`{e.PetNames.BURST}|{6 - e.PetNames.BURST}`)
			-- Codex M6: the same burst behind Guard's charge (as the remote runs): the handler's own bucket
			e.RateLimit.clear(p)
			local seq = {}
			for i = 1, e.PetNames.BURST + 1 do
				if not e.RateLimit.allow(p, e.PetNames.REMOTE, e.PetNames.REMOTE_RATE, e.PetNames.REMOTE_BURST) then
					table.insert(seq, "rate")
				else
					local ok, why = e.PetNames.rename(p, rec.id, `Guarded{i}`)
					table.insert(seq, if ok then "ok" else tostring(why))
				end
			end
			t.expect(table.concat(seq, ",")).toBe(`{string.rep("ok,", e.PetNames.BURST)}cooldown`)
			e.RateLimit.clear(p)
			-- in a trade
			e.Pets.setTradeLocked(p, { rec.id })
			t.expect(try(rec.id, "Traded")).toBe("false|in trade")
			e.Pets.setTradeLocked(p, nil)
			-- the filter errors: refused, nothing changes
			local before = profile.pets[rec.id].nk
			e.PetNames.setFilterForTests(function(): string
				error("filter down")
			end)
			e.RateLimit.clear(p)
			t.expect(try(rec.id, "Fresh")).toBe("false|name filter")
			t.expect(profile.pets[rec.id].nk).toBe(before)
			-- released while the filter ran
			local gone = grant(e)
			e.PetNames.setFilterForTests(function(_player: Player, text: string): string
				e.Pets.remove(p, gone.id)
				return text
			end)
			e.RateLimit.clear(p)
			t.expect(try(gone.id, "Ghost")).toBe("false|not owned")
			-- a second request while one waits for the filter
			e.PetNames.setFilterForTests(function(_player: Player, text: string): string
				task.wait(0.3)
				return text
			end)
			e.RateLimit.clear(p)
			local first: string? = nil
			task.spawn(function()
				first = try(rec.id, "Slow")
			end)
			t.expect(try(rec.id, "Fast")).toBe("false|renaming")
			local deadline = os.clock() + 3
			while first == nil and os.clock() < deadline do
				task.wait(0.05)
			end
			t.expect(first).toBe("true|nil")
			t.expect(profile.pets[rec.id].nk).toBe("Slow")
		end)
	end)

	t.test("Rename engine: evolution keeps the chosen pet's nickname, shown at once", function()
		local e = engine()
		if not e then
			t.skip("needs Play with a player")
		end
		withProfile(e, function(profile)
			local p = e.p
			local a, b, c = grant(e), grant(e), grant(e)
			t.expect((e.PetNames.rename(p, b.id, "Pebble"))).toBe(true)
			local ok, why, result = e.Pets.evolve(p, { a.id, b.id, c.id })
			t.expect(`{ok}|{tostring(why)}`).toBe("true|nil")
			t.expect(result.nk).toBe("Pebble") -- a (chosen) has none: b's
			t.expect(profile.pets[result.id].nk).toBe("Pebble")
			t.expect(e.PetNames.shown(p, result.id)).toBe("Pebble")
			t.expect(e.PetNames.shown(p, b.id)).toBe(nil) -- the input is gone
		end)
	end)

	t.test("Rename engine: the real TextService filter answers for the tester (broadcast)", function()
		local e = engine()
		if not e then
			t.skip("needs Play with a player")
		end
		e.PetNames.setFilterForTests(nil)
		local out, why = e.PetNames.filter(e.p, "Biscuit")
		if out == nil then
			t.skip(`TextService filter unavailable in this session ({tostring(why)}); a live server must pass`)
		end
		t.expect(type(out)).toBe("string")
		t.expect(utf8.len(out :: string)).toBe(utf8.len("Biscuit"))
	end)
end
