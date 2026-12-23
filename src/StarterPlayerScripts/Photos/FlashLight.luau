local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))

local FlashLight = {}

function FlashLight.fire(at: CFrame, brightness: number)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.one * 0.1
	part.CFrame = at
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Brightness = brightness
	light.Range = Config.Flash.range
	light.Angle = Config.Flash.angle
	light.Color = Config.Flash.colour
	light.Parent = part
	part.Parent = Workspace.CurrentCamera
	task.delay(Config.Flash.seconds, function()
		local fade = TweenService:Create(light, TweenInfo.new(Config.Flash.fadeSeconds), { Brightness = 0 })
		fade.Completed:Once(function()
			part:Destroy()
		end)
		fade:Play()
	end)
end

return FlashLight
