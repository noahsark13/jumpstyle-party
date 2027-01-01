local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CameraItems = require(script.Parent.CameraItems)
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Inventory"))
local PartyItems = require(script.Parent.PartyItems)
local TitleItems = require(script.Parent.TitleItems)
local WearConfig = require(ReplicatedStorage.Config:WaitForChild("Wear"))
local WearItems = require(script.Parent.WearItems)

local Closet = require(script.Parent.Parent:WaitForChild("Party"):WaitForChild("Closet"))
local shopScripts = script.Parent.Parent:WaitForChild("Shop")
local ItemView = require(shopScripts:WaitForChild("ItemView"))
local JarItems = require(script.Parent.JarItems)
local MenuKit = require(shopScripts:WaitForChild("MenuKit"))
local WearPreview = require(shopScripts:WaitForChild("WearPreview"))

local ON = Color3.fromRGB(132, 230, 166)
local OFF = Color3.fromRGB(150, 150, 164)
local WHITE = Color3.fromRGB(245, 245, 247)
local IDLE_TEXT = Color3.fromRGB(176, 172, 196)
local BAD = Color3.fromRGB(255, 120, 130)
local CARD_TINT = 0.62
local STAGE_TINT = 0.35
local TURN_SPEED = 0.5
local TURN_MOST = 0.6
local ALL = "All"
local LOADED = "DataLoaded"
local NEW_FIRST = 10000
local KEY_ACTION = "InventoryToggle"
local KEY_PRIORITY = Enum.ContextActionPriority.High.Value
local SOURCES = { WearItems, PartyItems, JarItems, CameraItems, TitleItems }

type Card = { button: TextButton, item: any, drawn: boolean }

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("InventoryMenu")
local shopGui = playerGui:WaitForChild("ShopMenu")
local openButton = gui:WaitForChild("Open")
local panel = gui:WaitForChild("Panel")
local side = panel:WaitForChild("Side")
local cardList = panel:WaitForChild("Middle"):WaitForChild("Cards")
local empty = panel.Middle:WaitForChild("Empty")
local detail = panel:WaitForChild("Detail")
local stage = detail:WaitForChild("Stage")
local actions = detail:WaitForChild("Actions")
local places = actions:WaitForChild("Places")
local templates = gui:WaitForChild("Templates")
local toggle = gui:WaitForChild("InventoryControls"):WaitForChild("Toggle")
local aboutColor = detail:WaitForChild("About").TextColor3

local open = false
local known: { [string]: boolean }? = nil
local fresh: { [string]: boolean } = {}
local tab = ALL
local tabs: { [string]: TextButton } = {}
local cards: { [string]: Card } = {}
local chosenKey: string? = nil
local chosen: any = nil
local note: string? = nil
local noteIsBad = false
local discarding = false
local discardingAt = 0
local filling = false
local stagedKey: string? = nil
local stagedStamp: string? = nil
local stagedOnBody = false
local shot: ItemView.Shot? = nil
local placeButtons: { TextButton } = {}

local function fits(item): boolean
	return tab == ALL or item.tab == tab
end

local function countFresh(): number
	local count = 0
	for _ in fresh do
		count += 1
	end
	return count
end

local function drawBadge()
	local count = countFresh()
	openButton.Badge.Visible = count > 0 and not open
	openButton.Badge.Text = tostring(count)
end

local function noticeNew()
	if not player:GetAttribute(LOADED) or not Closet.isLoaded() then
		return
	end
	local owned = {}
	local waiting = {}
	for _, source in SOURCES do
		for _, item in source.items() do
			owned[item.key] = true
			local isNew = known ~= nil and not known[item.key]
			waiting[item.key] = (isNew or fresh[item.key]) and not item.isOn or nil
		end
	end
	known = owned
	fresh = waiting
	drawBadge()
end

