--!strict
-- Spec rev 158 (GAME_SPEC §8, §11; owner 2026-12-09: no info about events from zones the player has not
-- unlocked). Pure, runs offline: `lune run tools/sim/run_specs.luau EventGate.spec`.
-- AC1: Logic/EventGate: a chain zone's event only for a profile with that zone, the hub (Core Ice) and
-- server-wide states (weather, aurora, festival) for everyone, the Heartwood only with the Scar unlocked and
-- the Heartwood open; unknown places and garbage views are refused; a zone unlocked later counts at once.
-- AC2: world positions map to their place (lobby and borders: the hub; a zone's footprint: its id; the
-- Heartwood: the Scar plus `inner`), so the client gates (the rare-chase column, the rare beacons) agree.
-- AC3 (source scan): no event system broadcasts a zone event or publishes it as a Workspace attribute: the
-- comet, rare-find and Great Ice sends go through EventGate per player; Core Ice (the hub) and the weather
-- (server-wide) keep their Workspace attributes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config:WaitForChild("Biomes")) :: any
local HeartwoodLayout = require(Shared:WaitForChild("HeartwoodLayout")) :: any
local EventGate = require(Shared.Logic:WaitForChild("EventGate")) :: any
local CoreIceLogic = require(Shared.Logic:WaitForChild("CoreIceLogic")) :: any

local STAMP = 1_800_000_000 -- a valid Heartwood stamp (os.time seconds)

local function read(file: string): string?
	local ok, text = pcall(function()
		local fs = (require :: any)("@lune/fs")
		return fs.readFile(file)
	end)
	return if ok and type(text) == "string" then text else nil
end

-- Code without comments.
local function code(text: string): string
	return (string.gsub(string.gsub(text, "%-%-%[(=*)%[.-%]%1%]", ""), "%-%-[^\n]*", ""))
end

