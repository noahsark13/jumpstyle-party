local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.TableGames).Eights

local TITLE = "Crazy Eights"
local WILD = "8"
local RANKS = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K" }
local SUITS = { "♠", "♥", "♣", "♦" }
local SUIT_OPTIONS = { "♠  Spades", "♥  Hearts", "♣  Clubs", "♦  Diamonds" }

local random = Random.new()

local Eights = {}
Eights.__index = Eights

local function label(card): string
	return card.rank .. card.suit
end

local function buildDeck(playerCount: number)
	local deck = {}
	for _ = 1, math.ceil(playerCount / Config.PlayersPerDeck) do
		for suitOrder, suit in SUITS do
			for rankOrder, rank in RANKS do
				table.insert(deck, { rank = rank, suit = suit, order = suitOrder * #RANKS + rankOrder })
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
		suit = nil,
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

function Eights:take()
	if #self.deck == 0 then
		local top = table.remove(self.pile)
		self.deck, self.pile = self.pile, { top }
		random:Shuffle(self.deck)
	end
	return table.remove(self.deck)
end

function Eights:show(move: string, player: Player?)
	local rank = self.pile[#self.pile].rank
	self.session:lay(rank .. self.suit, #self.deck, move, player)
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
			local size = if #self.session.players > 2 then Config.HandSize else Config.HandSizeForTwo
			local hand = {}
			for _ = 1, math.max(size, self.leftWith[player] or 0) do
				table.insert(hand, self:take())
			end
			self.hands[player] = hand
		end
	end
end

function Eights:flipFirst()
	local index = #self.deck
	while self.deck[index].rank == WILD do
		index -= 1
	end
	local card = table.remove(self.deck, index)
	self.pile = { card }
	self.suit = card.suit
	self.news = `{label(card)} starts`
end

function Eights:fits(card): boolean
	return card.rank == WILD or card.suit == self.suit or card.rank == self.pile[#self.pile].rank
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
	return if top.rank == WILD then `{self.suit} or an 8` else `{self.suit}, {top.rank} or an 8`
end

function Eights:counts(): string
	local parts = {}
	for _, player in self:order() do
		if self.hands[player] then
			table.insert(parts, `{player.DisplayName} {#self.hands[player]}`)
		end
	end
	return table.concat(parts, "   ")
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
		table.insert(list, { text = label(card), choice = index and index + offset })
	end
	return list
end

function Eights:ask(player: Player, text: string, options: { string }, cards, prompt: string): number?
	local answers = self.session:ask({
		title = TITLE,
		text = text,
		detail = self:counts(),
		options = options,
		cards = cards,
		hand = function(viewer)
			return self:handView(viewer, if viewer == player then cards else {}, #options)
		end,
		prompt = prompt,
		waiting = `Next card: {self:rule()}`,
		asks = function(other)
			return other == player
		end,
	}, Config.TurnSeconds)
	return answers[player]
end

function Eights:callSuit(player: Player)
	local choice = self:ask(player, `{player.DisplayName} played an 8`, SUIT_OPTIONS, {}, "Pick the next suit")
	if choice then
		self.suit = SUITS[choice]
	end
	self.news = `{player.DisplayName} called {self.suit}`
	self:show("Call")
end

function Eights:play(player: Player, card)
	local hand = self.hands[player]
	table.remove(hand, table.find(hand, card))
	table.insert(self.pile, card)
	self.passes = 0
	self.suit = card.suit
	self.news = `{player.DisplayName} played {label(card)}`
	self:show("Play", player)
	if #hand > 0 and card.rank == WILD then
		self:callSuit(player)
	end
end

function Eights:draw(player: Player)
	local card = self:take()
	if not card then
		self.passes += 1
		self.news = `{player.DisplayName} passed`
		return
	end
	self.passes = 0
	table.insert(self.hands[player], card)
	self.news = `{player.DisplayName} drew a card`
	self:show("Draw", player)
	if self.misses[player] == 0 and self:fits(card) then
		local choice = self:ask(player, `You drew {label(card)}`, { "Keep it" }, { card }, "Play it or keep it")
		if choice == 2 and self:inGame(player) then
			self:play(player, card)
		end
	end
end

function Eights:takeTurn(player: Player)
	local cards = self:fitting(self.hands[player])
	local drawing = if #self.deck + #self.pile > 1 then "Draw a card" else "Pass"
	local text = `{self.news}. {player.DisplayName}'s turn`
	local choice = self:ask(player, text, { drawing }, cards, `Your turn: play {self:rule()}`)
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
	self:settleHands()
	self:flipFirst()
	self:show("Flip")
	local last, place = nil, random:NextInteger(1, #session.players)
	while true do
		self:settleHands()
		local order = self:order()
		local at = last and table.find(order, last)
		place = (if at then at else place - 1) % #order + 1
		last = order[place]
		self:takeTurn(last)
		if self:inGame(last) and #self.hands[last] == 0 then
			session:tell(
				{ title = TITLE, text = `{last.DisplayName} wins!`, detail = self:counts() },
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