local function drawStage()
	local item = chosen
	if not item or (stagedKey == item.key and stagedStamp == item.stamp) then
		return
	end
	if not (stagedOnBody and item.onBody) then
		stage.View:ClearAllChildren()
	end
	stagedKey = item.key
	stagedStamp = item.stamp
	stagedOnBody = item.onBody == true
	stage.Fill.UIGradient.Color = MenuKit.tinted(item.accent, STAGE_TINT)
	shot = nil
	task.spawn(function()
		local made = item.show(stage.View)
		if stagedKey == item.key and stagedStamp == item.stamp then
			shot = made
		end
	end)
end

local function drawDetail()
	local item = chosen
	detail.Stage.Visible = item ~= nil
	detail.Title.Visible = item ~= nil
	detail.About.Visible = item ~= nil
	actions.Visible = item ~= nil
	if not item then
		return
	end
	drawStage()
	detail.Title.Text = item.name
	detail.About.Text = note or item.about
	detail.About.TextColor3 = if note and noteIsBad then BAD else aboutColor
	places.Visible = item.places ~= nil and not discarding
	for index, button in placeButtons do
		local at = item.places and item.places.Order[index]
		button.Visible = at ~= nil
		if at then
			button.Text = item.places.Names[at]
			button.Ring.Enabled = item.at == at
		end
	end
	local text = if item.isOn then Config.UnequipText else Config.EquipText
	if discarding then
		text = WearConfig.KeepText
	end
	MenuKit.setButton(actions.Equip, text, true)
	actions.Discard.Visible = item.discard ~= nil
	if item.discard then
		MenuKit.setButton(
			actions.Discard,
			if discarding then WearConfig.DiscardSureText else WearConfig.DiscardText,
			true
		)
	end
end

local function drawCard(card: Card)
	local item = card.item
	card.button.Visible = fits(item)
	card.button.Title.Text = item.short
	card.button.Fill.UIGradient.Color = MenuKit.tinted(item.accent, CARD_TINT)
	card.button.Fill.Ring.Enabled = item == chosen
	card.button.Prices.State.Text = item.state
	card.button.Prices.State.TextColor3 = if item.isOn then ON else OFF
	card.button.Prices.Note.Visible = item.note ~= nil
	card.button.Prices.Note.Text = item.note or ""
	card.button.New.Visible = fresh[item.key] == true
end

local function draw()
	for name, button in tabs do
		button.Fill.Visible = name == tab
		button.Label.TextColor3 = if name == tab then WHITE else IDLE_TEXT
	end
	for _, card in cards do
		drawCard(card)
	end
	empty.Visible = chosen == nil
	cardList.Visible = chosen ~= nil
	drawDetail()
end

local function nextUndrawn(): Card?
	local first: Card? = nil
	for _, card in cards do
		if not card.drawn and fits(card.item) then
			if not first or card.button.LayoutOrder < first.button.LayoutOrder then
				first = card
			end
		end
	end
	return first
end

local function fillCards()
	if filling then
		return
	end
	filling = true
	local card = nextUndrawn()
	while card and open do
		card.drawn = true
		card.item.draw(card.button.View)
		task.wait()
		card = nextUndrawn()
	end
	filling = false
end

local function choose(key: string?)
	chosenKey = key
	note = nil
	discarding = false
end

local function makeCard(item): Card
	local button = templates.Card:Clone()
	button.Name = item.key
	button.Activated:Connect(function()
		choose(item.key)
		chosen = cards[item.key].item
		draw()
	end)
	button.Parent = cardList
	return { button = button, item = item, drawn = false }
end

