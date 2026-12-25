local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Bar = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bar"))
local BottleShelf = require(script.Parent.BottleShelf)
local CameraShelf = require(script.Parent.CameraShelf)
local CashShelf = require(script.Parent.CashShelf)
local Config = require(ReplicatedStorage.Config:WaitForChild("Shop"))
local ItemView = require(script.Parent.ItemView)
local Money = require(ReplicatedStorage:WaitForChild("Cash"):WaitForChild("Money"))
local PartyShelf = require(script.Parent.PartyShelf)
local RobuxPrices = require(script.Parent.RobuxPrices)
local WearShelf = require(script.Parent.WearShelf)

local AFFORD = Color3.fromRGB(132, 230, 166)
local TOO_MUCH = Color3.fromRGB(150, 150, 164)
local WHITE = Color3.fromRGB(245, 245, 247)
local IDLE_TEXT = Color3.fromRGB(176, 172, 196)
local DARK = Color3.fromRGB(26, 24, 34)
local CARD_TINT = 0.62
local STAGE_TINT = 0.35
local DIMMED = 0.72
local DEEPEN = 0.35
local MARGIN = 24
local CASH_TAB = "Cash"
local OPEN_GAP = 8
local EDGE = 14
local TURN_SPEED = 0.5
local TURN_MOST = 0.6
local FIRST_HEIGHT = 48
local SECOND_HEIGHT = 38
local FIRST_TEXT = 15
local SECOND_TEXT = 13
local SECOND_FADE = 0.86

local SHELVES = {
	Bottles = BottleShelf,
	Champagne = BottleShelf,
	Party = PartyShelf,
	Wear = WearShelf,
	Cameras = CameraShelf,
	Cash = CashShelf,
}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("ShopMenu")
local openButton = gui:WaitForChild("Open")
local panel = gui:WaitForChild("Panel")
local scale = panel:WaitForChild("UIScale")
local side = panel:WaitForChild("Side")
local offer = panel:WaitForChild("Middle"):WaitForChild("Offer")
local cards = panel.Middle:WaitForChild("Cards")
local designer = panel.Middle:WaitForChild("Designer")
local detail = panel:WaitForChild("Detail")
local stage = detail:WaitForChild("Stage")
local actions = detail:WaitForChild("Actions")
local cashButton = actions:WaitForChild("Cash")
local robuxButton = actions:WaitForChild("Robux")
local equipButton = actions:WaitForChild("Equip")
local discardButton = actions:WaitForChild("Discard")
local giftButton = actions:WaitForChild("Gift")
local templates = gui:WaitForChild("Templates")
local aboutColor = detail:WaitForChild("About").TextColor3
local toggle = gui:WaitForChild("ShopControls"):WaitForChild("Toggle")
local cashPill = playerGui:WaitForChild("CashGui"):WaitForChild("Pill")
local gamesGui = playerGui:WaitForChild("TableGamesGui")
local drinkMenu = playerGui:WaitForChild("DrinkMenu")

local shelves = {}
local tab = Config.Tabs[1]
local open = false
local staged = nil
local stagedStamp = nil
local shot: ItemView.Shot? = nil

local function balance(): number
	return player:GetAttribute("Cash") or 0
end

local function robuxPrice(item): number?
	if item.pass then
		return RobuxPrices.pass(item.pass)
	end
	return if item.product then RobuxPrices.product(item.product) else nil
end

local function blockedText(item): string?
	return if item.blocked then item.blocked() else nil
end

local function ownedText(item): string?
	return if item.owned then item.owned() else nil
end

local function cashText(item): string
	local price = item.price()
	local text = Money.format(price)
	return if price < item.fullPrice then `<s>{Money.format(item.fullPrice)}</s> {text}` else text
end

local function setButton(button: TextButton, text: string, ready: boolean)
	button.Label.Text = text
	button.Label.TextTransparency = if ready then 0 else 0.35
	button.Fill.BackgroundTransparency = if ready then 0 else DIMMED
	button.Label.TextColor3 = if ready then button:GetAttribute("Ink") else WHITE
end

local function setSecond(button: TextButton, isSecond: boolean)
	button.Size = UDim2.new(1, 0, 0, if isSecond then SECOND_HEIGHT else FIRST_HEIGHT)
	button.Label.TextSize = if isSecond then SECOND_TEXT else FIRST_TEXT
	if isSecond then
		button.Fill.BackgroundTransparency = SECOND_FADE
		button.Label.TextColor3 = if button.Label.TextTransparency == 0 then AFFORD else TOO_MUCH
	end
end

