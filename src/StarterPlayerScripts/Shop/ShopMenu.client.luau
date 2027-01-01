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
local MenuKit = require(script.Parent.MenuKit)
local Money = require(ReplicatedStorage:WaitForChild("Cash"):WaitForChild("Money"))
local PartyShelf = require(script.Parent.PartyShelf)
local PassShelf = require(script.Parent.PassShelf)
local Passes = require(ReplicatedStorage.Config:WaitForChild("Passes"))
local RobuxPrices = require(script.Parent.RobuxPrices)
local WearShelf = require(script.Parent.WearShelf)

local AFFORD = Color3.fromRGB(132, 230, 166)
local TOO_MUCH = Color3.fromRGB(150, 150, 164)
local WHITE = Color3.fromRGB(245, 245, 247)
local IDLE_TEXT = Color3.fromRGB(176, 172, 196)
local CARD_TINT = 0.62
local STAGE_TINT = 0.35
local CASH_TAB = "Cash"
local TURN_SPEED = 0.5
local TURN_MOST = 0.6
local FIRST_HEIGHT = 48
local SECOND_HEIGHT = 38
local FIRST_TEXT = 15
local SECOND_TEXT = 13
local OLD_PRICE_FADE = 0.55
local SECOND_FADE = 0.86

local SHELVES = {
	Bottles = BottleShelf,
	Champagne = BottleShelf,
	Drinks = PartyShelf,
	Party = PartyShelf,
	Wear = WearShelf,
	Cameras = CameraShelf,
	Passes = PassShelf,
	Cash = CashShelf,
}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("ShopMenu")
local openButton = gui:WaitForChild("Open")
local panel = gui:WaitForChild("Panel")
local side = panel:WaitForChild("Side")
local offer = panel:WaitForChild("Middle"):WaitForChild("Offer")
local cards = panel.Middle:WaitForChild("Cards")
local designer = panel.Middle:WaitForChild("Designer")
local detail = panel:WaitForChild("Detail")
local stage = detail:WaitForChild("Stage")
local actions = detail:WaitForChild("Actions")
local seenRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Shop_Seen")
local cashButton = actions:WaitForChild("Cash")
local robuxButton = actions:WaitForChild("Robux")
local equipButton = actions:WaitForChild("Equip")
local giftButton = actions:WaitForChild("Gift")
local templates = gui:WaitForChild("Templates")
local aboutColor = detail:WaitForChild("About").TextColor3
local toggle = gui:WaitForChild("ShopControls"):WaitForChild("Toggle")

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
	local text = Money.plain(price)
	return if price < item.fullPrice
		then `<font transparency="{OLD_PRICE_FADE}"><s>{Money.plain(item.fullPrice)}</s></font> {text}`
		else text
end