local function refresh()
	noticeNew()
	if not open then
		return
	end
	local kept: { [string]: Card } = {}
	local first, current = nil, nil
	local firstOrder = math.huge
	local order = 0
	for _, source in SOURCES do
		for _, item in source.items() do
			order += 1
			local card = cards[item.key] or makeCard(item)
			card.item = item
			card.button.LayoutOrder = if fresh[item.key] then order - NEW_FIRST else order
			kept[item.key] = card
			if fits(item) then
				if card.button.LayoutOrder < firstOrder then
					first = item
					firstOrder = card.button.LayoutOrder
				end
				current = if item.key == chosenKey then item else current
			end
		end
	end
	for key, card in cards do
		if not kept[key] then
			card.button:Destroy()
		end
	end
	cards = kept
	chosen = current or first
	if chosen and chosen.key ~= chosenKey then
		local said, wasBad = note, noteIsBad
		choose(chosen.key)
		note, noteIsBad = said, wasBad
	end
	draw()
	task.spawn(fillCards)
end

local function say(message: string?, isBad: boolean)
	note = message
	noteIsBad = isBad
	refresh()
end

local function setTab(name: string)
	tab = name
	cardList.CanvasPosition = Vector2.zero
	note = nil
	discarding = false
	refresh()
end

local function setOpen(value: boolean)
	if open then
		table.clear(fresh)
	end
	open = value and MenuKit.isReady()
	drawBadge()
	gui:SetAttribute("Open", open)
	panel.Visible = open
	local selected = GuiService.SelectedObject
	if open then
		note = nil
		discarding = false
		WearPreview.reset()
		stagedKey = nil
		if countFresh() > 0 then
			chosenKey = nil
			cardList.CanvasPosition = Vector2.zero
		end
		refresh()
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = if chosen then cards[chosen.key].button else empty.Shop
		end
	elseif selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

for index, name in Config.Tabs do
	local button = templates.Tab:Clone()
	button.Name = name
	button.Label.Text = name
	button.LayoutOrder = index
	button.Visible = true
	button.Activated:Connect(function()
		setTab(name)
	end)
	button.Parent = side:WaitForChild("Tabs")
	tabs[name] = button
end

for index = 1, 3 do
	local button = places:WaitForChild(`Place{index}`)
	button.Activated:Connect(function()
		if chosen and chosen.places then
			chosen.place(chosen.places.Order[index])
		end
	end)
	placeButtons[index] = button
end

empty:WaitForChild("Text").Text = Config.EmptyText
empty:WaitForChild("Shop").Activated:Connect(function()
	shopGui.OpenAt:Fire(tab)
end)
actions:WaitForChild("Equip").Activated:Connect(function()
	if discarding then
		discarding = false
		draw()
	elseif chosen then
		chosen.toggle()
	end
end)
actions:WaitForChild("Discard").Activated:Connect(function()
	if not chosen or not chosen.discard then
		return
	elseif not discarding then
		discarding = true
		discardingAt = os.clock()
		note = nil
		draw()
	elseif os.clock() - discardingAt >= WearConfig.ConfirmDelay then
		discarding = false
		chosen.discard()
	end
end)
detail:WaitForChild("Close").Activated:Connect(function()
	setOpen(false)
end)
toggle.Pressed:Connect(function()
	setOpen(not open)
end)
ContextActionService:BindActionAtPriority(KEY_ACTION, function(_, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin then
		setOpen(not open)
	end
	return Enum.ContextActionResult.Sink
end, false, KEY_PRIORITY, Config.Key)
gui:WaitForChild("OpenAt").Event:Connect(function(name: string, key: string?)
	setOpen(true)
	choose(key)
	setTab(name)
end)
MenuKit.closeForOthers(gui, function()
	setOpen(false)
end)
for _, source in SOURCES do
	source.start(refresh, say)
end
player:GetAttributeChangedSignal(LOADED):Connect(refresh)
refresh()

RunService.PreRender:Connect(function()
	local ready = MenuKit.isReady()
	if open and not ready then
		setOpen(false)
	end
	openButton.Visible = ready
	if open and shot then
		ItemView.turn(shot, math.sin(os.clock() * TURN_SPEED) * TURN_MOST)
		WearPreview.glow()
	end
end)

MenuKit.dock(openButton)
MenuKit.fitScreen(gui, panel)
