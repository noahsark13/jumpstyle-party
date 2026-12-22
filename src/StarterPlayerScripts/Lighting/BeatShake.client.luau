local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lighting")).BeatShake
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))
local lightingEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_Lighting")

local ZONE_TAG = "BeatShakeZone"
local BIND_NAME = "BeatShake"
local MIN_STRENGTH = 0.01

local player = Players.LocalPlayer

local playing = false
local bpm = 120
local beatAnchor = 0
local strength = 0

lightingEvent.OnClientEvent:Connect(function(packet)
	if type(packet) ~= "table" or packet.kind ~= "state" then
		return
	end
	playing = packet.playing
	bpm = packet.bpm
	beatAnchor = packet.beatAnchor
end)

local function zoneStrength(position: Vector3): number
	local nearest = math.huge
	for _, zone in CollectionService:GetTagged(ZONE_TAG) do
		local offset = zone.CFrame:PointToObjectSpace(position)
		local half = zone.Size / 2
		local outside = Vector3.new(
			math.max(math.abs(offset.X) - half.X, 0),
			math.max(math.abs(offset.Y) - half.Y, 0),
			math.max(math.abs(offset.Z) - half.Z, 0)
		)
		nearest = math.min(nearest, outside.Magnitude)
	end
	return 1 - math.clamp(nearest / Config.FadeDistance, 0, 1)
end

local function targetStrength(): number
	if not playing or GuiService.ReducedMotionEnabled or not PlayerSettings.get("CameraMovement") then
		return 0
	end
	local character = player.Character
	local root = character and character.PrimaryPart
	return if root then zoneStrength(root.Position) else 0
end

RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 1, function(deltaTime: number)
	strength += (targetStrength() - strength) * (1 - math.exp(-deltaTime / Config.SmoothingSeconds))
	if strength < MIN_STRENGTH then
		return
	end

	local beats = (Workspace:GetServerTimeNow() - beatAnchor) * bpm / 60
	local beatIndex = math.floor(beats)
	local sinceBeat = (beats - beatIndex) * 60 / bpm
	local pulse = math.sin(math.min(sinceBeat / Config.PulseSeconds, 1) * math.pi)
	local accent = if beatIndex % Config.AccentBeats == 0 then 1 else Config.OffAccentLevel
	local kick = strength * pulse * accent

	Workspace.CurrentCamera.CFrame *= CFrame.new(0, -kick * Config.DownStuds, -kick * Config.PushStuds)
end)