local function setSecond(button: TextButton, isSecond: boolean)
	button.Size = UDim2.new(1, 0, 0, if isSecond then SECOND_HEIGHT else FIRST_HEIGHT)
	button.Label.TextSize = if isSecond then SECOND_TEXT else FIRST_TEXT
	if isSecond then
		button.Fill.BackgroundTransparency = SECOND_FADE
		button.Label.TextColor3 = if button.Label.TextTransparency == 0 then AFFORD else TOO_MUCH
	end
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
	stage.Fill.UIGradient.Color = MenuKit.tinted(item.accent, STAGE_TINT)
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
		MenuKit.setButton(equipButton, equipText, true)
	end
	local giftText = if item.giftText then item.giftText() else nil
	giftButton.Visible = giftText ~= nil
	if giftText then
		MenuKit.setButton(giftButton, giftText, true)
	end
	local blocked = blockedText(item)
	local owned = ownedText(item)
	local robux = robuxPrice(item)
	cashButton.Visible = item.price ~= nil and not owned
	if item.price then
		if blocked then
			MenuKit.setButton(cashButton, blocked, false)
		else
			local text = Money.format(item.price())
			local label = if item.label then item.label(text) else `Buy for {text}`
			MenuKit.setButton(cashButton, label, balance() >= item.price())
		end
		setSecond(cashButton, robux ~= nil and not blocked)
	end
	robuxButton.Visible = item.pass ~= nil or (robux ~= nil and not blocked and not owned)
	if item.pass and (blocked or not robux) then
		MenuKit.setButton(robuxButton, blocked or Config.SoonText, false)
	elseif robux then
		MenuKit.setButton(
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
	side.Cash.Balance.Text = Money.plain(balance())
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
			card.Prices.Cash.Visible = item.price ~= nil or owned ~= nil
			card.Prices.Icon.Visible = item.price ~= nil and not owned
			if owned then
				card.Prices.Cash.Text = owned
				card.Prices.Cash.TextColor3 = AFFORD
			elseif item.price then
				card.Prices.Cash.Text = if robuxPrice(item) then Money.plain(item.price()) else cashText(item)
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

local function choose(name: string, id: string?)
	for item in shelves[name].cards do
		if item.id == id then
			shelves[name].chosen = item
		end
	end
end

local function note(step: string)
	seenRemote:FireServer(step, tab)
end

local function setTab(name: string)
	tab = name
	cards.CanvasPosition = Vector2.zero
	redraw()
	if open and SHELVES[name] == WearShelf then
		WearShelf.opened()
	end
end

local function setOpen(value: boolean)
	local was = open
	open = value and MenuKit.isReady()
	if open and not was then
		note("Opened")
	end
	gui:SetAttribute("Open", open)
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
	card.Fill.UIGradient.Color = MenuKit.tinted(item.accent, CARD_TINT)
	card.Activated:Connect(function()
		shelf.chosen = item
		draw()
		note("Browsed")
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
		note("Browsed")
	end)
	button.Parent = side.Tabs
	local items = SHELVES[name].items(name)
	local shelf = { tab = button, cards = {}, chosen = items[1] }
	shelves[name] = shelf
	for order, item in if SHELVES[name] == WearShelf then {} else items do
		addCard(shelf, order, item)
	end
end

offer.About.Text = Passes.Bartender.About
BottleShelf.start(actions.Table, close)
WearShelf.start(designer, templates, giftButton, detail:WaitForChild("People"), redraw)
RobuxPrices.start(redraw)
draw()

cashButton.Activated:Connect(function()
	local item = shelves[tab].chosen
	if not item.price or blockedText(item) or ownedText(item) then
		return
	elseif balance() < item.price() then
		note("Short")
		if CashShelf.isOnSale() then
			setTab(CASH_TAB)
		end
	else
		note("Tried")
		item.buy()
		if not item.staysOpen then
			close()
		end
	end
end)
robuxButton.Activated:Connect(function()
	local item = shelves[tab].chosen
	if robuxPrice(item) and not blockedText(item) and not ownedText(item) then
		note("Tried")
		item.buyRobux()
		if not item.staysOpen then
			close()
		end
	end
end)
equipButton.Activated:Connect(function()
	local item = shelves[tab].chosen
	if item.equip then
		if item.pass == "DJ" then
			close()
		end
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
for _, name in { "Cash", "Bartender", "PartyOwned", "Cameras", "Vip", "DJ", "DoubleCash", "TipJar", "Title" } do
	player:GetAttributeChangedSignal(name):Connect(redraw)
end

local function watchPrompt(prompt: ProximityPrompt)
	prompt.Triggered:Connect(function()
		local name = prompt:GetAttribute("Tab")
		choose(name, prompt:GetAttribute("Item"))
		setTab(name)
		setOpen(true)
	end)
end

CollectionService:GetInstanceAddedSignal(Config.PromptTag):Connect(watchPrompt)
for _, prompt in CollectionService:GetTagged(Config.PromptTag) do
	watchPrompt(prompt)
end

gui:WaitForChild("OpenAt").Event:Connect(function(name: string, id: string?)
	local isShown = SHELVES[name] ~= nil and (name ~= CASH_TAB or CashShelf.isOnSale())
	local known = if isShown then name else Config.Tabs[1]
	choose(known, id)
	setTab(known)
	setOpen(true)
end)
MenuKit.closeForOthers(gui, close)
RunService.PreRender:Connect(function()
	local ready = MenuKit.isReady()
	if open and not ready then
		close()
	end
	openButton.Visible = ready
	if open and shot then
		ItemView.turn(shot, math.sin(os.clock() * TURN_SPEED) * TURN_MOST)
		WearShelf.animate()
	end
end)

MenuKit.dock(openButton)
MenuKit.fitScreen(gui, panel)
