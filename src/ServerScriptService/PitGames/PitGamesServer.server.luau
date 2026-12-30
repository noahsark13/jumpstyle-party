local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.PitGames)
local Station = require(script.Parent.Station)

local games = {
	Pool = require(script.Parent.Games.Pool),
	Darts = require(script.Parent.Games.Darts),
	Pong = require(script.Parent.Games.Pong),
}

local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PG_Action")
local pit = Workspace:WaitForChild("Club"):WaitForChild("GamesPit")
local anchors = pit:WaitForChild("Stations")

local stations = {}
local lastAction: { [Player]: number } = {}

for _, anchor in anchors:GetChildren() do
	local key = anchor:GetAttribute("Game")
	local modelName = anchor:GetAttribute("Table")
	local rules = games[key]
	local model = pit:FindFirstChild(modelName)
	if anchor:IsA("BasePart") and rules and model then
		table.insert(stations, Station.new(anchor, model, key, rules))
	else
		warn(`[PitGames] station {anchor.Name} has no game or table`)
	end
end

local function stationOf(player: Player)
	for _, station in stations do
		if station:has(player) then
			return station
		end
	end
	return nil
end

actionRemote.OnServerEvent:Connect(function(player: Player, kind: unknown, data: unknown)
	local now = os.clock()
	if type(kind) ~= "string" or now - (lastAction[player] or 0) < Config.ActionGuardSeconds then
		return
	end
	lastAction[player] = now
	local station = stationOf(player)
	if station then
		station:act(player, kind, data)
	end
end)

local function leaveAll(player: Player)
	local station = stationOf(player)
	if station then
		station:leave(player)
	end
end

Players.PlayerRemoving:Connect(function(player: Player)
	leaveAll(player)
	lastAction[player] = nil
end)

task.spawn(function()
	while true do
		task.wait(0.5)
		for _, station in stations do
			for _, player in table.clone(station.players) do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				local away = not root
					or not humanoid
					or humanoid.Health <= 0
					or (root.Position - station.anchor.Position).Magnitude > Config.LeaveDistance
				if player:GetAttribute("Down") then
					station:passOut(player)
				elseif away then
					station:leave(player)
				end
			end
		end
	end
end)
