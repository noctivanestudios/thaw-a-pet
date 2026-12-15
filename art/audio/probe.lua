-- roblox-sfx: create every candidate Sound. Generated, do not hand-edit.
local SoundService = game:GetService("SoundService")

local root = SoundService:FindFirstChild("SFXProbe")
if not root then
	root = Instance.new("Folder")
	root.Name = "SFXProbe"
	root.Parent = SoundService
end
root:ClearAllChildren()

local SPEC = {
	{ role = "thaw_sizzle", ids = { 9114858178, 9114858364, 9114542867, 4772620521, 9065756741 } },
	{ role = "ice_crackle", ids = { 1571353871, 140692325552736, 76785701534748, 9114858583, 112737750172501 } },
	{ role = "ice_shatter", ids = { 9125610574, 104849421436739, 122218831341898, 109709695663318, 9118763343 } },
}

local made = 0
for _, role in ipairs(SPEC) do
	local folder = Instance.new("Folder")
	folder.Name = role.role
	folder.Parent = root
	for _, id in ipairs(role.ids) do
		local s = Instance.new("Sound")
		s.Name = tostring(id)
		s.SoundId = "rbxassetid://" .. tostring(id)
		s.Volume = 0
		s.Parent = folder
		made += 1
	end
end

return string.format("created %d sounds across %d roles", made, #SPEC)
