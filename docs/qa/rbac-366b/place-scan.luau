-- Offline structural scan of a clean Rojo build. Run from the repository root.
-- Print paths and counts only. Never dump role values or scripts.
local fs = require("@lune/fs")
local rbx = require("@lune/roblox")
local g = rbx.deserializePlace(fs.readFile(".rbac-366b-game.rbxl"))
local scripts, delivered, bad, found = 0, 0, 0, {}
local banned = {
	Reader = true,
	Writer = true,
	Locked = true,
	AdminApp = true,
	AdminProtocol = true,
	AdminShared = true,
	AdminRequest = true,
	CaseKind = true,
	RecoveryKind = true,
	StaffKind = true,
}
local private = {
	StaffConfig = true,
	Rbac = true,
	AdminCommands = true,
	StaffAccess = true,
	AdminAgent = true,
	StaffCommand = true,
}
for _, inst in g:GetDescendants() do
	if banned[inst.Name] then
		bad += 1
		print("console node", inst:GetFullName())
	end
	if inst:IsA("LuaSourceContainer") then
		scripts += 1
		if private[inst.Name] then
			found[inst.Name] = true
			assert(inst:IsDescendantOf(g.ServerScriptService), "unexpected mapping")
		end
		if not inst:IsDescendantOf(g.ServerScriptService) and not inst:IsDescendantOf(g.ServerStorage) then
			delivered += 1
			for _, mark in
				{
					"StaffConfig",
					"Config.OWNERS",
					"Rbac.role",
					"Rbac.change",
					"AdminRequest",
					"rank: { [string]: number } = { Helper",
				}
			do
				if string.find(inst.Source, mark, 1, true) then
					bad += 1
					print("review", inst:GetFullName(), mark)
				end
			end
		end
	end
end
for name in private do
	assert(found[name], name)
end
print("total scripts", scripts, "outside server containers", delivered, "unexpected", bad)
assert(bad == 0, "unexpected contents")
