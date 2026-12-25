local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Config.TableGames).Eights
local CardArt = require(ReplicatedStorage.TableGames.CardArt)
local Cash = require(ServerScriptService.Cash.Cash)
local Profiles = require(ServerScriptService.Profiles.Profiles)

local TITLE = "Crazy Eights"
local WILD = "Wild"
local COLORS = { "Red", "Yellow", "Green", "Blue" }
local ACTIONS = { "Skip", "Reverse", "+2" }
local WILDS = { "Wild", "+4" }
local WILD_COPIES = 4
local FORCED = { ["+2"] = 2, ["+4"] = 4 }
local TINTS = { CardArt.Colors.Red, CardArt.Colors.Yellow, CardArt.Colors.Green, CardArt.Colors.Blue }

local random = Random.new()

local Eights = {}
Eights.__index = Eights

local function code(color: string, card): string
	return `{color} {card.value}`
end

local function nameOf(card): string
	if card.value == "Wild" then
		return "a Wild"
	end
	return `{card.color} {card.value}`
end

local function buildDeck(playerCount: number)
	local deck = {}
	local function add(color: string, value: string)
		table.insert(deck, { color = color, value = value, order = #deck })
	end
	for _ = 1, math.ceil(playerCount / Config.PlayersPerDeck) do
		for _, color in COLORS do
			add(color, "0")
			for number = 1, 9 do
				add(color, tostring(number))
				add(color, tostring(number))
			end
			for _, action in ACTIONS do
				add(color, action)
				add(color, action)
			end
		end
		for _, wild in WILDS do
			for _ = 1, WILD_COPIES do
				add(WILD, wild)
			end
		end
	end
	random:Shuffle(deck)
	return deck
end

local function newGame(session)
	return setmetatable({
		session = session,
		deck = buildDeck(#session.players),
		pile = {},
		hands = {},
		leftWith = {},
		misses = {},
		passes = 0,
		direction = 1,
		place = random:NextInteger(1, #session.players),
		last = nil,
		color = nil,
		exposed = nil,
		news = "",
	}, Eights)
end

function Eights:inGame(player: Player): boolean
	return table.find(self.session.players, player) ~= nil
end

function Eights:order(): { Player }
	local order = {}
	for _, player in self.session.seated do
		if self:inGame(player) then
			table.insert(order, player)
		end
	end
	return order
end

function Eights:nextUp(): (Player, number)
	local order = self:order()
	local at = self.last and table.find(order, self.last)
	local place = if at then at + self.direction elseif self.direction == 1 then self.place else self.place - 1
	place = (place - 1) % #order + 1
	return order[place], place
end

function Eights:step(): Player
	self.last, self.place = self:nextUp()
	return self.last
end

function Eights:take()
	if #self.deck == 0 then
		local top = table.remove(self.pile)
		self.deck, self.pile = self.pile, { top }
		random:Shuffle(self.deck)
	end
	return table.remove(self.deck)
end

function Eights:tally()
	for player, hand in self.hands do
		if self:inGame(player) then
			player:SetAttribute("CardsLeft", #hand)
		end
	end
end

function Eights:show(move: string, player: Player?)
	self:tally()
	self.session:lay(code(self.color, self.pile[#self.pile]), #self.deck, move, player)
end

function Eights:settleHands()
	for player, hand in self.hands do
		if not self:inGame(player) then
			self.leftWith[player] = #hand
			self.hands[player] = nil
			table.move(hand, 1, #hand, #self.deck + 1, self.deck)
			random:Shuffle(self.deck)
		end
	end
	for _, player in self.session.players do
		if not self.hands[player] then
			local hand = {}
			for _ = 1, math.max(Config.HandSize, self.leftWith[player] or 0) do
				table.insert(hand, self:take())
			end
			self.hands[player] = hand
		end
	end
	self:tally()
end

function Eights:flipFirst()
	local index = #self.deck
	while not tonumber(self.deck[index].value) or string.sub(self.deck[index].value, 1, 1) == "+" do
		index -= 1
	end
	local card = table.remove(self.deck, index)
	self.pile = { card }
	self.color = card.color
	self.news = `{nameOf(card)} starts`
end

function Eights:fits(card): boolean
	return card.color == WILD or card.color == self.color or card.value == self.pile[#self.pile].value
end

function Eights:fitting(hand)
	local cards = {}
	for _, card in hand do
		if self:fits(card) then
			table.insert(cards, card)
		end
	end
	return cards
end

function Eights:rule(): string
	local top = self.pile[#self.pile]
	return if top.color == WILD then `{self.color} or a Wild` else `{self.color}, {top.value} or a Wild`
end

function Eights:counts(): string
	local order = self:order()
	local start = self.last and table.find(order, self.last) or 1
	local parts = {}
	for offset = 0, #order - 1 do
		local player = order[(start - 1 + offset * self.direction) % #order + 1]
		if self.hands[player] then
			table.insert(parts, `{player.DisplayName} {#self.hands[player]}`)
		end
	end
	return table.concat(parts, "  >  ")
end

function Eights:handView(viewer: Player, cards, offset: number)
	local hand = self.hands[viewer]
	if not hand then
		return nil
	end
	local sorted = table.clone(hand)
	table.sort(sorted, function(a, b)
		return a.order < b.order
	end)
	local list = {}
	for _, card in sorted do
		local index = table.find(cards, card)
		table.insert(list, { card = code(card.color, card), choice = index and index + offset })
	end
	return list
end

function Eights:ask(player: Player, seconds: number, view): number?
	view.title = TITLE
	view.detail = self:counts()
	view.waiting = `Next card: {self:rule()}`
	view.hand = function(viewer)
		return self:handView(viewer, if viewer == player then view.cards else {}, #view.options)
	end
	view.asks = function(other)
		return other == player
	end
	return self.session:ask(view, seconds)[player]
end

function Eights:favorite(player: Player): string
	local counts, best = {}, nil
	for _, card in self.hands[player] or {} do
		if card.color ~= WILD then
			counts[card.color] = (counts[card.color] or 0) + 1
			if not best or counts[card.color] > counts[best] then
				best = card.color
			end
		end
	end
	return best or COLORS[random:NextInteger(1, #COLORS)]
end

function Eights:callColor(player: Player)
	local choice = self:ask(player, Config.ColorSeconds, {
		text = self.news,
		options = COLORS,
		tints = TINTS,
		cards = {},
		prompt = "Pick the next color",
	})
	self.color = if choice then COLORS[choice] else self:favorite(player)
	self.news ..= ` and called {self.color}`
	self:show("Call")
end

function Eights:give(player: Player, count: number)
	for _ = 1, count do
		local hand = self.hands[player]
		local card = hand and self:take()
		if not card then
			return
		end
		table.insert(hand, card)
		self:show("Draw", player)
		task.wait(Config.DealGap)
	end
end

function Eights:expose(player: Player)
	local exposed = { player = player, at = os.clock() }
	self.exposed = exposed
	task.delay(Config.CatchDelay, function()
		if self.exposed == exposed and self.session.onCall then
			self.session:push()
		end
	end)
end

function Eights:callFor(viewer: Player): string?
	local exposed = self.exposed
	if not exposed or not self:inGame(viewer) then
		return nil
	elseif viewer == exposed.player then
		return "Last card!"
	elseif os.clock() - exposed.at >= Config.CatchDelay then
		return `Catch {exposed.player.DisplayName}`
	end
	return nil
end

function Eights:onCall(caller: Player)
	if not self:callFor(caller) then
		return
	end
	local player = self.exposed.player
	self.exposed = nil
	local shout = `{caller.DisplayName}: last card!`
	if caller ~= player then
		shout = `{caller.DisplayName} caught {player.DisplayName}, {Config.CatchPenalty} more cards`
		self:give(player, Config.CatchPenalty)
	end
	local view = self.session.view
	if view then
		view.text = shout
		view.detail = self:counts()
	end
end

function Eights:play(player: Player, card)
	local hand = self.hands[player]
	table.remove(hand, table.find(hand, card))
	table.insert(self.pile, card)
	self.passes = 0
	self.color = card.color
	self.news = `{player.DisplayName} played {nameOf(card)}`
	self:show("Play", player)
	if #hand == 0 then
		return
	elseif #hand == 1 then
		self:expose(player)
	end
	if card.color == WILD then
		self:callColor(player)
	end
	self:applyAction(card)
end

function Eights:applyAction(card)
	local forced = FORCED[card.value]
	if card.value == "Reverse" then
		self.direction = -self.direction
		if #self:order() == 2 then
			self:step()
		else
			self.news ..= ", other way round"
		end
	elseif card.value == "Skip" then
		self.news ..= `, {self:step().DisplayName} is skipped`
	elseif forced then
		local target = if Config.DrawLosesTurn[card.value] then self:step() else self:nextUp()
		self.news ..= `, {target.DisplayName} draws {forced}`
		self:give(target, forced)
	end
end

function Eights:drawToFit(player: Player)
	local drawn, card = 0, nil
	local away = self.misses[player] > 0
	repeat
		card = self:inGame(player) and self:take()
		if card then
			drawn += 1
			table.insert(self.hands[player], card)
			self:show("Draw", player)
			self.session:push()
			task.wait(Config.DealGap)
		end
	until not card or away or self:fits(card)
	return drawn, card
end

function Eights:draw(player: Player)
	local drawn, card = self:drawToFit(player)
	if drawn == 0 then
		self.passes += 1
		self.news = `{player.DisplayName} passed`
		return
	end
	self.passes = 0
	self.news = `{player.DisplayName} drew {if drawn == 1 then "a card" else `{drawn} cards`}`
	if card and self.misses[player] == 0 and self:inGame(player) then
		local choice = self:ask(player, Config.TurnSeconds, {
			text = `You drew {nameOf(card)}`,
			options = { "Keep it" },
			cards = { card },
			prompt = "Play it or keep it",
		})
		if choice == 2 and self:inGame(player) then
			self:play(player, card)
		end
	end
end

function Eights:takeTurn(player: Player)
	local exposed = self.exposed
	local cards = self:fitting(self.hands[player])
	local choice = self:ask(player, Config.TurnSeconds, {
		text = `{self.news}. {player.DisplayName}'s turn`,
		options = { if #self.deck + #self.pile > 1 then "Draw until you can play" else "Pass" },
		cards = cards,
		prompt = `Your turn: play {self:rule()}`,
	})
	if self.exposed == exposed then
		self.exposed = nil
	end
	if not self:inGame(player) then
		self.news = `{player.DisplayName} left`
		return
	end
	self.misses[player] = if choice then 0 else (self.misses[player] or 0) + 1
	if self.misses[player] >= Config.MissedTurns then
		self.news = `{player.DisplayName} is away`
		task.defer(self.session.leave, self.session, player)
		task.wait()
		return
	end
	if choice and choice > 1 then
		self:play(player, cards[choice - 1])
	else
		self:draw(player)
	end
end

function Eights:lowest(): { Player }
	local best, players = math.huge, {}
	for _, player in self:order() do
		local size = #self.hands[player]
		if size < best then
			best, players = size, {}
		end
		if size == best then
			table.insert(players, player)
		end
	end
	return players
end

return function(session)
	local self = newGame(session)
	session.callFor = function(viewer)
		return self:callFor(viewer)
	end
	session.onCall = function(caller)
		self:onCall(caller)
	end
	self:settleHands()
	self:flipFirst()
	self:show("Flip")
	while true do
		self:settleHands()
		local player = self:step()
		self:takeTurn(player)
		if self:inGame(player) and #self.hands[player] == 0 then
			self.exposed = nil
			Profiles.add(player, "EightsWins", 1)
			Cash.wonGame(player)
			session:tell(
				{ title = TITLE, text = `{player.DisplayName} wins!`, detail = self:counts() },
				Config.ResultSeconds
			)
			return
		elseif self.passes >= #session.players then
			session:tell({
				title = TITLE,
				text = `No cards left. {session:names(self:lowest())} had the fewest`,
				detail = self:counts(),
			}, Config.ResultSeconds)
			return
		end
	end
end
