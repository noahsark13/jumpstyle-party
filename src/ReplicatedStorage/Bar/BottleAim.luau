--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Poses = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("BottleService")).Champagne.Poses

local BottleAim = {}

local function fromAngles(yaw: number, pitch: number): Vector3
	return Vector3.new(-math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch))
end

function BottleAim.forward(): Vector3
	return fromAngles(0, math.rad(Poses.readyRise))
end

function BottleAim.clamp(aim: Vector3): Vector3
	if aim ~= aim or aim.Magnitude < 0.01 or aim.Magnitude == math.huge then
		return BottleAim.forward()
	end
	local unit = aim.Unit
	local most = math.rad(Poses.mostTurn)
	local yaw = math.clamp(math.atan2(-unit.X, -unit.Z), -most, most)
	local pitch = math.clamp(math.asin(math.clamp(unit.Y, -1, 1)), math.rad(Poses.lowest), math.rad(Poses.highest))
	return fromAngles(yaw, pitch)
end

return BottleAim
