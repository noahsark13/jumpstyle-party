local Players = game:GetService("Players")

local ATTRIBUTE = "HandsBusy"

local player = Players.LocalPlayer

local function isBusy(character: Model): boolean
	local tool = character:FindFirstChildOfClass("Tool")
	return tool ~= nil
		and (
			tool:GetAttribute("PhotoItem") == "Camera"
			or tool:GetAttribute("PartyItem") ~= nil
			or tool:GetAttribute("TipJar") ~= nil
		)
end

local function watch(character: Model)
	local function draw()
		if player.Character == character then
			player:SetAttribute(ATTRIBUTE, isBusy(character) or nil)
		end
	end
	character.ChildAdded:Connect(draw)
	character.ChildRemoved:Connect(draw)
	draw()
end

player.CharacterAdded:Connect(watch)
if player.Character then
	watch(player.Character)
end
