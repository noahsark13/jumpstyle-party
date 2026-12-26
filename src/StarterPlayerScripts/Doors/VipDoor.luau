local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Passes")).Vip
local SwingDoor = require(script.Parent:WaitForChild("SwingDoor"))

local ATTRIBUTE = "Vip"

local player = Players.LocalPlayer
local isLocking = Config.PassId ~= 0 or RunService:IsStudio()

local VipDoor = {}

local function mayEnter(other: Player): boolean
	return not isLocking or other:GetAttribute(ATTRIBUTE) == true
end

function VipDoor.bind(door: Instance, swing: SwingDoor.Swing)
	local blocker = door:WaitForChild("Blocker") :: BasePart
	local prompt = blocker:WaitForChild("PromptSpot"):WaitForChild("DoorPrompt") :: ProximityPrompt
	prompt.ActionText = Config.DoorText
	local function update()
		local isLocked = not mayEnter(player)
		blocker.CanCollide = isLocked
		prompt.Enabled = isLocked
	end
	SwingDoor.bind(door, swing, mayEnter)
	player:GetAttributeChangedSignal(ATTRIBUTE):Connect(update)
	update()
end

return VipDoor