return function(t: any)
	t.test("RV158-AC1 who hears of an event: its zone, the hub for all, the Heartwood when open", function()
		local fresh = { zones = { birch = true }, areas = {} }
		local mid = { zones = { birch = true, amber = true, coral = true }, areas = {} }
		local scar = { zones = { birch = true, sanctum = true }, areas = {} }
		local heart = { zones = { birch = true, sanctum = true }, areas = { [EventGate.INNER] = STAMP } }
		-- a zone's event (a comet, a rare find or chase there)
		t.expect(EventGate.sees(fresh, "birch")).toBe(true)
		t.expect(EventGate.sees(fresh, "coral")).toBe(false)
		t.expect(EventGate.sees(mid, "coral")).toBe(true)
		t.expect(EventGate.sees(mid, "pine")).toBe(false)
		-- the hub (Core Ice) and server-wide states (the weather, the aurora, a festival): everyone
		t.expect(EventGate.HUB).toBe(CoreIceLogic.LOBBY)
		for _, view in { fresh, mid, scar, heart, {}, nil } :: { any } do
			t.expect(EventGate.sees(view, EventGate.HUB)).toBe(true)
			t.expect(EventGate.sees(view, nil, nil)).toBe(true)
		end
		-- the Heartwood (the Great Ice): the Scar unlocked and the Heartwood open
		t.expect(EventGate.sees(fresh, nil, EventGate.INNER)).toBe(false)
		t.expect(EventGate.sees(scar, nil, EventGate.INNER)).toBe(false)
		t.expect(EventGate.sees(heart, nil, EventGate.INNER)).toBe(true)
		t.expect(EventGate.sees(heart, "sanctum", EventGate.INNER)).toBe(true)
		t.expect(EventGate.sees(scar, "sanctum", EventGate.INNER)).toBe(false)
		t.expect(EventGate.sees(scar, "sanctum")).toBe(true) -- the Scar itself is open
		t.expect(EventGate.sees({ zones = {}, areas = { [EventGate.INNER] = STAMP } }, nil, EventGate.INNER))
			.toBe(false)
		-- unknown places and garbage views are refused (fail closed)
		t.expect(EventGate.sees(mid, "atlantis")).toBe(false)
		t.expect(EventGate.sees(heart, nil, "attic")).toBe(false)
		t.expect(EventGate.sees(nil, "birch")).toBe(false)
		t.expect(EventGate.sees("birch", "birch")).toBe(false)
		t.expect(EventGate.sees({ zones = { birch = "yes" } }, "birch")).toBe(false)
		t.expect(EventGate.sees({ zones = "birch" }, "birch")).toBe(false)
		t.expect(
			EventGate.sees({ zones = { birch = true }, areas = { [EventGate.INNER] = "x" } }, nil, EventGate.INNER)
		)
			.toBe(false)
		-- a zone unlocked mid-session counts from the next check (the view is the live profile)
		local live = { zones = { birch = true }, areas = {} }
		t.expect(EventGate.sees(live, "amber")).toBe(false)
		live.zones.amber = true
		t.expect(EventGate.sees(live, "amber")).toBe(true)
		-- every chain zone is gated by its own unlock only
		for _, b in Biomes.list do
			t.expect(`{b.id}: {EventGate.sees({ zones = { [b.id] = true } }, b.id)}`).toBe(`{b.id}: true`)
			t.expect(`{b.id}: {EventGate.sees({ zones = {} }, b.id)}`).toBe(`{b.id}: false`)
		end
		-- recipients: only the players whose view sees it
		local list = {
			{ player = "ana", view = fresh },
			{ player = "ben", view = mid },
			{ player = "cy", view = heart },
		}
		t.expect(table.concat(EventGate.recipients(list, "coral"), ",")).toBe("ben")
		t.expect(table.concat(EventGate.recipients(list, "birch"), ",")).toBe("ana,ben,cy")
		t.expect(table.concat(EventGate.recipients(list, nil, EventGate.INNER), ",")).toBe("cy")
		t.expect(table.concat(EventGate.recipients(list, EventGate.HUB), ",")).toBe("ana,ben,cy")
		-- the inventory names every announcement kind with its place
		for _, kind in { "coreIce", "greatIce", "comet", "rareFind", "rareChase", "weather", "aurora", "festival" } do
			local k = EventGate.KINDS[kind]
			t.expect(`{kind}: {k ~= nil and type(k.how) == "string"}`).toBe(`{kind}: true`)
		end
		t.expect(EventGate.KINDS.coreIce.place).toBe("hub")
		t.expect(EventGate.KINDS.greatIce.place).toBe("inner")
		t.expect(EventGate.KINDS.comet.place).toBe("zone")
		t.expect(EventGate.KINDS.weather.place).toBe("server")
	end)

	t.test("RV158-AC2 world positions map to their place", function()
		local zone, area = EventGate.at(Biomes.HUB_ORIGIN)
		t.expect(zone).toBe(EventGate.HUB)
		t.expect(area).toBe(nil)
		for _, b in Biomes.list do
			local z, a = EventGate.at(b.origin)
			t.expect(`{b.id}: {z} {a}`).toBe(`{b.id}: {b.id} nil`)
		end
		local hz, ha = EventGate.at(HeartwoodLayout.TREE)
		t.expect(hz).toBe(HeartwoodLayout.ZONE)
		t.expect(ha).toBe(EventGate.INNER)
		local scarOnly = { zones = { [HeartwoodLayout.ZONE] = true }, areas = {} }
		t.expect(EventGate.seesAt(scarOnly, Biomes.byId[HeartwoodLayout.ZONE].origin)).toBe(true)
		t.expect(EventGate.seesAt(scarOnly, HeartwoodLayout.TREE)).toBe(false)
		local open = { zones = { [HeartwoodLayout.ZONE] = true }, areas = { [EventGate.INNER] = STAMP } }
		t.expect(EventGate.seesAt(open, HeartwoodLayout.TREE)).toBe(true)
		t.expect(EventGate.seesAt({ zones = { birch = true } }, Biomes.byId.amber.origin)).toBe(false)
		t.expect(EventGate.seesAt({ zones = { birch = true } }, Biomes.byId.birch.origin)).toBe(true)
		t.expect(EventGate.seesAt(nil, Biomes.HUB_ORIGIN)).toBe(true)
	end)

	t.test("RV158-AC3 no zone event is broadcast or published as a Workspace attribute", function()
		local comets = read("src/server/Systems/Comets.luau")
		local rare = read("src/server/Systems/RareFind.luau")
		local great = read("src/server/Systems/GreatIce.luau")
		local core = read("src/server/Systems/CoreIce.luau")
		local weather = read("src/server/Systems/Weather.luau")
		local vouchers = read("src/server/Systems/Vouchers.luau")
		if not (comets and rare and great and core and weather and vouchers) then
			t.skip("needs the sources (the offline runner)")
		end
		for name, src in { Comets = comets, RareFind = rare, GreatIce = great } :: { [string]: any } do
			local c = code(src)
			t.expect(`{name} FireAllClients {string.find(c, "FireAllClients", 1, true) ~= nil}`)
				.toBe(`{name} FireAllClients false`)
			t.expect(`{name} Workspace:SetAttribute {string.find(c, "Workspace:SetAttribute", 1, true) ~= nil}`)
				.toBe(`{name} Workspace:SetAttribute false`)
			t.expect(`{name} EventGate.sees {string.find(c, "EventGate.sees(", 1, true) ~= nil}`)
				.toBe(`{name} EventGate.sees true`)
		end
		-- the hub's Core Ice and the server-wide weather keep their global attributes; the festival its broadcast
		t.expect(string.find(code(core :: string), 'Workspace:SetAttribute("CoreIceLive"', 1, true) ~= nil).toBe(true)
		t.expect(string.find(code(weather :: string), 'Workspace:SetAttribute("Weather"', 1, true) ~= nil).toBe(true)
		-- A purchase only stores a voucher. Redemption emits the single global celebration.
		local festival = 'Net.event("WorldFx"):FireAllClients("festival",'
		local _, sends = string.gsub(code(vouchers :: string), ':FireAllClients%("festival",', "")
		t.expect(sends).toBe(1)
		-- Global toasts include the staff announce command. StaffCommand.spec checks that only confirmed,
		-- filtered text reaches this handler. Keep its exact send inside the announce branch, once.
		local staffToast = 'Net.event("Notify"):FireAllClients("liveOps", { text = intent.reason })'
		local agent = assert(read("src/server/Systems/AdminAgent.luau"), "missing AdminAgent")
		local branch = string.match(code(agent), 'if cmd == "announce" then%s*([^\r\n]+)')
		t.expect(branch).toBe(staffToast)
		local staffSends = 0
		-- Zone events started from the admin console still go through each system's own gated start path.
		local fs = (require :: any)("@lune/fs")
		local hits: { string } = {}
		for _, file in fs.readDir("src/server/Systems") do
			local text = read(`src/server/Systems/{file}`)
			if text then
				for line in string.gmatch(code(text), "[^\n]*FireAllClients[^\n]*") do
					table.insert(hits, `{file}: {string.gsub(line, "^%s+", "")}`)
				end
			end
		end
		table.sort(hits)
		for _, hit in hits do
			local staff = hit == "AdminAgent.luau: " .. staffToast
			if staff then
				staffSends += 1
			end
			local ok = string.find(hit, "Vouchers.luau: " .. festival, 1, true) == 1
				or hit == "BeamRelay.luau: remote:FireAllClients(chunk)"
				or string.find(hit, '^LiveOps%.luau: Net%.event%("Notify"%):FireAllClients%("liveOps"') ~= nil
				or staff
			t.expect(`{hit} {ok}`).toBe(`{hit} true`)
		end
		t.expect(staffSends).toBe(1)
	end)
end
