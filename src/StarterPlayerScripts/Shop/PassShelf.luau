local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bar = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bar"))
local Inventory = require(ReplicatedStorage.Config:WaitForChild("Inventory"))
local ItemView = require(script.Parent.ItemView)
local Passes = require(ReplicatedStorage.Config:WaitForChild("Passes"))

local FROM = Vector3.new(-0.3, 0.22, -1)
local OWNED = "Owned"
local TITLE_ON = "Equip Title"
local TITLE_OFF = "Unequip Title"
local QUEUE = "Open the DJ Queue"

local player = Players.LocalPlayer
local art =
	player:WaitForChild("PlayerGui"):WaitForChild("ShopMenu"):WaitForChild("Templates"):WaitForChild("PassArt") :: ImageLabel
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local PassShelf = {}

local function showIcon(view: ViewportFrame, icon: string)
	local image = art:Clone()
	image.Image = icon
	image.Visible = true
	image.Parent = view
end

function PassShelf.showJar(view: ViewportFrame): ItemView.Shot
	local look = Passes.TipJar.View
	local model = ReplicatedStorage:WaitForChild("PartyProps"):WaitForChild("TipJar"):Clone()
	model:PivotTo(CFrame.identity)
	model.Parent = view
	return ItemView.frame(view, look.tall, look.focus, FROM)
end

local function itemFor(id: string, isOwned: () -> boolean, buy: () -> ())
	local info = Passes[id]
	return {
		id = id,
		short = info.Name,
		name = if id == "TipJar" then info.Name else `{info.Name} Pass`,
		about = info.About,
		accent = info.Accent,
		pass = id,
		robuxLabel = "Buy for ",
		show = function(view: ViewportFrame): ItemView.Shot?
			showIcon(view, info.Icon)
			return nil
		end,
		owned = function(): string?
			return if isOwned() then OWNED else nil
		end,
		blocked = function(): string?
			return if isOwned() then OWNED else nil
		end,
		buyRobux = buy,
		staysOpen = true,
	}
end

function PassShelf.items()
	local vip = itemFor("Vip", function(): boolean
		return player:GetAttribute("Vip") == true
	end, function()
		remotes.Vip_Buy:FireServer()
	end)
	vip.equipText = function(): string?
		if not player:GetAttribute("Vip") then
			return nil
		end
		return if player:GetAttribute("Title") == "Vip" then TITLE_OFF else TITLE_ON
	end
	vip.equip = function()
		remotes.Title_Toggle:FireServer("Vip")
	end
	local dj = itemFor("DJ", function(): boolean
		return player:GetAttribute("DJ") == true
	end, function()
		remotes.DJPass_Buy:FireServer()
	end)
	dj.equipText = function(): string?
		return if player:GetAttribute("DJ") then QUEUE else nil
	end
	dj.equip = function()
		player.PlayerGui.Music.Show:Fire()
	end
	local double = itemFor("DoubleCash", function(): boolean
		return player:GetAttribute("DoubleCash") == true
	end, function()
		remotes.DoubleCash_Buy:FireServer()
	end)
	local bartender = itemFor("Bartender", function(): boolean
		return Bar.Gate.BartenderPassId ~= 0 and player:GetAttribute("Bartender") == true
	end, function()
		if Bar.Gate.BartenderPassId ~= 0 then
			MarketplaceService:PromptGamePassPurchase(player, Bar.Gate.BartenderPassId)
		end
	end)
	local jar = itemFor("TipJar", function(): boolean
		return player:GetAttribute("TipJar") ~= nil
	end, function()
		remotes.TipJar_Action:FireServer("Buy")
	end)
	jar.equipText = function(): string?
		local isOn = player:GetAttribute("TipJar")
		if isOn == nil then
			return nil
		end
		return if isOn then Inventory.UnequipText else Inventory.EquipText
	end
	jar.equip = function()
		remotes.TipJar_Action:FireServer("Pack")
	end
	return { vip, dj, double, bartender, jar }
end

return PassShelf
