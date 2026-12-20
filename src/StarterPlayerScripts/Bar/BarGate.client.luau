local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bar")).Gate
local SwingDoor = require(script.Parent.Parent:WaitForChild("Doors"):WaitForChild("SwingDoor"))

local BARTENDER_ATTRIBUTE = "Bartender"

local player = Players.LocalPlayer
local gate = Workspace:WaitForChild("Club"):WaitForChild("Bar"):WaitForChild("BarGate")
local blocker = gate:WaitForChild("Blocker") :: BasePart

local function updateBlocker()
	blocker.CanCollide = player:GetAttribute(BARTENDER_ATTRIBUTE) ~= true
end

SwingDoor.bind(gate, Config, function(other)
	return other:GetAttribute(BARTENDER_ATTRIBUTE) == true
end)

player:GetAttributeChangedSignal(BARTENDER_ATTRIBUTE):Connect(updateBlocker)
updateBlocker()
