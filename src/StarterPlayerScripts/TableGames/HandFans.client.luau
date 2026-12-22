local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("TableGames")).Fan

local CARDS_LEFT = "CardsLeft"
local STEP_NAME = "HandFans"

local localPlayer = Players.LocalPlayer
local template = ReplicatedStorage:WaitForChild("TableGameProps"):WaitForChild("HandCard")

local folder = Instance.new("Folder")
folder.Name = "HandFans"
folder.Parent = Workspace

local fans: { [Player]: { { part: BasePart, turn: number } } } = {}

local function clear(player: Player)
	for _, card in fans[player] or {} do
		card.part:Destroy()
	end
	fans[player] = nil
end

local function refresh(player: Player)
	local count = player:GetAttribute(CARDS_LEFT)
	if not count or count == 0 then
		clear(player)
		return
	end
	local cards = fans[player] or {}
	fans[player] = cards
	local shown = math.min(count, Config.MaxShown)
	while #cards > shown do
		table.remove(cards).part:Destroy()
	end
	while #cards < shown do
		local part = template:Clone()
		part.Parent = folder
		table.insert(cards, { part = part, turn = 0 })
	end
end

local function watch(player: Player)
	if player ~= localPlayer then
		player:GetAttributeChangedSignal(CARDS_LEFT):Connect(function()
			refresh(player)
		end)
		refresh(player)
	end
end

Players.PlayerAdded:Connect(watch)
Players.PlayerRemoving:Connect(clear)
for _, player in Players:GetPlayers() do
	watch(player)
end

RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function(deltaTime: number)
	local settle = 1 - math.exp(-deltaTime / Config.SettleSeconds)
	for player, cards in fans do
		local root = player.Character and player.Character.PrimaryPart
		if not root then
			continue
		end
		local step = math.min(Config.DegreesPerCard, Config.WidestDegrees / math.max(#cards - 1, 1))
		local grip = root.CFrame
			* CFrame.new(Config.Offset)
			* CFrame.Angles(math.rad(Config.TiltDegrees), 0, 0)
			* CFrame.new(0, -Config.Radius, 0)
		for index, card in cards do
			card.turn += ((index - (#cards + 1) / 2) * step - card.turn) * settle
			card.part.CFrame = grip
				* CFrame.Angles(0, 0, math.rad(card.turn))
				* CFrame.new(0, Config.Radius, -index * Config.CardGap)
		end
	end
end)
