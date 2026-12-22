local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Config.TableGames).Answers
local AnswerCards = require(ServerScriptService.TableGames.AnswerCards)
local Profiles = require(ServerScriptService.Profiles.Profiles)

local TITLE = "Wrong Answers Only"
local SEPARATOR = "\n"

local random = Random.new()

local Answers = {}
Answers.__index = Answers

local function shuffled(list: { string }): { string }
	local deck = table.clone(list)
	random:Shuffle(deck)
	return deck
end

local function newGame(session)
	return setmetatable({
		session = session,
		prompts = shuffled(AnswerCards.Prompts),
		deck = shuffled(AnswerCards.Answers),
		discard = {},
		hands = {},
		wins = {},
		misses = {},
		judge = nil,
		judgePlace = random:NextInteger(1, #session.players),
	}, Answers)
end

function Answers:inGame(player: Player): boolean
	return table.find(self.session.players, player) ~= nil
end

function Answers:order(): { Player }
	local order = {}
	for _, player in self.session.seated do
		if self:inGame(player) then
			table.insert(order, player)
		end
	end
	return order
end

function Answers:nextJudge()
	local order = self:order()
	local at = self.judge and table.find(order, self.judge)
	self.judgePlace = ((if at then at + 1 else self.judgePlace) - 1) % #order + 1
	self.judge = order[self.judgePlace]
end

function Answers:nextPrompt(): string
	if #self.prompts == 0 then
		self.prompts = shuffled(AnswerCards.Prompts)
	end
	return table.remove(self.prompts)
end

function Answers:take(): string
	if #self.deck == 0 then
		self.deck, self.discard = self.discard, {}
		random:Shuffle(self.deck)
	end
	return table.remove(self.deck)
end

function Answers:settleHands()
	for player, hand in self.hands do
		if not self:inGame(player) then
			table.move(hand, 1, #hand, #self.discard + 1, self.discard)
			self.hands[player] = nil
		end
	end
	for _, player in self.session.players do
		local hand = self.hands[player] or {}
		self.hands[player] = hand
		while #hand < Config.HandSize do
			table.insert(hand, self:take())
		end
		self.wins[player] = self.wins[player] or 0
		player:SetAttribute("CardsLeft", #hand)
	end
end

function Answers:score(): string
	local parts = {}
	for _, player in self:order() do
		table.insert(parts, `{player.DisplayName} {self.wins[player] or 0}`)
	end
	return `{table.concat(parts, "   ")}   (first to {Config.WinsNeeded})`
end

function Answers:display(line: string, played: number, answers: { string }?, winner: number?)
	local marker = self.session.marker
	marker:SetAttribute("Prompt", self.prompt)
	marker:SetAttribute("Line", line)
	marker:SetAttribute("Played", played)
	marker:SetAttribute("Answers", answers and table.concat(answers, SEPARATOR))
	marker:SetAttribute("Winner", winner)
	marker:SetAttribute("RoundId", (marker:GetAttribute("RoundId") or 0) + 1)
end

function Answers:view(view)
	view.title = TITLE
	view.text = view.text or self.prompt
	view.detail = self:score()
	return view
end

local function faces(texts: { string }, playable: boolean)
	local list = {}
	for index, text in texts do
		table.insert(list, { text = text, choice = if playable then index else nil })
	end
	return list
end

function Answers:noteMisses(asked: { Player }, answers: { [Player]: number })
	for _, player in asked do
		self.misses[player] = if answers[player] then 0 else (self.misses[player] or 0) + 1
		if self.misses[player] >= Config.MissedRounds and self:inGame(player) then
			task.defer(self.session.leave, self.session, player)
		end
	end
	task.wait()
end

function Answers:collect()
	local judge = self.judge
	local line = `{judge.DisplayName} is judging`
	local asked, played = {}, 0
	for _, player in self.session.players do
		if player ~= judge then
			table.insert(asked, player)
		end
	end
	self:display(line, played)
	local answers = self.session:ask(
		self:view({
			options = {},
			cards = table.create(Config.HandSize, true),
			prompt = "Pick your answer",
			asks = function(player)
				return table.find(asked, player) ~= nil
			end,
			hand = function(player)
				local hand = self.hands[player]
				return hand and faces(hand, player ~= judge)
			end,
			onAnswer = function(player)
				played += 1
				player:SetAttribute("CardsLeft", #self.hands[player] - 1)
				self:display(line, played)
			end,
		}),
		Config.PickSeconds
	)
	local entries = {}
	for _, player in asked do
		local choice = answers[player]
		if choice and self:inGame(player) then
			local text = table.remove(self.hands[player], choice)
			table.insert(self.discard, text)
			table.insert(entries, { player = player, text = text })
		end
	end
	random:Shuffle(entries)
	self:noteMisses(asked, answers)
	return entries
end

function Answers:pickWinner(entries, texts: { string }): number
	local judge = self.judge
	if #entries == 1 or not self:inGame(judge) then
		return random:NextInteger(1, #entries)
	end
	self:display(`{judge.DisplayName} is picking`, #entries, texts)
	local answers = self.session:ask(
		self:view({
			options = {},
			cards = texts,
			prompt = "Pick the funniest one",
			waiting = `{judge.DisplayName} is picking the funniest`,
			asks = function(player)
				return player == judge
			end,
			hand = function(player)
				return faces(texts, player == judge)
			end,
		}),
		Config.JudgeSeconds
	)
	self:noteMisses({ judge }, answers)
	return answers[judge] or random:NextInteger(1, #entries)
end

function Answers:round(): Player?
	self:settleHands()
	self:nextJudge()
	self.prompt = self:nextPrompt()
	local entries = self:collect()
	if #entries == 0 then
		self:display("Nobody answered", 0)
		self.session:tell(self:view({ waiting = "Nobody answered" }), Config.SkipSeconds)
		return nil
	end
	local texts = {}
	for _, entry in entries do
		table.insert(texts, entry.text)
	end
	local index = self:pickWinner(entries, texts)
	local winner = entries[index].player
	local line = `{winner.DisplayName} gets the point`
	self.wins[winner] = (self.wins[winner] or 0) + 1
	self:display(line, #entries, texts, index)
	self.session:tell(self:view({ waiting = `{line}: {texts[index]}` }), Config.RevealSeconds)
	return if self.wins[winner] >= Config.WinsNeeded and self:inGame(winner) then winner else nil
end

return function(session)
	local self = newGame(session)
	while true do
		local champion = self:round()
		if champion then
			Profiles.add(champion, "AnswersWins", 1)
			self:display(`{champion.DisplayName} wins the game!`, 0)
			session:tell(self:view({ text = `{champion.DisplayName} wins!` }), Config.ResultSeconds)
			return
		end
	end
end