local function tinted(accent: { Color3 }, share: number): ColorSequence
	local first, last = accent[1], accent[#accent]
	return ColorSequence.new(first:Lerp(DARK, share), last:Lerp(DARK, math.min(1, share + DEEPEN)))
end

local function drawStage(item)
	if staged == item and stagedStamp == item.stamp then
		return
	end
	if staged ~= item then
		stage.View:ClearAllChildren()
	end
	staged = item
	stagedStamp = item.stamp
	stage.Fill.UIGradient.Color = tinted(item.accent, STAGE_TINT)
	shot = nil
	task.spawn(function()
		local made = item.show(stage.View)
		if staged == item and made then
			shot = made
		end
	end)
end

local function drawDetail(item)
	drawStage(item)
	detail.Title.Text = item.name
	detail.About.Text = item.about
	detail.About.TextColor3 = item.aboutColor or aboutColor
	actions.Table.Visible = SHELVES[tab] == BottleShelf
	local equipText = if item.equipText then item.equipText() else nil
	equipButton.Visible = equipText ~= nil
	if equipText then
		setButton(equipButton, equipText, true)
	end
	local discardText = if item.discardText then item.discardText() else nil
	discardButton.Visible = discardText ~= nil
	if discardText then
		setButton(discardButton, discardText, true)
	end
	local giftText = if item.giftText then item.giftText() else nil
	giftButton.Visible = giftText ~= nil
	if giftText then
		setButton(giftButton, giftText, true)
	end
	local blocked = blockedText(item)
	local owned = ownedText(item)
	local robux = robuxPrice(item)
	cashButton.Visible = item.price ~= nil and not owned
	if item.price then
		local short = item.price() - balance()
		if blocked then
			setButton(cashButton, blocked, false)
		elseif short > 0 and CashShelf.isOnSale() then
			setButton(cashButton, `{Money.format(short)} short. Get Cash`, true)
		elseif short > 0 then
			setButton(cashButton, `{Money.format(short)} short of {Money.format(item.price())}`, false)
		else
			local text = cashText(item)
			setButton(cashButton, if item.label then item.label(text) else `Buy for {text}`, true)
		end
		setSecond(cashButton, robux ~= nil and not blocked)
	end
	robuxButton.Visible = item.pass ~= nil or (robux ~= nil and not blocked and not owned)
	if item.pass and (blocked or not robux) then
		setButton(robuxButton, blocked or Config.SoonText, false)
	elseif robux then
		setButton(
			robuxButton,
			`{item.robuxLabel or if item.pass then "Keep it for " else "Buy for "}{RobuxPrices.format(robux)}`,
			true
		)
	end
end

local function offersPass(): boolean
	if SHELVES[tab] ~= BottleShelf or not RobuxPrices.pass("Bartender") then
		return false
	end
	return Bar.Gate.BartenderPassId == 0 or not player:GetAttribute("Bartender")
end

local function draw()
	side.Cash.Balance.Text = Money.format(balance())
	offer.Visible = offersPass()
	if offer.Visible then
		offer.Get.Label.Text = RobuxPrices.format(RobuxPrices.pass("Bartender") :: number)
	end
	for name, shelf in shelves do
		local current = name == tab
		shelf.tab.Visible = SHELVES[name] ~= CashShelf or CashShelf.isOnSale()
		shelf.tab.Fill.Visible = current
		shelf.tab.Label.TextColor3 = if current then WHITE else IDLE_TEXT
		for item, card in shelf.cards do
			card.Visible = current
			card.Fill.Ring.Enabled = item == shelf.chosen
			local owned = ownedText(item)
			card.Prices.Cash.Visible = item.price ~= nil
			if owned then
				card.Prices.Cash.Text = owned
				card.Prices.Cash.TextColor3 = AFFORD
			elseif item.price then
				card.Prices.Cash.Text = cashText(item)
				card.Prices.Cash.TextColor3 = if balance() >= item.price() then AFFORD else TOO_MUCH
			end
			local robux = robuxPrice(item)
			card.Prices.Robux.Visible = not owned and (robux ~= nil or item.pass ~= nil)
			card.Prices.Robux.Text = if robux then RobuxPrices.format(robux) else "Soon"
		end
	end
	cards.Visible = SHELVES[tab] ~= WearShelf
	designer.Visible = not cards.Visible
	drawDetail(shelves[tab].chosen)
end

local function redraw()
	if open then
		draw()
	end
end

local function setTab(name: string)
	tab = name
	cards.CanvasPosition = Vector2.zero
	redraw()
	if open and SHELVES[name] == WearShelf then
		WearShelf.opened()
	end
end

local function isReady(): boolean
	return not player:GetAttribute("PassedOut")
		and not player:GetAttribute("GameView")
		and not player:GetAttribute("CameraUp")
		and not gamesGui.Hand.Visible
		and not gamesGui.Panel.Visible
		and not drinkMenu:GetAttribute("Open")
end

local function setOpen(value: boolean)
	open = value and isReady()
	panel.Visible = open
	local selected = GuiService.SelectedObject
	if open then
		draw()
		if SHELVES[tab] == WearShelf then
			WearShelf.opened()
		end
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			local shelf = shelves[tab]
			GuiService.SelectedObject = shelf.cards[shelf.chosen] or WearShelf.firstButton()
		end
	elseif selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

local function close()
	setOpen(false)
end

local function addCard(shelf, order: number, item)
	local card = templates.Card:Clone()
	card.Name = item.id
	card.LayoutOrder = order
	card.Title.Text = item.short
	card.Fill.UIGradient.Color = tinted(item.accent, CARD_TINT)
	card.Activated:Connect(function()
		shelf.chosen = item
		draw()
	end)
	card.Parent = cards
	shelf.cards[item] = card
	task.spawn(item.show, card.View)
end

CashShelf.start(templates:WaitForChild("CashArt"))
for index, name in Config.Tabs do
	local button = templates.Tab:Clone()
	button.Name = name
	button.Label.Text = name
	button.LayoutOrder = index
	button.Visible = true
	button.Activated:Connect(function()
		setTab(name)
	end)
	button.Parent = side.Tabs
	local items = SHELVES[name].items(name)
	local shelf = { tab = button, cards = {}, chosen = items[1] }
	shelves[name] = shelf
	for order, item in if SHELVES[name] == WearShelf then {} else items do
		addCard(shelf, order, item)
	end
end

offer.About.Text = Config.Bartender.About
BottleShelf.start(actions.Table, close)
WearShelf.start(designer, templates, discardButton, giftButton, detail:WaitForChild("People"), redraw)
RobuxPrices.start(redraw)
draw()

cashButton.Activated:Connect(function()
	local item = shelves[tab].chosen
	if not item.price or blockedText(item) or ownedText(item) then
		return
	elseif balance() < item.price() then
		if CashShelf.isOnSale() then
			setTab(CASH_TAB)
		end
	else
		item.buy()
		if not item.staysOpen then
			close()
		end
	end
end)
robuxButton.Activated:Connect(function()
	local item = shelves[tab].chosen
	if robuxPrice(item) and not blockedText(item) and not ownedText(item) then
		item.buyRobux()
		if not item.staysOpen then
			close()
		end
	end
end)
equipButton.Activated:Connect(function()
	local item = shelves[tab].chosen
	if item.equip then
		item.equip()
	end
end)
offer.Get.Activated:Connect(function()
	if Bar.Gate.BartenderPassId ~= 0 then
		MarketplaceService:PromptGamePassPurchase(player, Bar.Gate.BartenderPassId)
	end
end)
detail:WaitForChild("Close").Activated:Connect(close)
toggle.Pressed:Connect(function()
	if not UserInputService:GetFocusedTextBox() then
		setOpen(not open)
	end
end)
for _, name in { "Cash", "Bartender", "PartyOwned" } do
	player:GetAttributeChangedSignal(name):Connect(redraw)
end

local function watchPrompt(prompt: ProximityPrompt)
	prompt.Triggered:Connect(function()
		setTab(prompt:GetAttribute("Tab"))
		setOpen(true)
	end)
end

CollectionService:GetInstanceAddedSignal(Config.PromptTag):Connect(watchPrompt)
for _, prompt in CollectionService:GetTagged(Config.PromptTag) do
	watchPrompt(prompt)
end

RunService.PreRender:Connect(function()
	local ready = isReady()
	if open and not ready then
		close()
	end
	openButton.Visible = ready
	if open and shot then
		ItemView.turn(shot, math.sin(os.clock() * TURN_SPEED) * TURN_MOST)
		WearShelf.animate()
	end
end)

local function placeButton()
	local beside = if cashPill.Visible then cashPill.AbsoluteSize.X + OPEN_GAP else 0
	openButton.Position = UDim2.new(1, -EDGE - beside, 0, openButton.Position.Y.Offset)
end

local function fitScreen()
	local room = gui.AbsoluteSize - Vector2.one * MARGIN
	scale.Scale = math.min(1, room.X / panel.Size.X.Offset, room.Y / panel.Size.Y.Offset)
end

cashPill:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeButton)
cashPill:GetPropertyChangedSignal("Visible"):Connect(placeButton)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
placeButton()
fitScreen()
