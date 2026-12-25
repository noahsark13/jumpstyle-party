local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GlowSticks = require(script.Parent.Parent:WaitForChild("Party"):WaitForChild("GlowSticks"))
local ItemView = require(script.Parent.ItemView)
local Party = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party"))
local Signs = require(script.Parent.Parent.Party:WaitForChild("Signs"))
local Sparkler = require(script.Parent.Parent.Party:WaitForChild("Sparkler"))

local FROM = Vector3.new(-0.35, 0.12, -1)
local STRAIGHT = Vector3.new(0, 0, -1)
local LEAN = CFrame.Angles(0, 0, math.rad(-14))

local player = Players.LocalPlayer
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Party_Action")

local PartyShelf = {}

local function packed(id: string): boolean?
	local owned = player:GetAttribute("PartyOwned")
	return if owned then HttpService:JSONDecode(owned)[id] else nil
end

local function itemFor(id: string)
	local info = Party.Items[id]
	return {
		id = id,
		short = info.Short or info.Name,
		name = info.Name,
		about = `{info.About}. {Party.KeepText}`,
		accent = info.Accent,
		price = function(): number
			return info.Price
		end,
		fullPrice = info.Price,
		product = info.Product or id,
		show = function(view: ViewportFrame): ItemView.Shot?
			if info.Make == "Sign" then
				Signs.show(id, view)
				ItemView.frame(view, info.View.tall, info.View.focus, STRAIGHT)
				return nil
			end
			if info.Make == "GlowStick" then
				GlowSticks.show(id, view)
			else
				Sparkler.show(id, view, CFrame.new(info.View.focus) * LEAN * CFrame.new(-info.View.focus))
			end
			return ItemView.frame(view, info.View.tall, info.View.focus, FROM)
		end,
		owned = function(): string?
			return if packed(id) == nil then nil else Party.Shelf.owned
		end,
		equipText = function(): string?
			local inBag = packed(id)
			if inBag == nil then
				return nil
			end
			return if inBag then Party.Shelf.unpack else Party.Shelf.pack
		end,
		equip = function()
			actionRemote:FireServer("Pack", id)
		end,
		buy = function()
			actionRemote:FireServer("Buy", id)
		end,
		buyRobux = function()
			actionRemote:FireServer("BuyRobux", id)
		end,
	}
end

function PartyShelf.items()
	local items = {}
	for _, id in Party.Order do
		table.insert(items, itemFor(id))
	end
	return items
end

return PartyShelf
