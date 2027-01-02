local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DJConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))

local Config = DJConfig.MusicZones

local CLEAR_ZONE_TAG = "MusicClearZone"
local QUIET_ZONE_TAG = "MusicQuietZone"
local OPEN_HZ = 20000
local APPLY_EPSILON = 0.002
local MUFFLE_ATTRIBUTE = "MusicMuffle"
local QUIET_ATTRIBUTE = "MusicQuiet"

local player = Players.LocalPlayer
local audioFolder = Workspace:WaitForChild("DJAudio")
local roomFilter = audioFolder:WaitForChild("DJ_RoomFilter") :: AudioFilter
local roomFader = audioFolder:WaitForChild("DJ_RoomFader") :: AudioFader
local voiceFilter = audioFolder:WaitForChild("DJ_VoiceFilter") :: AudioFilter
local voiceFader = audioFolder:WaitForChild("DJ_VoiceFader") :: AudioFader

local clearZones: { BasePart } = {}
local quietZones: { BasePart } = {}
local blend = 0
local quiet = 0
local appliedBlend = -1
local appliedQuiet = -1

local function track(tag: string, zones: { BasePart })
	local function add(instance: Instance)
		if instance:IsA("BasePart") and not table.find(zones, instance) then
			table.insert(zones, instance)
		end
	end
	for _, instance in CollectionService:GetTagged(tag) do
		add(instance)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance)
		local index = table.find(zones, instance :: BasePart)
		if index then
			table.remove(zones, index)
		end
	end)
end

local function listenerPosition(): Vector3
	local character = player.Character
	local root = character and character.PrimaryPart
	if root then
		return root.Position
	end
	return Workspace.CurrentCamera.CFrame.Position
end

local function outsideOf(zones: { BasePart }, position: Vector3): number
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

local function eased(value: number, target: number, deltaTime: number): number
	value += (target - value) * (1 - math.exp(-deltaTime / Config.SmoothingSeconds))
	return if math.abs(target - value) < APPLY_EPSILON then target else value
end

local function stale(value: number, applied: number, target: number): boolean
	return value ~= applied and (value == target or math.abs(value - applied) >= APPLY_EPSILON)
end

local function apply()
	appliedBlend = blend
	appliedQuiet = quiet
	player:SetAttribute(QUIET_ATTRIBUTE, quiet)
	local muffle = player:GetAttribute(MUFFLE_ATTRIBUTE) or 0
	roomFilter.Bypass = math.max(blend, quiet, muffle) <= APPLY_EPSILON
	local roomHz = OPEN_HZ * (Config.DistantCutoffHz / OPEN_HZ) ^ blend
	roomHz *= (Config.QuietCutoffHz / roomHz) ^ quiet
	roomFilter.Frequency = roomHz * (Config.MuffledCutoffHz / roomHz) ^ muffle
	local distance = (1 + (Config.DistantVolume - 1) * blend) * (1 + (Config.MuffledVolume - 1) * muffle)
	local hush = 1 + (Config.QuietVolume - 1) * quiet
	roomFader.Volume = DJConfig.MusicVolume * PlayerSettings.volume("Music") * distance * hush
	voiceFilter.Bypass = roomFilter.Bypass
	voiceFilter.Frequency = roomFilter.Frequency
	local isMine = audioFolder:GetAttribute(DJConfig.Mic.Attribute) == player.UserId
	voiceFader.Volume = if isMine then 0 else DJConfig.Mic.Volume * distance * hush
end

track(CLEAR_ZONE_TAG, clearZones)
track(QUIET_ZONE_TAG, quietZones)

PlayerSettings.observe("Music", apply)
audioFolder:GetAttributeChangedSignal(DJConfig.Mic.Attribute):Connect(apply)
player:GetAttributeChangedSignal(MUFFLE_ATTRIBUTE):Connect(apply)

RunService.Heartbeat:Connect(function(deltaTime: number)
	local position = listenerPosition()
	local blendTarget = if #clearZones == 0 then 0 else outsideOf(clearZones, position)
	local quietTarget = 1 - outsideOf(quietZones, position)
	blend = eased(blend, blendTarget, deltaTime)
	quiet = eased(quiet, quietTarget, deltaTime)
	if stale(blend, appliedBlend, blendTarget) or stale(quiet, appliedQuiet, quietTarget) then
		apply()
	end
end)
