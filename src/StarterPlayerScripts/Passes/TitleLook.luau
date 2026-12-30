local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BeatClock = require(script.Parent.Parent:WaitForChild("Dancing"):WaitForChild("BeatClock"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Titles"))

local BLACK = Color3.new()
local WHITE = Color3.new(1, 1, 1)
local SWEEP_FROM = Vector2.new(-1, 0)
local SWEEP_TO = Vector2.new(1, 0)
local FOREVER = -1

local TitleLook = {}

local function startSweep(gradient: UIGradient, sweep): Tween
	local info =
		TweenInfo.new(sweep.Seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, FOREVER, false, sweep.Gap)
	gradient.Offset = SWEEP_FROM
	local tween = TweenService:Create(gradient, info, { Offset = SWEEP_TO })
	tween:Play()
	return tween
end

local function startGlow(label: TextLabel, glow, color: Color3): Tween
	local direction = if glow.Reverses then Enum.EasingDirection.InOut else Enum.EasingDirection.Out
	local info = TweenInfo.new(glow.Seconds, glow.Easing, direction, FOREVER, glow.Reverses, glow.Gap)
	label.TextColor3 = glow.From
	local tween = TweenService:Create(label, info, { TextColor3 = color })
	tween:Play()
	return tween
end

local function beatSwell(): number
	local bpm, beats = BeatClock.read()
	if not bpm or GuiService.ReducedMotionEnabled then
		return 0
	end
	return (1 - beats % 1) ^ 2
end

local function followBeat(label: TextLabel, beat, color: Color3): RBXScriptConnection
	return RunService.RenderStepped:Connect(function()
		label.TextColor3 = beat.From:Lerp(color, beatSwell())
	end)
end

local function pulseEdge(stroke: UIStroke, edge): RBXScriptConnection
	return RunService.RenderStepped:Connect(function()
		stroke.Color = edge.Rest:Lerp(edge.Peak, beatSwell())
	end)
end

local function pulseLevel(pulse, elapsed: number): number
	local level = 0
	for _, hit in pulse.Hits do
		local since = elapsed - hit
		if since >= 0 then
			level = math.max(level, math.clamp(1 - (since - pulse.Hold) / pulse.Fade, 0, 1))
		end
	end
	return level
end

local function startPulse(label: TextLabel, pulse, color: Color3): RBXScriptConnection
	local stroke = label:FindFirstChildOfClass("UIStroke") :: UIStroke
	local began = os.clock() - math.random() * pulse.Every
	return RunService.RenderStepped:Connect(function()
		local level = pulseLevel(pulse, (os.clock() - began) % pulse.Every)
		label.TextColor3 = pulse.From:Lerp(color, level)
		if pulse.Bloom then
			stroke.Color = BLACK:Lerp(WHITE, level)
		end
	end)
end

local function layPlate(frame: Frame, plate)
	frame.BackgroundTransparency = if plate then 0 else 1
	frame.Edge.Enabled = plate ~= nil
	frame.Gloss.Visible = plate ~= nil and not GuiService.ReducedMotionEnabled
	frame.Title.Size = UDim2.fromScale(1, if plate then plate.TextHeight else 1)
	if plate then
		frame.UIGradient.Color = plate.Fill
		frame.Edge.Transparency = plate.Edge.Clear
		frame.Gloss.BackgroundTransparency = 0
	end
end

local function writeLetters(label: TextLabel, item)
	local shine = label:FindFirstChild("Shine") :: TextLabel
	local text = table.concat(string.split(item.Text, ""), item.LetterGap or Config.LetterGap)
	label.Text = text
	label.FontFace = item.Font
	label.TextColor3 = item.Color
	label.TextTransparency = 0
	label.UIStroke.Color = BLACK
	label.UIStroke.Transparency = Config.EdgeClear
	label.UIGradient.Enabled = item.Fill ~= nil
	if item.Fill then
		label.UIGradient.Color = item.Fill
	end
	shine.Text = text
	shine.FontFace = item.Font
	shine.TextTransparency = 0
	shine.Visible = item.Shine ~= nil and not GuiService.ReducedMotionEnabled
end

function TitleLook.dress(frame: Frame, id: string): () -> ()
	local item = Config.Items[id]
	local label = frame:FindFirstChild("Title") :: TextLabel
	local tweens: { Tween } = {}
	local motion: RBXScriptConnection? = nil
	frame.UIAspectRatioConstraint.AspectRatio = item.Ratio
	layPlate(frame, item.Plate)
	writeLetters(label, item)
	if not GuiService.ReducedMotionEnabled then
		if item.Shine then
			label.Shine.TextColor3 = item.Shine.Color
			table.insert(tweens, startSweep(label.Shine.UIGradient, item.Shine))
		end
		if item.Plate then
			table.insert(tweens, startSweep(frame.Gloss.UIGradient, item.Plate.Gloss))
		end
		if item.Glow then
			table.insert(tweens, startGlow(label, item.Glow, item.Color))
		end
		if item.Pulse then
			motion = startPulse(label, item.Pulse, item.Color)
		end
	end
	if item.Beat then
		motion = followBeat(label, item.Beat, item.Color)
	elseif item.Plate then
		motion = pulseEdge(frame.Edge, item.Plate.Edge)
	end
	return function()
		for _, tween in tweens do
			tween:Cancel()
		end
		if motion then
			motion:Disconnect()
		end
	end
end

function TitleLook.fade(frame: Frame, id: string, near: boolean)
	local info = TweenInfo.new(Config.Tag.FadeSeconds)
	local plate = Config.Items[id].Plate
	local label = frame:FindFirstChild("Title") :: TextLabel
	local function to(object: Instance, property: string, shown: number)
		TweenService:Create(object, info, { [property] = if near then shown else 1 }):Play()
	end
	to(label, "TextTransparency", 0)
	to(label.Shine, "TextTransparency", 0)
	to(label.UIStroke, "Transparency", Config.EdgeClear)
	if plate then
		to(frame, "BackgroundTransparency", 0)
		to(frame.Edge, "Transparency", plate.Edge.Clear)
		to(frame.Gloss, "BackgroundTransparency", 0)
	end
end

function TitleLook.height(id: string): number
	return Config.Items[id].Height
end

function TitleLook.accent(id: string): { Color3 }
	local item = Config.Items[id]
	local color = if item.Fill then item.Fill.Keypoints[2].Value else item.Color
	return { color:Lerp(BLACK, Config.Preview.TopDim), color:Lerp(BLACK, Config.Preview.BottomDim) }
end

return TitleLook
