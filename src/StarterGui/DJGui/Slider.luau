local UserInputService = game:GetService("UserInputService")

local BoothTheme = require(script.Parent:WaitForChild("BoothTheme"))

local RESET_DIM = BoothTheme.Colors.Faint
local RESET_MOVED = BoothTheme.Colors.White
local RESET_TOLERANCE = 0.01

local Slider = {}

function Slider.isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

function Slider.isMove(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

function Slider.tintReset(button: ImageButton?, value: number, neutral: number, range: number)
	if button then
		button.ImageColor3 = if math.abs(value - neutral) > range * RESET_TOLERANCE then RESET_MOVED else RESET_DIM
	end
end

function Slider.bind(track, minVal, maxVal, onChange, neutral: number, resetButton: ImageButton?)
	local fill = track:WaitForChild("Fill")
	local handle = track:WaitForChild("Handle")
	local dragging = false
	local halfHandle = handle.Size.X.Offset / 2
	local center = if minVal < 0 then -minVal / (maxVal - minVal) else 0
	BoothTheme.accent(fill, "BackgroundColor3")

	local function setVisual(val)
		local t = (val - minVal) / (maxVal - minVal)
		t = math.clamp(t, 0, 1)
		fill.Position = UDim2.fromScale(math.min(t, center), 0)
		fill.Size = UDim2.fromScale(math.abs(t - center), 1)
		handle.Position = UDim2.new(t, -halfHandle, 0.5, -handle.Size.Y.Offset / 2)
		Slider.tintReset(resetButton, val, neutral, maxVal - minVal)
	end

	if resetButton then
		resetButton.MouseButton1Click:Connect(function()
			setVisual(neutral)
			onChange(neutral)
		end)
	end

	handle.MouseButton1Down:Connect(function()
		dragging = true
	end)
	UserInputService.InputEnded:Connect(function(input)
		if Slider.isPress(input) then
			dragging = false
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not dragging or not Slider.isMove(input) then
			return
		end
		local absPos = track.AbsolutePosition
		local absSize = track.AbsoluteSize
		local rel = math.clamp((input.Position.X - absPos.X) / absSize.X, 0, 1)
		local val = minVal + (maxVal - minVal) * rel
		setVisual(val)
		onChange(val)
	end)

	return setVisual, function()
		return dragging
	end
end

return Slider
