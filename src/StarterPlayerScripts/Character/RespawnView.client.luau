local Players = game:GetService("Players")
local VRService = game:GetService("VRService")
local Workspace = game:GetService("Workspace")

local EYE = Vector3.new(0, 3, 12)

Players.LocalPlayer.CharacterAdded:Connect(function(character)
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart
	task.wait()
	local camera = Workspace.CurrentCamera
	if VRService.VREnabled or camera.CameraType ~= Enum.CameraType.Custom then
		return
	end
	camera.CFrame = CFrame.lookAt((root.CFrame * CFrame.new(EYE)).Position, root.Position)
end)
