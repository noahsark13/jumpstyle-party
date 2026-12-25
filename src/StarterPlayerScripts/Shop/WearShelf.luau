local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Wear"))
local Design = require(ReplicatedStorage:WaitForChild("Wear"):WaitForChild("Design"))
local GiftPicker = require(script.Parent.GiftPicker)
local Money = require(ReplicatedStorage:WaitForChild("Cash"):WaitForChild("Money"))
local WearPreview = require(script.Parent.WearPreview)

local DARK_INK = Color3.fromRGB(16, 16, 20)
local LIGHT_INK = Color3.fromRGB(245, 245, 247)
local BAD = Color3.fromRGB(255, 120, 130)
local CARD_SHADE = Color3.fromRGB(26, 24, 34)
local CARD_TINT = 0.5
local BRIGHT = 0.5

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local requestRemote = remotes:WaitForChild("Wear_Request")
local changedRemote = remotes:WaitForChild("Wear_Changed")

type OwnedCard = { button: TextButton, piece: Design.Design, index: number, drawn: boolean }

local WearShelf = {}

local owned: { pieces: { any } } = { pieces = {} }
local design = Design.starter(Config.Order[1])
local chosen: number? = nil
local note: string? = nil
local noteIsBad = false
local sending = false
local loaded = false
local wasOpened = false
local filling = false
local confirming: string? = nil
local confirmingAt = 0
local discarding = false
local giftTo: Player? = nil
local refreshers: { () -> () } = {}
local kindCards: { [string]: TextButton } = {}
local ownedCards: { OwnedCard } = {}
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

local function chosenPiece(): Design.Design?
	return if chosen then owned.pieces[chosen] else nil
end

local function look(): ({ Design.Design }, string)
	local wanted = tidied()
	if wanted.at == "" then
		wanted.at = Config.Defaults[design.kind].at
	end
	local designs = { wanted }
	local layered = Config.Places[kindOf().Place].Room == 1
	for index, piece in owned.pieces do
		if index ~= chosen and piece.at ~= "" and not (layered and piece.at == wanted.at) then
			table.insert(designs, piece)
		end
	end
	return designs, wanted.at
end

local function aboutText(): string
	local piece = chosenPiece()
	local text = tidied().text
	if note then
		return note
	elseif piece then
		local says = if text ~= "" then string.format(Config.SaysText, text) else kindOf().About
		local from = (piece :: any).from
		return if from then `{says}. {string.format(Config.GiftFromText, from)}` else says
	elseif confirming and giftTo then
		return if text ~= ""
			then string.format(Config.GiftCheckTextWith, giftTo.DisplayName, text)
			else string.format(Config.GiftCheckText, giftTo.DisplayName)
	elseif confirming then
		return if text ~= "" then string.format(Config.CheckTextWith, text) else Config.CheckText
	elseif giftTo then
		return string.format(Config.GiftForText, giftTo.DisplayName)
	end
	return `{kindOf().About}. {Config.FinalText}`
end

local function fullPrice(): number
	return item.fullPrice
end

local function update(reshow: boolean)
	local kind = kindOf()
	local isNew = chosenPiece() == nil
	item.name = kind.Name
	item.accent = kind.Accent
	item.about = aboutText()
	item.aboutColor = if note and noteIsBad then BAD else nil
	item.fullPrice = if confirming == "BuyRobux" then 0 else Design.price(design)
	item.price = if isNew then fullPrice else nil
	item.product = if isNew and not confirming then Design.product(design) else nil
	if reshow then
		item.stamp += 1
	end
	for _, refresh in refreshers do
		refresh()
	end
	for id, card in kindCards do
		card.Fill.Ring.Enabled = not chosen and id == design.kind
	end
	for index, card in ownedCards do
		card.button.Ring.Enabled = index == chosen
	end
	onChanged()
end

local function say(message: string?, isBad: boolean)
	note = message
	noteIsBad = isBad
end

local function edited()
	confirming = nil
	discarding = false
	say(nil, false)
	update(true)
end

local function request(verb: string, subject: any, index: number?)
	if sending then
		return
	end
	sending = true
	say(nil, false)
	update(false)
	local ok, done, message = pcall(function()
		return requestRemote:InvokeServer(verb, subject, index)
	end)
	sending = false
	confirming = nil
	discarding = false
	if not ok then
		warn(`[Wear] {verb} failed: {done}`)
		say(Config.Messages.Busy, true)
	elseif message then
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
	local row = addRow(order, "Wear it")
	local function choose(at: string)
		if chosen then
			local index = chosen
			request("Place", at, index)
		else
			design.at = at
			edited()
		end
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
	addChip(row, #place.Order + 1, function()
		return Config.OffName
	end, function()
		return design.at == ""
	end, function()
		choose("")
	end)
end

local function buildOptions()
	refreshers = {}
	for _, child in designer.Options:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	designer.Options.CanvasPosition = Vector2.zero
	if chosen then
		addPlaces(1)
		return
	end
	local kind = kindOf()
	if kind.Letters then
		addText(1, kind.Letters)
	end
	addColors(2)
	if kind.Make == "Kandi" then
		addChoices(3, "Letter beads", Config.Cubes, "cube")
		addChoices(4, "Charms", Config.Charms, "charm")
	else
		addChoices(3, "Glow", Config.Styles, "style")
	end
	addPlaces(5)
