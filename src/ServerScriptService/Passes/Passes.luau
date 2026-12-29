--!strict
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local LoadGate = require(ServerScriptService.Profiles.LoadGate)

type Give = (Player) -> ()

local Passes = {}

local gives: { [number]: Give } = {}

local function owns(player: Player, id: number): boolean
	local ok, result = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id)
	end)
	if not ok then
		warn(`[Passes] Check for pass {id} failed: {result}`)
	end
	return ok and result
end

function Passes.watch(id: number, give: Give)
	if id == 0 then
		return
	end
	gives[id] = give
	local function check(player: Player)
		local checked = LoadGate.hold(player)
		if owns(player, id) and player.Parent then
			give(player)
		end
		checked()
	end
	Players.PlayerAdded:Connect(check)
	for _, player in Players:GetPlayers() do
		task.spawn(check, player)
	end
end

function Passes.prompt(player: Player, id: number, give: Give)
	if id ~= 0 then
		MarketplaceService:PromptGamePassPurchase(player, id)
	elseif RunService:IsStudio() then
		give(player)
	end
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, id: number, purchased: boolean)
	local give = gives[id]
	if purchased and give then
		give(player)
	end
end)

return Passes
