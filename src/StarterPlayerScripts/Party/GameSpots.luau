local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Throwables")).KeepClear

local TABLE_TAG = "GameTable"

local GameSpots = {}

local player = Players.LocalPlayer
local pit = Workspace:WaitForChild("Club"):WaitForChild("GamesPit")
local stations = pit:WaitForChild("Stations")
local tableRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TG_State") :: RemoteEvent
local atTableGame = false

local function isOnStation(at: Vector3): boolean
	for _, anchor in stations:GetChildren() do
		local model = pit:FindFirstChild(anchor:GetAttribute("Table"))
		if model then
			local middle, size = model:GetBoundingBox()
			local from = middle:PointToObjectSpace(at):Abs()
			local room = size / 2 + Vector3.one * Config.Around
			if from.X < room.X and from.Y < room.Y and from.Z < room.Z then
				return true
			end
		end
	end
	return false
end

local function isOnTable(at: Vector3): boolean
	for _, marker in CollectionService:GetTagged(TABLE_TAG) do
		local away = at - marker.Position
		local flat = Vector3.new(away.X, 0, away.Z).Magnitude
		if
			flat < marker:GetAttribute("Radius") + Config.Around
			and away.Y > -Config.TableBelow
			and away.Y < Config.TableAbove
		then
			return true
		end
	end
	return false
end

function GameSpots.covers(at: Vector3): boolean
	return isOnStation(at) or isOnTable(at)
end

function GameSpots.isPlaying(): boolean
	return player:GetAttribute("GameView") == true or atTableGame
end

tableRemote.OnClientEvent:Connect(function(view: any)
	atTableGame = view ~= nil and view.game ~= nil
end)

return GameSpots
