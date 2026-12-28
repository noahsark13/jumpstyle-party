local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bar")).Gate
local PassDoor = require(script.Parent.Parent:WaitForChild("Doors"):WaitForChild("PassDoor"))

local gate = Workspace:WaitForChild("Club"):WaitForChild("Bar"):WaitForChild("BarGate")
PassDoor.bind(gate, Config, "Bartender", Config.BartenderPassId)
