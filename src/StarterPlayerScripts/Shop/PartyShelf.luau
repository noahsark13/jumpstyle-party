local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GlowSticks = require(script.Parent.Parent:WaitForChild("Party"):WaitForChild("GlowSticks"))
local HandDrinks = require(script.Parent.Parent.Party:WaitForChild("HandDrinks"))
local Inventory = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Inventory"))
local ItemView = require(script.Parent.ItemView)
local Party = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party"))
local Signs = require(script.Parent.Parent.Party:WaitForChild("Signs"))
local Sparkler = require(script.Parent.Parent.Party:WaitForChild("Sparkler"))
local Throwables = require(script.Parent.Parent.Party:WaitForChild("Throwables"))

local DRINKS_TAB = "Drinks"
local FROM = Vector3.new(-0.35, 0.12, -1)
local STRAIGHT = Vector3.new(0, 0, -1)
local LEAN = CFrame.Angles(0, 0, math.rad(-14))

local player = Players.LocalPlayer
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Party_Action")

local PartyShelf = {}

function PartyShelf.owned(): { [string]: boolean }
	local text = player:GetAttribute("PartyOwned")
	return if text then HttpService:JSONDecode(text) else {}
end

function PartyShelf.show(id: string, view: ViewportFrame): ItemView.Shot?
	local info = Party.Items[id]
	if info.Make == "Sign" then
		Signs.show(id, view)
		ItemView.frame(view, info.View.tall, info.View.focus, STRAIGHT)
		return nil
	end
	if info.Make == "Drink" then
		HandDrinks.show(id, view)
	elseif info.Make == "Throwable" then
		Throwables.show(id, view)
	elseif info.Make == "GlowStick" then
		GlowSticks.show(id, view)
	else
		Sparkler.show(id, view, CFrame.new(info.View.focus) * LEAN * CFrame.new(-info.View.focus))
	end
	return ItemView.frame(view, info.View.tall, info.View.focus, FROM)
end

local function itemFor(id: string)
	local info = Party.Items[id]
	return {
		id = id,
		short = info.Short or info.Name,
		name = info.Name,
		about = `{info.About}\n{Party.KeepText}`,
		accent = info.Accent,
		price = function(): number
			return info.Price
		end,
		fullPrice = info.Price,
		product = info.Product or id,
		show = function(view: ViewportFrame): ItemView.Shot?
			return PartyShelf.show(id, view)
		end,
		owned = function(): string?
			return if PartyShelf.owned()[id] == nil then nil else Party.OwnedText
		end,
		equipText = function(): string?
			local isOn = PartyShelf.owned()[id]
			if isOn == nil then
				return nil
			end
			return if isOn then Inventory.UnequipText else Inventory.EquipText
		end,
		equip = function()
			actionRemote:FireServer("Pack", id)
		end,
		staysOpen = true,
		buy = function()
			actionRemote:FireServer("Buy", id)
		end,
		buyRobux = function()
			actionRemote:FireServer("BuyRobux", id)
		end,
	}
end

function PartyShelf.items(tab: string)
	local items = {}
	for _, id in Party.Order do
		if (Party.Items[id].Make == "Drink") == (tab == DRINKS_TAB) then
			table.insert(items, itemFor(id))
		end
	end
	return items
end

return PartyShelf
