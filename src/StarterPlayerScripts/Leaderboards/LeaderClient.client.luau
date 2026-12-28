local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Amounts = require(ReplicatedStorage:WaitForChild("Goals"):WaitForChild("Amounts"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Leaderboards"))
local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))
local Shop = require(ReplicatedStorage.Config:WaitForChild("Shop"))

local BUST = "rbxthumb://type=AvatarBust&id=%d&w=420&h=420"
local HEADSHOT = "rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"
local WHITE = Color3.fromRGB(245, 245, 247)
local DIM_TEXT = Color3.fromRGB(176, 172, 196)
local PODIUM = { Color3.fromRGB(255, 206, 110), Color3.fromRGB(206, 214, 226), Color3.fromRGB(222, 150, 96) }
local IDLE_TAB = 0.88

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("Leaders")
local panel = gui:WaitForChild("Panel")
local rowList = panel:WaitForChild("Rows")
local mine = panel:WaitForChild("Mine")
local templates = gui:WaitForChild("Templates")
local boards = ReplicatedStorage:WaitForChild(Config.Folder)
local donateRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Donate_Buy") :: RemoteEvent

local open = false
local chosen = Config.Order[1]
local tabs: { [string]: TextButton } = {}
local frames: { [Model]: boolean } = {}
local hovered: Model? = nil

local highlight = Instance.new("Highlight")
highlight.Name = "LeaderHighlight"
highlight.DepthMode = Enum.HighlightDepthMode.Occluded
highlight.FillColor = Config.Hover.Color
highlight.FillTransparency = Config.Hover.FillTransparency
highlight.OutlineColor = Config.Hover.Color
highlight.OutlineTransparency = Config.Hover.OutlineTransparency
highlight.Enabled = false
highlight.Parent = player.PlayerGui

local function rowsOf(key: string)
	return HttpService:JSONDecode(boards:WaitForChild(key).Value)
end

local function fill(row, place: number, entry, show: string?)
	row.Place.Text = tostring(place)
	row.Place.TextColor3 = PODIUM[place] or DIM_TEXT
	row.Picture.Image = string.format(HEADSHOT, entry.id)
	row.Holder.Text = entry.name
	row.Value.Text = Amounts.format(entry.value, show)
end

local function draw()
	local info = Config.Boards[chosen]
	for key, button in tabs do
		button.Fill.BackgroundTransparency = if key == chosen then 0 else IDLE_TAB
		button.Label.TextColor3 = if key == chosen then WHITE else DIM_TEXT
	end
	panel.Title.Text = info.Title
	MenuKit.clearRows(rowList, "Row")
	local rows = rowsOf(chosen)
	mine.Visible = false
	for place, entry in rows do
		local row = templates.Row:Clone()
		fill(row, place, entry, info.Show)
		row.LayoutOrder = place
		row.Visible = true
		row.Parent = rowList
		if entry.id == player.UserId then
			fill(mine, place, entry, info.Show)
			mine.Visible = true
		end
	end
	panel.Empty.Visible = #rows == 0
end

local function setOpen(value: boolean, key: string?)
	open = value and MenuKit.isReady()
	gui:SetAttribute("Open", open)
	panel.Visible = open
	local selected = GuiService.SelectedObject
	if open then
		if key and key ~= chosen then
			chosen = key
			rowList.CanvasPosition = Vector2.zero
		end
		draw()
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = tabs[chosen]
		end
	elseif selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

local function close()
	setOpen(false)
end

local function drawFrame(model: Model)
	local key = model:GetAttribute("Board")
	local face = model:WaitForChild("Canvas"):WaitForChild("Face")
	local first = rowsOf(key)[1]
	face:WaitForChild("Holder").Text = if first then first.name else Config.EmptyText
	face:WaitForChild("Value").Text = if first then Amounts.format(first.value, Config.Boards[key].Show) else ""
	face:WaitForChild("Picture").Image = if first then string.format(BUST, first.id) else ""
end

local function watchFrame(model: Model)
	frames[model] = true
	drawFrame(model)
	local button = model.Canvas.Face:WaitForChild("Open")
	button.Activated:Connect(function()
		setOpen(true, model:GetAttribute("Board"))
	end)
	button.MouseEnter:Connect(function()
		hovered = model
	end)
	button.MouseLeave:Connect(function()
		if hovered == model then
			hovered = nil
		end
	end)
end

local function watchBoard(model: Model)
	local face = model:WaitForChild("Canvas"):WaitForChild("Face")
	local list = face:WaitForChild("List")
	local onSale = false
	for _, id in Config.Donations.Order do
		local button = list:WaitForChild(id)
		button.Visible = Shop.Products[id].Id ~= 0 or RunService:IsStudio()
		onSale = onSale or button.Visible
		button.Activated:Connect(function()
			donateRemote:FireServer(id)
		end)
	end
	face:WaitForChild("Soon").Visible = not onSale
end

for order, key in Config.Order do
	local button = templates.Tab:Clone()
	button.Name = key
	button.LayoutOrder = order
	button.Label.Text = Config.Boards[key].Name
	button.Visible = true
	button.Activated:Connect(function()
		setOpen(true, key)
	end)
	button.Parent = panel:WaitForChild("Tabs")
	tabs[key] = button
	boards:WaitForChild(key).Changed:Connect(function()
		for model in frames do
			if model:GetAttribute("Board") == key then
				task.spawn(drawFrame, model)
			end
		end
		if open and chosen == key then
			draw()
		end
	end)
end

for tag, watch in { [Config.FrameTag] = watchFrame, [Config.BoardTag] = watchBoard } do
	CollectionService:GetInstanceAddedSignal(tag):Connect(watch)
	for _, instance in CollectionService:GetTagged(tag) do
		task.spawn(watch, instance)
	end
end
CollectionService:GetInstanceRemovedSignal(Config.FrameTag):Connect(function(model)
	frames[model] = nil
	if hovered == model then
		hovered = nil
	end
end)

panel:WaitForChild("Close").Activated:Connect(close)
RunService.PreRender:Connect(function()
	if open and not MenuKit.isReady() then
		close()
	end
	local shown = if open or not MenuKit.isReady() then nil else hovered
	highlight.Adornee = shown
	highlight.Enabled = shown ~= nil
end)
MenuKit.closeForOthers(gui, close)
MenuKit.fitScreen(gui, panel)
