local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VRService = game:GetService("VRService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Vr"))

local Headset = {}

local function place(part: Enum.UserCFrame): CFrame
	local camera = Workspace.CurrentCamera
	local offset = VRService:GetUserCFrame(part)
	return camera.CFrame * (offset.Rotation + offset.Position * camera.HeadScale)
end

function Headset.on(): boolean
	return VRService.VREnabled
end

function Headset.whenOn(callback: () -> ())
	if VRService.VREnabled then
		callback()
		return
	end
	local connection: RBXScriptConnection
	connection = VRService:GetPropertyChangedSignal("VREnabled"):Connect(function()
		if VRService.VREnabled then
			connection:Disconnect()
			callback()
		end
	end)
end

function Headset.head(): CFrame
	return place(Enum.UserCFrame.Head)
end

function Headset.pointer(): Ray
	local hand = place(Enum.UserCFrame.RightHand)
	return Ray.new(hand.Position, hand.LookVector)
end

function Headset.room(gui: LayerCollector): Vector2
	return if VRService.VREnabled then Config.Screen.Canvas else gui.AbsoluteSize
end

return Headset
