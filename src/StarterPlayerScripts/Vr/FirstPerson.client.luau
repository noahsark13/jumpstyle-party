local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))

local player = Players.LocalPlayer

local function lock()
	if player.CameraMode ~= Enum.CameraMode.LockFirstPerson then
		player.CameraMode = Enum.CameraMode.LockFirstPerson
	end
end

local function faceOut(seat: BasePart)
	local camera = Workspace.CurrentCamera
	camera.CFrame = CFrame.lookAlong(camera.CFrame.Position, seat.CFrame.LookVector * Vector3.new(1, 0, 1))
end

local function watch(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
		local seat = humanoid.SeatPart
		if seat then
			faceOut(seat)
		end
	end)
end

Headset.whenOn(function()
	player:GetPropertyChangedSignal("CameraMode"):Connect(lock)
	lock()
	player.CharacterAdded:Connect(watch)
	if player.Character then
		watch(player.Character)
	end
end)
