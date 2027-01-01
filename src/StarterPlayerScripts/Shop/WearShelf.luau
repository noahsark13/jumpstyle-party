local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Closet = require(script.Parent.Parent:WaitForChild("Party"):WaitForChild("Closet"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Wear"))
local Design = require(ReplicatedStorage:WaitForChild("Wear"):WaitForChild("Design"))
local GiftPicker = require(script.Parent.GiftPicker)
local Inventory = require(ReplicatedStorage.Config:WaitForChild("Inventory"))
local Money = require(ReplicatedStorage:WaitForChild("Cash"):WaitForChild("Money"))
local WearPreview = require(script.Parent.WearPreview)

local DARK_INK = Color3.fromRGB(16, 16, 20)
local LIGHT_INK = Color3.fromRGB(245, 245, 247)
local BAD = Color3.fromRGB(255, 120, 130)
local CARD_SHADE = Color3.fromRGB(26, 24, 34)
local CARD_TINT = 0.5
local BRIGHT = 0.5

local WearShelf = {}

local design = Design.starter(Config.Order[1])
local note: string? = nil
local noteIsBad = false
local confirming: string? = nil
local confirmingAt = 0
local giftTo: Player? = nil
local refreshers: { () -> () } = {}
local kindCards: { [string]: TextButton } = {}
local designer: Frame
local templates: Folder
local onChanged: () -> () = function() end
local item: any = { id = "Wear", stamp = 0, staysOpen = true }

local function kindOf()
	return Config.Kinds[design.kind]
end

local function tidied(): Design.Design
	return Design.clean(design) :: Design.Design
end

local function ownedPiece(): (number?, any)
	local wanted = tidied()
	local found, rank = nil, 0
	for index, piece in Closet.pieces() do
		if Design.same(piece, wanted) then
			local score = if piece.at == wanted.at then 3 elseif piece.at == "" then 2 else 1
			if score > rank then
				found, rank = index, score
			end
		end
	end
	return found, if found then Closet.pieces()[found] else nil
end

local function look(): ({ Design.Design }, string)
	local wanted = tidied()
	local designs = { wanted }
	local layered = Config.Places[kindOf().Place].Room == 1
	local _, mine = ownedPiece()
	for _, piece in Closet.pieces() do
		if piece ~= mine and piece.at ~= "" and not (layered and piece.at == wanted.at) then
			table.insert(designs, piece)
		end
	end
	return designs, wanted.at
end

local function aboutText(): string
	local text = tidied().text
	if note then
		return note
	elseif confirming and giftTo then
		return if text ~= ""
			then string.format(Config.GiftCheckTextWith, giftTo.DisplayName, text)
			else string.format(Config.GiftCheckText, giftTo.DisplayName)
	elseif confirming then
		return if text ~= "" then string.format(Config.CheckTextWith, text) else Config.CheckText
	elseif giftTo then
		return string.format(Config.GiftForText, giftTo.DisplayName)
	end
	return `{kindOf().About}\n{Config.FinalText}`
end

local function fullPrice(): number
	return item.fullPrice
end

local function update(reshow: boolean)
	local kind = kindOf()
	item.name = kind.Name
	item.accent = kind.Accent
	item.about = aboutText()
	item.aboutColor = if note and noteIsBad then BAD else nil
	item.fullPrice = if confirming == "BuyRobux" then 0 else Design.price(design)
	item.price = fullPrice
	item.product = if not confirming then Design.product(design) else nil
	if reshow then
		item.stamp += 1
	end
	for _, refresh in refreshers do
		refresh()
	end
	for id, card in kindCards do
		card.Fill.Ring.Enabled = id == design.kind
	end
	onChanged()
end

local function say(message: string?, isBad: boolean)
	note = message
	noteIsBad = isBad
end

local function edited()
	confirming = nil
	say(nil, false)
	update(true)
end

local function request(verb: string, subject: any, index: number?)
	if Closet.isSending() then
		return
	end
	say(nil, false)
	task.defer(update, false)
	local done, message = Closet.request(verb, subject, index)
	confirming = nil
	if message then
		if done and verb == "Buy" then
			giftTo = nil
		end
		say(message, not done)
	end
	update(false)
end

local function addRow(order: number, title: string): Frame
	local row = templates.WearRow:Clone()
	row.Title.Text = title
	row.LayoutOrder = order
	row.Visible = true
	row.Parent = designer.Options
	return row.Items
end

local function addChip(parent: Frame, order: number, text: () -> string, isOn: () -> boolean, press: () -> ())
	local chip = templates.WearChip:Clone()
	chip.LayoutOrder = order
	chip.Visible = true
	chip.Activated:Connect(press)
	chip.Parent = parent
	table.insert(refreshers, function()
		chip.Text = text()
		chip.Ring.Enabled = isOn()
	end)
end

local function addChoices(order: number, title: string, choices, field: string)
	local row = addRow(order, title)
	for index, id in choices.Order do
		local choice = choices[id]
		addChip(row, index, function()
			local extra = choice.Extra
			local price = extra and Config.Extras[extra].Price
			return if price then `{choice.Name}  +{Money.format(price)}` else choice.Name
		end, function()
			return (design :: any)[field] == id
		end, function()
			(design :: any)[field] = id
			edited()
		end)
	end
end

local function addColors(order: number)
	local make = kindOf().Make
	local most = Config.MostColors[make]
	local row = addRow(order, `Colours. Pick up to {most}`)
	for index, choice in Config.Colors[make] do
		local swatch = templates.WearSwatch:Clone()
		swatch.BackgroundColor3 = choice.Color
		local _, _, value = choice.Color:ToHSV()
		local shade = choice.Color.R * 0.3 + choice.Color.G * 0.59 + choice.Color.B * 0.11
		swatch.TextColor3 = if value > BRIGHT and shade > BRIGHT then DARK_INK else LIGHT_INK
		swatch.LayoutOrder = index
		swatch.Visible = true
		swatch.Activated:Connect(function()
			local at = table.find(design.colors, choice.Id)
			if at and #design.colors > 1 then
				table.remove(design.colors, at)
			elseif not at then
				if #design.colors >= most then
					table.remove(design.colors, 1)
				end
				table.insert(design.colors, choice.Id)
			end
			edited()
		end)
		swatch.Parent = row
		table.insert(refreshers, function()
			local at = table.find(design.colors, choice.Id)
			swatch.Text = if at then tostring(at) else ""
			swatch.Ring.Enabled = at ~= nil
		end)
	end
end

local function addText(order: number, most: number)
	local row = templates.WearText:Clone()
	local box = row.Box
	row.LayoutOrder = order
	row.Visible = true
	box.Text = design.text
	box:GetPropertyChangedSignal("Text"):Connect(function()
		local text = Design.tidyText(box.Text, most)
		if string.sub(box.Text, -1) == "<" and #Design.letters(text) < most then
			return
		end
		if box.Text ~= text then
			box.Text = text
		elseif design.text ~= text then
			design.text = text
			edited()
		end
	end)
	box.FocusLost:Connect(function()
		box.Text = design.text
	end)
	row.Parent = designer.Options
	table.insert(refreshers, function()
		row.Left.Text = `{#Design.letters(design.text)}/{most}`
	end)
end

local function addPlaces(order: number)
	local place = Config.Places[kindOf().Place]
	local row = addRow(order, "Wear It")
	local function choose(at: string)
		design.at = at
		edited()
	end
	for index, at in place.Order do
		addChip(row, index, function()
			return place.Names[at]
		end, function()
			return design.at == at
		end, function()
			choose(at)
		end)
	end
end

local function buildOptions()
	refreshers = {}
	for _, child in designer.Options:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	designer.Options.CanvasPosition = Vector2.zero
	local kind = kindOf()
	if kind.Letters then
		addText(1, kind.Letters)
	end
	addColors(2)
	if kind.Make == "Kandi" then
		addChoices(3, "Letter Beads", Config.Cubes, "cube")
		addChoices(4, "Charms", Config.Charms, "charm")
	else
		addChoices(3, "Glow", Config.Styles, "style")
	end
	addPlaces(5)
end

local function choose(kind: string)
	design = Design.starter(kind)
	buildOptions()
end

function WearShelf.items()
	return { item }
end

function WearShelf.opened()
	GiftPicker.close()
	confirming = nil
	WearPreview.reset()
	update(true)
end

function WearShelf.firstButton(): GuiButton
	return kindCards[design.kind]
end

function WearShelf.animate()
	WearPreview.glow()
end

function item.label(text: string): string
	if confirming == "BuyRobux" then
		return "Yes, continue"
	end
	local verb = if giftTo then "send" else "buy"
	return if confirming then `Yes, {verb} for {text}` elseif giftTo then `Send for {text}` else `Buy for {text}`
end

function item.blocked(): string?
	if Closet.isSending() then
		return Config.Messages.Busy
	end
	return nil
end

function item.show(view: ViewportFrame)
	local designs, at = look()
	return WearPreview.show(view, designs, at)
end

local function ask(verb: string)
	GiftPicker.close()
	confirming = verb
	confirmingAt = os.clock()
	say(nil, false)
	update(false)
end

function item.buy()
	if not confirming then
		ask("Buy")
	elseif os.clock() - confirmingAt >= Config.ConfirmDelay then
		request(confirming, tidied(), if giftTo then giftTo.UserId else nil)
	end
end

function item.buyRobux()
	ask("BuyRobux")
end

function item.equipText(): string?
	if confirming then
		return Config.BackText
	end
	local _, mine = ownedPiece()
	if giftTo or not mine then
		return nil
	end
	return if mine.at == design.at then Inventory.UnequipText else Inventory.EquipText
end

function item.giftText(): string?
	if confirming then
		return nil
	elseif GiftPicker.isOpen() then
		return Config.GiftBackText
	end
	return if giftTo then Config.GiftCancelText else Config.GiftText
end

local function pressEquip()
	if confirming then
		confirming = nil
		update(false)
		return
	end
	local index, mine = ownedPiece()
	if index and not giftTo then
		request("Place", if mine.at == design.at then "" else design.at, index)
	end
end

local function pressGift()
	if GiftPicker.isOpen() then
		GiftPicker.close()
	elseif giftTo then
		giftTo = nil
	else
		GiftPicker.open()
	end
	say(nil, false)
	update(false)
end

function WearShelf.start(frame: Frame, parts: Folder, giftButton: TextButton, people: Frame, redraw: () -> ())
	designer = frame
	templates = parts
	onChanged = redraw
	item.equip = pressEquip
	giftButton.Activated:Connect(pressGift)
	GiftPicker.start(people, function(other: Player)
		giftTo = other
		say(nil, false)
		update(false)
	end)
	Players.PlayerRemoving:Connect(function(other: Player)
		if giftTo == other then
			giftTo = nil
			confirming = nil
			say(Config.Messages.GiftGone, true)
			update(false)
		end
	end)
	for order, id in Config.Order do
		local kind = Config.Kinds[id]
		local card = templates.WearKind:Clone()
		card.Name = id
		card.LayoutOrder = order
		card.Title.Text = kind.Name
		card.Fill.UIGradient.Color =
			ColorSequence.new(kind.Accent[1]:Lerp(CARD_SHADE, CARD_TINT), kind.Accent[2]:Lerp(CARD_SHADE, CARD_TINT))
		card.Visible = true
		card.Activated:Connect(function()
			choose(id)
			edited()
		end)
		card.Parent = designer.New
		kindCards[id] = card
		task.spawn(WearPreview.loose, card.View, Design.starter(id))
	end
	buildOptions()
	update(false)
	Closet.onChanged(function(message: string?, newest: any?)
		if message then
			giftTo = nil
			say(message, false)
		elseif newest and not newest.from then
			say(Config.Messages.Bought, false)
		end
		update(true)
	end)
end

return WearShelf
