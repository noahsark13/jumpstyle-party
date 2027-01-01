local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Analytics = require(ServerScriptService.Profiles.Analytics)
local Config = require(ReplicatedStorage.Config.Intro).Body

local ARRIVE_AT = "ArriveAt"
local ENTERED_AT = "EnteredAt"

local enterRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Intro_Enter")
local spawnPoint = Workspace:WaitForChild("SpawnLocation") :: SpawnLocation
local random = Random.new()

local waiting: { [Player]: BasePart } = {}
local inside: { [Player]: boolean } = {}

local function arrivalFor(root: BasePart, humanoid: Humanoid): CFrame
	local height = Config.FloorHeight + humanoid.HipHeight + root.Size.Y / 2
	local side = random:NextNumber(-Config.ArriveSpread, Config.ArriveSpread)
	local place = (spawnPoint.CFrame * CFrame.new(side, 0, 0)).Position
	return CFrame.new(place.X, height, place.Z) * spawnPoint.CFrame.Rotation
end

local function release(player: Player)
	inside[player] = true
	local root = waiting[player]
	if not root then
		return
	end
	waiting[player] = nil
	player:SetAttribute(ENTERED_AT, Workspace:GetServerTimeNow())
	root.Anchored = false
end

local function hold(player: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	while player.Parent and not character:IsDescendantOf(Workspace) do
		task.wait()
	end
	task.wait()
	if not player.Parent or player.Character ~= character or inside[player] then
		return
	end
	local arrival = arrivalFor(root, humanoid)
	local wait = Config.WaitAt
	root.Anchored = true
	character:PivotTo(CFrame.new(wait.X, arrival.Y, wait.Z) * arrival.Rotation)
	waiting[player] = root
	player:SetAttribute(ARRIVE_AT, arrival)
	task.wait(Config.GiveUpSeconds)
	if waiting[player] == root then
		character:PivotTo(arrival)
		release(player)
	end
end

local function welcome(player: Player)
	hold(player, player.Character or player.CharacterAdded:Wait())
end

enterRemote.OnServerEvent:Connect(function(player: Player)
	release(player)
	Analytics.entered(player)
end)
Players.PlayerRemoving:Connect(function(player: Player)
	waiting[player] = nil
	inside[player] = nil
end)
Players.PlayerAdded:Connect(welcome)
for _, player in Players:GetPlayers() do
	task.spawn(welcome, player)
end
