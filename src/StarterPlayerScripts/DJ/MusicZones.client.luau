local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DJConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))

local Config = DJConfig.MusicZones

local CLEAR_ZONE_TAG = "MusicClearZone"
local OPEN_HZ = 20000
local APPLY_EPSILON = 0.002
local MUFFLE_ATTRIBUTE = "MusicMuffle"

local player = Players.LocalPlayer
local audioFolder = Workspace:WaitForChild("DJAudio")
local roomFilter = audioFolder:WaitForChild("DJ_RoomFilter") :: AudioFilter
local roomFader = audioFolder:WaitForChild("DJ_RoomFader") :: AudioFader

local zones: { BasePart } = {}
local blend = 0
local applied = -1

local function addZone(instance: Instance)
	if instance:IsA("BasePart") and not table.find(zones, instance) then
		table.insert(zones, instance)
	end
end

local function removeZone(instance: Instance)
	local index = table.find(zones, instance :: BasePart)
	if index then
		table.remove(zones, index)
	end
end

local function listenerPosition(): Vector3
	local character = player.Character
	local root = character and character.PrimaryPart
	if root then
		return root.Position
	end
	return Workspace.CurrentCamera.CFrame.Position
end

local function targetBlend(position: Vector3): number
	if #zones == 0 then
		return 0
	end
	local nearest = 1
	for _, zone in zones do
		local offset = zone.CFrame:PointToObjectSpace(position)
		local half = zone.Size / 2
		local outside = Vector3.new(
			math.max(math.abs(offset.X) - half.X, 0),
			math.max(math.abs(offset.Y) - half.Y, 0),
			math.max(math.abs(offset.Z) - half.Z, 0)
		)
		local fadeDistance = zone:GetAttribute("FadeDistance") or Config.FadeDistance
		nearest = math.min(nearest, outside.Magnitude / fadeDistance)
	end
	return nearest
end

local function apply()
	applied = blend
	local muffle = player:GetAttribute(MUFFLE_ATTRIBUTE) or 0
	roomFilter.Bypass = blend <= APPLY_EPSILON and muffle <= APPLY_EPSILON
	local roomHz = OPEN_HZ * (Config.DistantCutoffHz / OPEN_HZ) ^ blend
	roomFilter.Frequency = roomHz * (Config.MuffledCutoffHz / roomHz) ^ muffle
	local distance = (1 + (Config.DistantVolume - 1) * blend) * (1 + (Config.MuffledVolume - 1) * muffle)
	roomFader.Volume = DJConfig.MusicVolume * PlayerSettings.volume("Music") * distance
end

for _, instance in CollectionService:GetTagged(CLEAR_ZONE_TAG) do
	addZone(instance)
end
CollectionService:GetInstanceAddedSignal(CLEAR_ZONE_TAG):Connect(addZone)
CollectionService:GetInstanceRemovedSignal(CLEAR_ZONE_TAG):Connect(removeZone)

PlayerSettings.observe("Music", apply)
player:GetAttributeChangedSignal(MUFFLE_ATTRIBUTE):Connect(apply)

RunService.Heartbeat:Connect(function(deltaTime: number)
	local target = targetBlend(listenerPosition())
	blend += (target - blend) * (1 - math.exp(-deltaTime / Config.SmoothingSeconds))
	if math.abs(target - blend) < APPLY_EPSILON then
		blend = target
	end
	if blend ~= applied and (blend == target or math.abs(blend - applied) >= APPLY_EPSILON) then
		apply()
	end
end)
