local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos")).Pose

local STANDARD_ROOT_HEIGHT = 2

local PhotoPoses = {}

function PhotoPoses.scaleOf(root: BasePart): number
	return root.Size.Y / STANDARD_ROOT_HEIGHT
end

local function scaled(offset: CFrame, scale: number): CFrame
	return offset.Rotation + offset.Position * scale
end

function PhotoPoses.selfie(root: BasePart, offset: Vector3, tilt: number): CFrame
	local scale = PhotoPoses.scaleOf(root)
	local pivot = root.CFrame * CFrame.new(Config.selfieHead * scale) * CFrame.Angles(tilt, 0, 0)
	local at = pivot * ((offset - Config.selfieHead) * scale)
	return CFrame.lookAt(at, pivot.Position)
end

function PhotoPoses.carry(root: BasePart): CFrame
	return scaled(Config.carry, PhotoPoses.scaleOf(root))
end

function PhotoPoses.item(root: BasePart, head: BasePart, item: string, aim: string?): CFrame
	local scale = PhotoPoses.scaleOf(root)
	if item == "Photo" then
		return root.CFrame * scaled(Config.photo, scale)
	elseif aim == "Selfie" then
		return PhotoPoses.selfie(root, Config.selfieHand, 0)
	elseif aim == "Eye" then
		return head.CFrame * scaled(Config.eye, scale)
	end
	return root.CFrame * scaled(Config.rest, scale)
end

return PhotoPoses
