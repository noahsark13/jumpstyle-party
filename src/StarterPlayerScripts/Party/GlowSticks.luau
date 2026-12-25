local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party"))

local Ribbon = require(script.Parent:WaitForChild("Ribbon"))

local Stick = Config.Stick
local BLACK = Color3.new()
local WHITE = Color3.new(1, 1, 1)
local MAIN_HAND = "Right"

export type Sticks = { hands: { [string]: Model }, ribbons: { [string]: any } }

local GlowSticks = {}

local props = ReplicatedStorage:WaitForChild("PartyProps")

local function paint(model: Model, color: Color3, bright: number)
	local body = model:WaitForChild("Body") :: BasePart
	body.Material = Enum.Material.Neon
	body.Color = BLACK:Lerp(color, bright)
	local cap = model:WaitForChild("Cap") :: BasePart
	cap.Color = color:Lerp(WHITE, Stick.capWhite)
end

function GlowSticks.new(id: string): Sticks
	local info = Config.Items[id]
	local hands = {}
	for _, side in { "Right", "Left" } do
		local model = props:WaitForChild("GlowStick"):Clone()
		paint(model, info.Color, Stick.bright)
		local body = model.Body
		body.Light.Color = info.Color
		body.Light.Enabled = side == MAIN_HAND
		body.Light.Brightness = Stick.light
		hands[side] = model
	end
	return { hands = hands, ribbons = {} }
end

function GlowSticks.burn(sticks: Sticks, id: string)
	local color = Config.Items[id].Color
	for side, model in sticks.hands do
		local body = model:FindFirstChild("Body") :: any
		local ribbon = sticks.ribbons[side] or Ribbon.new(body, "GlowBand", color)
		sticks.ribbons[side] = ribbon
		Ribbon.sweep(ribbon, body.Tip.WorldPosition, body.Base.WorldPosition)
	end
end

function GlowSticks.show(id: string, view: ViewportFrame)
	local info = Config.Items[id]
	for _, side in { -1, 1 } do
		local model = props:WaitForChild("GlowStick"):Clone()
		paint(model, info.Color, Stick.showBright)
		local lean = CFrame.Angles(0, 0, math.rad(Stick.showLean) * side)
		model:PivotTo(
			CFrame.new(info.View.focus) * CFrame.new(0, 0, Stick.showDepth * side) * lean * CFrame.new(-info.View.focus)
		)
		model.Parent = view
	end
end

return GlowSticks
