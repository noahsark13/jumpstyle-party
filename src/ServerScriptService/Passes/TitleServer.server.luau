local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Config.Titles)
local EarnedTitles = require(script.Parent.EarnedTitles)
local LoadGate = require(ServerScriptService.Profiles.LoadGate)
local Profiles = require(ServerScriptService.Profiles.Profiles)

local TITLE = "Title"
local NONE = "None"
local LOAD_STEP = 0.5

local toggleRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Title_Toggle") :: RemoteEvent
local actedAt: { [Player]: number } = {}

local function owns(player: Player, id: string): boolean
	return player:GetAttribute(Config.Items[id].Attribute) == true
end

local function pick(player: Player, chosen: string): string?
	if chosen == NONE then
		return nil
	elseif Config.Items[chosen] and owns(player, chosen) then
		return chosen
	end
	for _, id in Config.Order do
		if owns(player, id) then
			return id
		end
	end
	return nil
end

local function update(player: Player)
	local chosen = Profiles.titleOf(player)
	if chosen then
		player:SetAttribute(TITLE, pick(player, chosen))
	end
end

local function add(player: Player)
	for _, id in Config.Order do
		player:GetAttributeChangedSignal(Config.Items[id].Attribute):Connect(function()
			update(player)
		end)
	end
	task.spawn(EarnedTitles.checkOwner, player)
	while player.Parent and not Profiles.isLoaded(player) do
		task.wait(LOAD_STEP)
	end
	EarnedTitles.refresh(player)
	update(player)
	LoadGate.done(player, "Title")
end

toggleRemote.OnServerEvent:Connect(function(player: Player, id: any)
	local now = os.clock()
	if type(id) ~= "string" or not Config.Items[id] or not owns(player, id) or not Profiles.isLoaded(player) then
		return
	elseif now - (actedAt[player] or -math.huge) < Config.ActionGap then
		return
	end
	actedAt[player] = now
	Profiles.setTitle(player, if player:GetAttribute(TITLE) == id then NONE else id)
	update(player)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	actedAt[player] = nil
end)
Players.PlayerAdded:Connect(add)
for _, player in Players:GetPlayers() do
	task.spawn(add, player)
end
