--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending")).Poses

local UP = Vector3.yAxis
local STANDARD_ROOT_HEIGHT = 2

local ItemPoses = {}

local function flat(vector: Vector3): Vector3
	local level = Vector3.new(vector.X, 0, vector.Z)
	return if level.Magnitude > 0.01 then level.Unit else -Vector3.zAxis
end

local function tipped(tip: Vector3, lean: Vector3, degrees: number, height: number, lip: number): CFrame
	local angle = math.rad(degrees)
	local up = lean * math.sin(angle) + UP * math.cos(angle)
	local low = lean * math.cos(angle) - UP * math.sin(angle)
	local right = lean:Cross(UP)
	local base = tip - up * height - low * lip
	return CFrame.fromMatrix(base, right, up, right:Cross(up))
end

local function scaleOf(root: BasePart): number
	return root.Size.Y / STANDARD_ROOT_HEIGHT
end

function ItemPoses.hold(root: BasePart): CFrame
	return root.CFrame * CFrame.new(Config.hold * scaleOf(root))
end

function ItemPoses.pour(root: BasePart, tip: Vector3, height: number, lip: number): CFrame
	local lean = flat(tip - root.Position)
	return tipped(tip - lean * Config.pourBack, lean, Config.pourTilt, height, lip)
end

function ItemPoses.pourSpout(root: BasePart, tip: Vector3, spout: Vector3): CFrame
	local lean = flat(tip - root.Position)
	local flatPose = tipped(tip, lean, Config.pourTilt, 0, 0)
	local turned = flatPose * CFrame.Angles(0, -math.pi / 2, 0)
	return turned.Rotation + (tip - turned:VectorToWorldSpace(spout))
end

function ItemPoses.shake(root: BasePart, now: number, height: number): CFrame
	local wave = now * Config.shakeRate * math.pi * 2
	local swing = Vector3.new(0, math.sin(wave), math.sin(wave) * 0.5) * Config.shakeSwing
	return root.CFrame
		* CFrame.new((Config.shake + swing) * scaleOf(root))
		* CFrame.Angles(0, 0, math.rad(Config.shakeTilt))
		* CFrame.new(0, -height / 2, 0)
end

function ItemPoses.drink(root: BasePart, head: BasePart, degrees: number, height: number, lip: number): CFrame
	local mouth = head.CFrame:PointToWorldSpace(Config.sipMouth * scaleOf(root))
	return tipped(mouth, -flat(head.CFrame.LookVector), degrees, height, lip)
end

function ItemPoses.drinkFromHead(root: BasePart, degrees: number, height: number, lip: number): CFrame
	return tipped(Config.sipMouth * scaleOf(root), Vector3.zAxis, degrees, height, lip)
end

return ItemPoses
