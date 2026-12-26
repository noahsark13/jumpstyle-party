local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Inventory"))
local PassShelf = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("PassShelf"))
local Passes = require(ReplicatedStorage.Config:WaitForChild("Passes"))

local player = Players.LocalPlayer
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TipJar_Action")

local JarItems = {}

function JarItems.items(): { any }
	local isOn = player:GetAttribute("TipJar")
	if isOn == nil then
		return {}
	end
	return {
		{
			key = "TipJar",
			tab = "Party",
			short = Passes.TipJar.Name,
			name = Passes.TipJar.Name,
			about = Passes.TipJar.About,
			accent = Passes.TipJar.Accent,
			isOn = isOn,
			state = if isOn then Inventory.OnText else Inventory.OffText,
			stamp = "",
			draw = PassShelf.showJar,
			show = PassShelf.showJar,
			toggle = function()
				actionRemote:FireServer("Pack")
			end,
		},
	}
end

function JarItems.start(changed: () -> ())
	player:GetAttributeChangedSignal("TipJar"):Connect(changed)
end

return JarItems
