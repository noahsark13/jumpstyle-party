local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Cash = require(ServerScriptService.Cash.Cash)
local Config = require(ReplicatedStorage.Config.Goals)
local EarnedTitles = require(ServerScriptService.Passes.EarnedTitles)
local GoalBook = require(script.Parent.GoalBook)
local LoadGate = require(ServerScriptService.Profiles.LoadGate)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local stateRemote = remotes:WaitForChild("Goals_State") :: RemoteEvent
local actionRemote = remotes:WaitForChild("Goals_Action") :: RemoteEvent

local CLAIMS = {
	Login = GoalBook.claimLogin,
	Quest = GoalBook.claimQuest,
	Achievement = GoalBook.claimAchievement,
}
local KINDS = {
	Login = Enum.AnalyticsEconomyTransactionType.TimedReward.Name,
	Quest = Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
	Achievement = Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
}

local sent: { [Player]: string } = {}
local actedAt: { [Player]: number } = {}

local function push(player: Player)
	local state = GoalBook.state(player)
	if not state then
		return
	end
	local text = HttpService:JSONEncode(state)
	if sent[player] ~= text then
		sent[player] = text
		stateRemote:FireClient(player, state)
		LoadGate.done(player, "Goals")
	end
end

actionRemote.OnServerEvent:Connect(function(player: Player, action: any, which: any)
	local claim = type(action) == "string" and CLAIMS[action]
	local now = os.clock()
	if not claim or now - (actedAt[player] or -math.huge) < Config.ActionGap then
		return
	end
	actedAt[player] = now
	local cash, reason = claim(player, which)
	if cash and reason then
		Cash.adjust(player, cash, reason, KINDS[action], action)
		EarnedTitles.refresh(player)
	end
	push(player)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	sent[player] = nil
	actedAt[player] = nil
end)

while true do
	for _, player in Players:GetPlayers() do
		push(player)
	end
	task.wait(Config.TickSeconds)
end
