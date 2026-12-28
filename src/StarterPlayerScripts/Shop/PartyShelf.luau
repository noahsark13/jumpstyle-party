local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GlowSticks = require(script.Parent.Parent:WaitForChild("Party"):WaitForChild("GlowSticks"))
local HandDrinks = require(script.Parent.Parent.Party:WaitForChild("HandDrinks"))
local ItemView = require(script.Parent.ItemView)
local Party = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party"))
local Signs = require(script.Parent.Parent.Party:WaitForChild("Signs"))
local Sparkler = require(script.Parent.Parent.Party:WaitForChild("Sparkler"))
local Throwables = require(script.Parent.Parent.Party:WaitForChild("Throwables"))

local DRINKS_TAB = "Drinks"
local PARTY_TAB = "Party"
local FROM = Vector3.new(-0.35, 0.12, -1)
local STRAIGHT = Vector3.new(0, 0, -1)
local LEAN = CFrame.Angles(0, 0, math.rad(-14))

local player = Players.LocalPlayer
local inventory = player:WaitForChild("PlayerGui"):WaitForChild("InventoryMenu")
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Party_Action")

local PartyShelf = {}

local function packed(id: string): boolean?
	local owned = player:GetAttribute("PartyOwned")
	return if owned then HttpService:JSONDecode(owned)[id] else nil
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
		about = if info.About then `{info.About}. {Party.KeepText}` else Party.KeepText,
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
			return if packed(id) == nil then nil else Party.Shelf.owned
		end,
		equipText = function(): string?
			return if packed(id) == nil then nil else Party.Shelf.see
		end,
		equip = function()
			inventory.OpenAt:Fire(if info.Make == "Drink" then DRINKS_TAB else PARTY_TAB, id)
		end,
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
