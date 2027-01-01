local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local BoughtNews = require(script.Parent.BoughtNews)
local Config = require(ReplicatedStorage.Config.Shop)
local Profiles = require(ServerScriptService.Profiles.Profiles)

local SPENT_STAT = "ShopRobux"

type Deliver = (Player) -> boolean

local Purchases = {}

local deliveries: { [string]: Deliver } = {}

local function waitFor(player: Player, ready: () -> boolean): boolean
	local deadline = os.clock() + Config.Receipts.WaitSeconds
	while player.Parent and os.clock() < deadline do
		if ready() then
			return true
		end
		task.wait(Config.Receipts.StepSeconds)
	end
	return false
end

local function settle(receipt, deliver: Deliver): Enum.ReceiptDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local loaded = player and waitFor(player, function()
		return Profiles.isLoaded(player)
	end)
	if not player or not loaded then
		return Enum.ReceiptDecision.NotProcessedYet
	end
	if not Profiles.hasReceipt(player, receipt.PurchaseId) then
		local delivered = waitFor(player, function()
			return deliver(player)
		end)
		if not delivered then
			return Enum.ReceiptDecision.NotProcessedYet
		end
		BoughtNews.tell(player)
	end
	if not Profiles.addReceipt(player, SPENT_STAT, receipt.CurrencySpent, receipt.PurchaseId) then
		return Enum.ReceiptDecision.NotProcessedYet
	end
	return Enum.ReceiptDecision.Processed
end

function Purchases.onBought(key: string, deliver: Deliver)
	deliveries[key] = deliver
	local id = Config.Products[key].Id
	if id ~= 0 then
		MarketplaceService:BindReceiptHandler(Enum.ReceiptType.DeveloperProduct, function(receipt)
			return settle(receipt, deliver)
		end, { id })
	end
end

function Purchases.prompt(player: Player, key: string)
	local id = Config.Products[key].Id
	if id ~= 0 then
		MarketplaceService:PromptProductPurchase(player, id)
	elseif RunService:IsStudio() then
		if deliveries[key](player) then
			BoughtNews.tell(player)
		end
	end
end

return Purchases
