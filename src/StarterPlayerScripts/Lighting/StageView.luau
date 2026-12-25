local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lighting")).StageView
local TaggedZones = require(script.Parent:WaitForChild("TaggedZones"))

local ZONE_TAG = "StageViewZone"
local SETTLED = 0.002

local StageView = { level = 0 }

local zones = TaggedZones.new(ZONE_TAG)

RunService:BindToRenderStep("StageView", Enum.RenderPriority.Camera.Value + 2, function(deltaTime: number)
	local target = zones:nearness(Workspace.CurrentCamera.CFrame.Position, Config.FadeDistance)
	local level = StageView.level + (target - StageView.level) * (1 - math.exp(-deltaTime / Config.SmoothingSeconds))
	StageView.level = if math.abs(target - level) < SETTLED then target else level
end)

return StageView
