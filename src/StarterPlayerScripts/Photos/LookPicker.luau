local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local PhotoLooks = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PhotoLooks"))

local SLIDE = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("PhotoGui")
local picker = gui:WaitForChild("Finder"):WaitForChild("Picker")
local title = picker:WaitForChild("Title")
local row = picker:WaitForChild("Strip"):WaitForChild("Row")
local template = picker:WaitForChild("Swatch")

local order = table.clone(PhotoLooks.Disposable)
table.move(PhotoLooks.PassOnly, 1, #PhotoLooks.PassOnly, #order + 1, order)

local LookPicker = {}

local swatches: { [string]: any } = {}
local current = table.find(order, PhotoLooks.Starter) :: number
local changed: (() -> ())? = nil

local function paint(colours: { Color3 }): ColorSequence
	if #colours == 1 then
		return ColorSequence.new(colours[1])
	end
	local points = {}
	for index, colour in colours do
		table.insert(points, ColorSequenceKeypoint.new((index - 1) / (#colours - 1), colour))
	end
	return ColorSequence.new(points)
end

local function draw()
	local id = order[current]
	title.Text = PhotoLooks.Looks[id].Name
	for other, swatch in swatches do
		local picked = other == id
		swatch.Dot.Ring.Enabled = picked
		TweenService:Create(swatch.Dot.Grow, SLIDE, { Scale = if picked then 1 else 0.72 }):Play()
	end
	local pitch = template.Size.X.Offset + row.List.Padding.Offset
	local across = (current - 0.5) * pitch - row.List.Padding.Offset / 2
	TweenService:Create(row, SLIDE, { Position = UDim2.new(0.5, -across, 0, 0) }):Play()
end

local function pick(index: number)
	current = (index - 1) % #order + 1
	draw()
	if changed then
		changed()
	end
end

function LookPicker.step(by: number)
	pick(current + by)
end

function LookPicker.current(): string
	return order[current]
end

function LookPicker.setVisible(visible: boolean)
	picker.Visible = visible
end

function LookPicker.start(onChanged: () -> ())
	changed = onChanged
	for index, id in order do
		local swatch = template:Clone()
		swatch.Name = id
		swatch.LayoutOrder = index
		swatch.Dot.Paint.Color = paint(PhotoLooks.Looks[id].Swatch)
		swatch.Visible = true
		swatch.Activated:Connect(function()
			pick(index)
		end)
		swatch.Parent = row
		swatches[id] = swatch
	end
	draw()
end

return LookPicker
