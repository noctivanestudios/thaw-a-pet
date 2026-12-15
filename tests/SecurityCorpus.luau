--!strict
-- SAFE-01 (spec rev 166): the hostile argument corpus the remote fuzz specs send (a helper, not a spec):
-- tests/SecurityContract.spec (offline, the Guard layer) and tests/SecurityFuzz.spec (engine, real handlers).
-- One value per entry; nil is its own entry. Instances come from Lune's DOM offline and the engine in Studio.

local SecurityCorpus = {}

-- `instance`: the value is an Instance (offline the DOM emulates them as tables; the oracle,
-- tests/SecurityDomains.verdict, must not take one for a table). `standIn`: a stand-in for another player's
-- Player or character (offline, or a run without a second player): tests/SecurityFuzz.spec refuses to call
-- its run complete with one (Codex test review 2026-12-10 #7).
export type Entry = { label: string, value: any, instance: boolean?, standIn: boolean? }

-- `others` (optional): another player's Player and character to send (Studio with two players); stand-ins
-- otherwise (a Folder for the Player where Instance.new("Player") is not allowed, a Model with a Humanoid),
-- labelled "stand-in ..." and flagged `standIn`.
function SecurityCorpus.values(others: { player: Instance?, character: Instance? }?): { Entry }
	local huge = string.rep("x", 100000)
	local big = {}
	for i = 1, 1000 do
		big[i] = i
	end
	local deep: { [string]: any } = {}
	local cur = deep
	for _ = 1, 200 do
		local nxt = {}
		cur.d = nxt
		cur = nxt
	end
	local cyclic: { [string]: any } = {}
	cyclic.self = cyclic
	local mixed: { [any]: any } = { 1, 2, 3 }
	mixed.a = 1
	mixed[true] = 2
	mixed[0.5] = 3
	local list: { Entry } = {
		{ label = "nil", value = nil },
		{ label = "true", value = true },
		{ label = "false", value = false },
		{ label = "0", value = 0 },
		{ label = "-0", value = -0 },
		{ label = "1", value = 1 },
		{ label = "-1", value = -1 },
		{ label = "0.5", value = 0.5 },
		{ label = "-2.5", value = -2.5 },
		{ label = "2^53", value = 2 ^ 53 },
		{ label = "-2^53", value = -(2 ^ 53) },
		{ label = "1e308", value = 1e308 },
		{ label = "-1e308", value = -1e308 },
		{ label = "NaN", value = 0 / 0 },
		{ label = "+inf", value = math.huge },
		{ label = "-inf", value = -math.huge },
		{ label = "empty string", value = "" },
		{ label = "100,000 bytes", value = huge },
		{ label = "control bytes", value = "a\0b\1\9\10\27\127" },
		{ label = "invalid UTF-8", value = "\255\254\192\128" },
		-- the identifier policy (Validate.invisible): C1, zero-width, bidi, BOM, separators, tags
		{ label = "U+0085 NEL", value = "a\u{85}b" },
		{ label = "U+200B zero-width space", value = "a\u{200B}b" },
		{ label = "U+200D zero-width joiner", value = "a\u{200D}b" },
		{ label = "U+202E right-to-left override", value = "\u{202E}abc" },
		{ label = "U+2066 bidi isolate", value = "a\u{2066}b" },
		{ label = "U+FEFF byte-order mark", value = "\u{FEFF}ab" },
		{ label = "U+2028 line separator", value = "a\u{2028}b" },
		{ label = "U+00AD soft hyphen", value = "a\u{AD}b" },
		{ label = "U+E0041 tag", value = "a\u{E0041}b" },
		{ label = "plain non-ASCII", value = "h\u{E9}llo \u{1F43E}" },
		{ label = "numeric string", value = "5" },
		{ label = "empty table", value = {} },
		{ label = "1,000-entry table", value = big },
		{ label = "mixed-key table", value = mixed },
		{ label = "junk array", value = { 0 / 0, math.huge, "x", {} } :: { any } },
		{ label = "deep table", value = deep },
		{ label = "cyclic table", value = cyclic },
		{ label = "Vector3", value = Vector3.new(0 / 0, 1, 2) },
	}
	local okPart, part = pcall(Instance.new, "Part")
	if okPart then
		table.insert(list, { label = "Part", value = part, instance = true })
		local gone = Instance.new("Part")
		gone:Destroy()
		table.insert(list, { label = "destroyed Part", value = gone, instance = true })
		local character = others and others.character
		if character then
			table.insert(list, { label = "another character", value = character, instance = true })
		else
			local model = Instance.new("Model")
			model.Name = "OtherCharacter"
			Instance.new("Humanoid").Parent = model
			table.insert(list, { label = "stand-in character", value = model, instance = true, standIn = true })
		end
		local player = others and others.player
		if player then
			table.insert(list, { label = "another Player", value = player, instance = true })
		else
			local okPlayer, made = pcall(Instance.new, "Player")
			local stand = if okPlayer then made else Instance.new("Folder")
			table.insert(list, { label = "stand-in Player", value = stand, instance = true, standIn = true })
		end
	end
	return list
end

return SecurityCorpus
