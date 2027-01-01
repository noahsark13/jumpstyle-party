local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Inventory"))
local Party = require(ReplicatedStorage.Config:WaitForChild("Party"))
local PartyShelf = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("PartyShelf"))

local player = Players.LocalPlayer
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Party_Action")

local PartyItems = {}

local function itemFor(id: string, isOn: boolean)
	local info = Party.Items[id]
	local function show(view: ViewportFrame)
		return PartyShelf.show(id, view)
	end
	return {
		key = id,
		tab = if info.Make == "Drink" then "Drinks" else "Party",
		short = info.Short or info.Name,
		name = info.Name,
		about = info.About,
		accent = info.Accent,
		isOn = isOn,
		state = if isOn then Inventory.OnText else Inventory.OffText,
		stamp = "",
		draw = show,
		show = show,
		toggle = function()
			actionRemote:FireServer("Pack", id)
		end,
	}
end

function PartyItems.items(): { any }
	local mine = PartyShelf.owned()
	local items = {}
	for _, id in Party.Order do
		if mine[id] ~= nil then
			table.insert(items, itemFor(id, mine[id]))
		end
	end
	return items
end

function PartyItems.start(changed: () -> ())
	player:GetAttributeChangedSignal("PartyOwned"):Connect(changed)
end

return PartyItems
