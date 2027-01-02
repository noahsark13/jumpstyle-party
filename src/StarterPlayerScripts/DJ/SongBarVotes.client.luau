--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).BarVotes

local STRETCH = TweenInfo.new(Config.StretchSeconds, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("DJBanner")
local card = gui:WaitForChild("Card") :: Frame
local cardScale = card:WaitForChild("UIScale") :: UIScale
local back = gui:WaitForChild("Back") :: Frame
local backScale = back:WaitForChild("UIScale") :: UIScale
local body = back:WaitForChild("Body") :: Frame
local vote = body:WaitForChild("Vote") :: Frame
local choices = { body:WaitForChild("Skip"), body:WaitForChild("VoteOff"), vote } :: { GuiObject }
local queueCard = playerGui:WaitForChild("DJQueue"):WaitForChild("Card") :: Frame

local queuePlace = queueCard.Position
local open = false
local closing = 0
local shownHeight = 0
local stretch: Tween? = nil

local function contentHeight(): number
	for _, choice in choices do
		if choice.Visible then
			return choice.Size.Y.Offset + Config.Margin
		end
	end
	return 0
end

local function place()
	backScale.Scale = cardScale.Scale
	back.Position = card.Position
	back.Size = UDim2.fromOffset(card.AbsoluteSize.X / cardScale.Scale, back.Size.Y.Offset)
	queueCard.Position = queuePlace + UDim2.fromOffset(0, shownHeight * cardScale.Scale)
end

local function draw()
	local content = contentHeight()
	local isOpen = open or vote:GetAttribute("Waiting") == true
	local height = if isOpen then content else 0
	back.Visible = card.Visible
	if height == shownHeight then
		return
	end
	shownHeight = height
	place()
	if height > 0 then
		body.Visible = true
	end
	local size = UDim2.fromOffset(back.Size.X.Offset, card.Size.Y.Offset + height)
	local tween = TweenService:Create(back, STRETCH, { Size = size })
	stretch = tween
	tween.Completed:Connect(function()
		if stretch == tween then
			body.Visible = shownHeight > 0
			place()
		end
	end)
	tween:Play()
end

local function setOpen(value: boolean)
	closing += 1
	open = value
	draw()
end

local function closeAfter(seconds: number)
	closing += 1
	local mine = closing
	task.delay(seconds, function()
		if closing == mine then
			setOpen(false)
		end
	end)
end

local function usesTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

back.MouseEnter:Connect(function()
	if not usesTouch() then
		setOpen(true)
	end
end)
back.MouseLeave:Connect(function()
	if not usesTouch() then
		closeAfter(Config.LeaveSeconds)
	end
end)
card.InputBegan:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.Touch then
		setOpen(not open)
		if open then
			closeAfter(Config.TouchSeconds)
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		setOpen(true)
	end
end)

for _, choice in choices do
	choice:GetPropertyChangedSignal("Visible"):Connect(draw)
end
for _, button in body:GetDescendants() do
	if button:IsA("TextButton") then
		button.Activated:Connect(function()
			if usesTouch() then
				closeAfter(Config.TouchSeconds)
			end
		end)
	end
end
vote:GetAttributeChangedSignal("Waiting"):Connect(draw)
card:GetPropertyChangedSignal("Visible"):Connect(draw)
card:GetPropertyChangedSignal("Position"):Connect(place)
card:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
cardScale:GetPropertyChangedSignal("Scale"):Connect(place)
place()
draw()
