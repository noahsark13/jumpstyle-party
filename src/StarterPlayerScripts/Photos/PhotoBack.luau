local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))
local TextLayout = require(script.Parent.TextLayout)

export type Box = TextLayout.Box

return TextLayout.new(Config.Back)
