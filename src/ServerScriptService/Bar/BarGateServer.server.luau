local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.Bar).Gate

local BARTENDER_ATTRIBUTE = "Bartender"

local function ownsPass(player: Player): boolean
	if Config.BartenderPassId == 0 then
		return true
	end
	local ok, result = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, Config.BartenderPassId)
	end)
	if not ok then
		warn("[Bar] Bartender pass check failed: " .. tostring(result))
		return false
	end
	return result
end

local function onPlayerAdded(player: Player)
	if ownsPass(player) and player.Parent then
		player:SetAttribute(BARTENDER_ATTRIBUTE, true)
	end
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
	if purchased and passId == Config.BartenderPassId then
		onPlayerAdded(player)
	end
end)

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
