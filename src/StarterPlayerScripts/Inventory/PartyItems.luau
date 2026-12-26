local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Inventory"))
local Party = require(ReplicatedStorage.Config:WaitForChild("Party"))
local PartyShelf = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("PartyShelf"))

local player = Players.LocalPlayer
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Party_Action")

local PartyItems = {}

local function owned(): { [string]: boolean }
	local text = player:GetAttribute("PartyOwned")
	return if text then HttpService:JSONDecode(text) else {}
end

function PartyItems.equipped(): number
	local count = 0
	for _, isOn in owned() do
		if isOn then
			count += 1
		end
	end
	return count
end

local function itemFor(id: string, isOn: boolean, isFull: boolean)
	local info = Party.Items[id]
	local function show(view: ViewportFrame)
		return PartyShelf.show(id, view)
	end
	return {
		key = id,
		tab = if info.Make == "Drink" then "Drinks" else "Party",
		short = info.Short or info.Name,
		name = info.Name,
		about = if info.About then info.About else "",
		accent = info.Accent,
		isOn = isOn,
		state = if isOn then Inventory.OnText else Inventory.OffText,
		stamp = "",
		blocked = if isFull and not isOn then string.format(Inventory.BagFullText, Party.MostPacked) else nil,
		draw = show,
		show = show,
		toggle = function()
			actionRemote:FireServer("Pack", id)
		end,
	}
end

function PartyItems.items(): { any }
	local mine = owned()
	local isFull = PartyItems.equipped() >= Party.MostPacked
	local items = {}
	for _, id in Party.Order do
		if mine[id] ~= nil then
			table.insert(items, itemFor(id, mine[id], isFull))
		end
	end
	return items
end

function PartyItems.start(changed: () -> ())
	player:GetAttributeChangedSignal("PartyOwned"):Connect(changed)
end

return PartyItems
