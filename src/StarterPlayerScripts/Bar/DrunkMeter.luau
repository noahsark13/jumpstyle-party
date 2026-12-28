--!strict
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Drinking = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Drinking"))

local Config = Drinking.Meter
local Stages = Config.stages
local FULL = Drinking.Drunk.full

local TAU = math.pi * 2
local POINTS = 40

local DrunkMeter = {}

local meter = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("BarHud"):WaitForChild("DrunkMeter") :: Frame
local canvas = meter:WaitForChild("Canvas") :: Frame
local edge = canvas:WaitForChild("Edge") :: Path2D
local rest = canvas:WaitForChild("Rest") :: Path2D
local line = canvas:WaitForChild("Line") :: Path2D
local face = canvas:WaitForChild("Face") :: ImageLabel
local faceSize = face.Size
local word = canvas:WaitForChild("Word") :: TextLabel

local thickness: { [Path2D]: number } = {}
for _, path in meter:GetDescendants() do
	if path:IsA("Path2D") then
		thickness[path] = path.Thickness
	end
end

local shownStage = 1
local wasOut = false
local shownHeight = 0
local color = Stages[1].color
local pop = 0
local clock = 0
local sinceDraw = 0

local function stageAt(level: number): number
	local current = 1
	for index, stage in Stages do
		if level >= stage.at then
			current = index
		end
	end
	return current
end

local function heightAt(level: number, stage: number): number
	local this = Stages[stage]
	local following = Stages[stage + 1]
	if not following then
		return this.wave
	end
	local part = math.clamp((level - this.at) / (following.at - this.at), 0, 1)
	return this.wave + (following.wave - this.wave) * part
end

local function waveAt(x: number, tip: number, height: number): number
	local grow = math.clamp(x / Config.waveIn, 0, 1)
	local fade = if x > tip then math.max(0, 1 - (x - tip) / Config.waveOut) else 1
	local main = math.sin((x * Config.waves - clock / Config.waveSeconds) * TAU)
	local ripple = math.sin((x * Config.ripples + clock / Config.rippleSeconds) * TAU)
	return height * grow * fade * (main + ripple * Config.rippleShare * height)
end

local function trace(from: number, to: number, tip: number, height: number): { Path2DControlPoint }
	local points = {}
	local count = math.max(2, math.ceil(POINTS * (to - from)))
	local reach = (to - from) / count
	for index = 0, count do
		local x = from + reach * index
		local rise = (waveAt(x + reach, tip, height) - waveAt(x - reach, tip, height)) / 6
		table.insert(
			points,
			Path2DControlPoint.new(
				UDim2.fromScale(x, 0.5 + waveAt(x, tip, height)),
				UDim2.fromScale(-reach / 3, -rise),
				UDim2.fromScale(reach / 3, rise)
			)
		)
	end
	return points
end

local function setThickness()
	local scale = canvas.AbsoluteSize.Y / canvas.Size.Y.Offset
	for path, authored in thickness do
		path.Thickness = authored * scale
	end
end

function DrunkMeter.draw(level: number, out: boolean, still: boolean, dt: number)
	local isShown = level > 0 or out
	if isShown and not canvas.Visible then
		pop = 1
	end
	canvas.Visible = isShown
	if not isShown then
		return
	end
	clock += dt
	sinceDraw += dt
	pop = math.max(0, pop - dt / Config.popSeconds)
	if sinceDraw < Config.drawSeconds then
		return
	end
	local stage = stageAt(level)
	if stage > shownStage or (out and not wasOut) then
		pop = 1
	end
	shownStage = stage
	wasOut = out
	local look = if out then Config.out else Stages[stage]
	color = color:Lerp(look.color, 1 - math.exp(-sinceDraw * Config.colorRate))
	local wave = if still or out then 0 else heightAt(level, stage)
	shownHeight += (wave - shownHeight) * (1 - math.exp(-sinceDraw * Config.heightRate))
	local height = shownHeight
	sinceDraw = 0

	local tip = Config.tipFrom + (Config.tipTo - Config.tipFrom) * math.clamp(level / FULL, 0, 1)
	local filled = trace(0, tip, tip, height)
	edge:SetControlPoints(trace(0, 1, tip, height))
	rest:SetControlPoints(trace(tip, 1, tip, height))
	line:SetControlPoints(filled)
	line.Color3 = color
	word.Text = look.name
	word.TextColor3 = color

	local size = 1 + Config.popSize * pop * pop
	local tipHeight = 0.5 + waveAt(tip, tip, height)
	face.Position = UDim2.fromScale(tip, tipHeight)
	face.Size = UDim2.fromOffset(faceSize.X.Offset * size, faceSize.Y.Offset * size)
	local reach = word.TextBounds.X / 2 / canvas.AbsoluteSize.X
	local wordAt = math.clamp(tip, reach, 1 - reach)
	word.Position = UDim2.new(wordAt, 0, tipHeight, -faceSize.Y.Offset * size / 2 - Config.wordGap)
	face.Image = look.face
	face.Rotation = if still then 0 else look.tilt * math.sin(clock / Config.tiltSeconds * TAU)
end

setThickness()
task.spawn(function()
	local images = { Config.out.face }
	for _, stage in Stages do
		table.insert(images, stage.face)
	end
	ContentProvider:PreloadAsync(images)
end)
canvas:GetPropertyChangedSignal("AbsoluteSize"):Connect(setThickness)

return DrunkMeter