end

local function choose(index: number?, kind: string)
	chosen = index
	if index then
		giftTo = nil
		GiftPicker.close()
	end
	if index then
		local piece = owned.pieces[index]
		design = table.clone(piece)
		design.colors = table.clone(piece.colors)
	else
		design = Design.starter(kind)
	end
	buildOptions()
end

local function takeCard(pool: { OwnedCard }, piece: Design.Design): OwnedCard?
	for index, card in pool do
		if Design.same(card.piece, piece) then
			return table.remove(pool, index)
		end
	end
	return nil
end

local function makeCard(piece: Design.Design): OwnedCard
	local button = templates.WearOwned:Clone()
	local card: OwnedCard = { button = button, piece = piece, index = 0, drawn = false }
	button.Visible = true
	button.Activated:Connect(function()
		choose(card.index, card.piece.kind)
		edited()
	end)
	button.Parent = designer.Yours.Shelf
	return card
end

local function fillCards()
	if filling then
		return
	end
	filling = true
	local index = #ownedCards
	while index > 0 do
		local card = ownedCards[index]
		if card and not card.drawn then
			card.drawn = true
			WearPreview.loose(card.button.View, card.piece)
			task.wait()
			index = #ownedCards
		else
			index -= 1
		end
	end
	filling = false
end

local function drawOwned()
	if not wasOpened then
		return
	end
	local pool = ownedCards
	ownedCards = {}
	for index, piece in owned.pieces do
		local card = takeCard(pool, piece) or makeCard(piece)
		card.index = index
		card.button.LayoutOrder = -index
		card.button.Worn.Visible = piece.at ~= ""
		ownedCards[index] = card
	end
	for _, card in pool do
		card.button:Destroy()
	end
	designer.Yours.Visible = #owned.pieces > 0
	task.spawn(fillCards)
end

function WearShelf.items()
	return { item }
end

function WearShelf.opened()
	GiftPicker.close()
	confirming = nil
	discarding = false
	if not wasOpened then
		wasOpened = true
		drawOwned()
	end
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
	if sending then
		return Config.Messages.Busy
	elseif not giftTo and #owned.pieces >= Config.MostOwned then
		return "Your collection is full"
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

local function freeSpot(index: number): string
	local piece = owned.pieces[index]
	local place = Config.Places[Config.Kinds[piece.kind].Place]
	local usual = Config.Defaults[piece.kind].at
	local spots = { usual }
	for _, at in place.Order do
		if at ~= usual then
			table.insert(spots, at)
		end
	end
	for _, at in spots do
		local count = 0
		for _, other in owned.pieces do
			if other.at == at then
				count += 1
			end
		end
		if count < place.Room then
			return at
		end
	end
	return usual
end

function item.equipText(): string?
	local piece = chosenPiece()
	if confirming then
		return Config.BackText
	elseif not piece then
		return nil
	elseif discarding then
		return Config.KeepText
	end
	return if piece.at == "" then Config.EquipText else Config.UnequipText
end

function item.giftText(): string?
	if chosenPiece() or confirming then
		return nil
	elseif GiftPicker.isOpen() then
		return Config.GiftBackText
	end
	return if giftTo then Config.GiftCancelText else Config.GiftText
end

function item.discardText(): string?
	if not chosenPiece() then
		return nil
	end
	return if discarding then Config.DiscardSureText else Config.DiscardText
end

local function pressEquip()
	local index = chosen
	local piece = chosenPiece()
	if confirming or discarding then
		confirming = nil
		discarding = false
		update(false)
	elseif index and piece then
		request("Place", if piece.at == "" then freeSpot(index) else "", index)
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

local function pressDiscard()
	local piece = chosenPiece()
	if not piece then
		return
	elseif not discarding then
		discarding = true
		confirmingAt = os.clock()
		say(nil, false)
		update(false)
	elseif os.clock() - confirmingAt >= Config.ConfirmDelay then
		request("Discard", piece, chosen)
	end
end

function WearShelf.start(
	frame: Frame,
	parts: Folder,
	discardButton: TextButton,
	giftButton: TextButton,
	people: Frame,
	redraw: () -> ()
)
	designer = frame
	templates = parts
	onChanged = redraw
	item.equip = pressEquip
	discardButton.Activated:Connect(pressDiscard)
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
			choose(nil, id)
			edited()
		end)
		card.Parent = designer.New
		kindCards[id] = card
		task.spawn(WearPreview.loose, card.View, Design.starter(id))
	end
	buildOptions()
	update(false)
	changedRemote.OnClientEvent:Connect(function(wear, message: string?)
		local shrank = #wear.pieces < #owned.pieces
		local grew = loaded and #wear.pieces > #owned.pieces
		loaded = true
		owned = wear
		if message then
			giftTo = nil
			say(message, false)
		end
		if grew and not chosen and not wear.pieces[#wear.pieces].from then
			choose(#wear.pieces, wear.pieces[#wear.pieces].kind)
		elseif chosen and shrank then
			choose(nil, design.kind)
		elseif chosen then
			design.at = wear.pieces[chosen].at
		end
		drawOwned()
		update(true)
	end)
end

return WearShelf
