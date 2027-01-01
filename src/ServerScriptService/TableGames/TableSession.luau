local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Analytics = require(ServerScriptService.Profiles.Analytics)
local Config = require(ReplicatedStorage.Config.TableGames)
local Profiles = require(ServerScriptService.Profiles.Profiles)
local games = {
	Questions = require(script.Parent.Games.Questions),
	Bottle = require(script.Parent.Games.Bottle),
	Eights = require(script.Parent.Games.Eights),
	TicTacToe = require(script.Parent.Games.TicTacToe),
	FourInARow = require(script.Parent.Games.FourInARow),
}

local stateRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TG_State")

local ATTRIBUTES = {
	"Game",
	"Card",
	"Deck",
	"Mover",
	"Move",
	"MoveId",
	"Question",
	"Kind",
	"AskId",
	"Board",
	"BoardLine",
	"BoardTurn",
	"BoardWon",
	"BoardId",
	"SpinAngle",
	"SpinTurns",
	"SpinBy",
	"SpinPick",
	"SpinAt",
	"SpinId",
}

local TableSession = {}
TableSession.__index = TableSession

function TableSession.new(marker: BasePart, seats: { Seat })
	local self = setmetatable({
		marker = marker,
		seats = seats,
		seated = {},
		players = {},
		replies = {},
		state = "Idle",
		lastId = 0,
	}, TableSession)
	for _, seat in seats do
		seat:GetPropertyChangedSignal("Occupant"):Connect(function()
			self:update()
		end)
	end
	self:update()
	return self
end

function TableSession:names(list: { Player }): string
	local names = {}
	for _, player in list do
		table.insert(names, player.DisplayName)
	end
	if #names < 2 then
		return names[1] or ""
	end
	local last = table.remove(names)
	return `{table.concat(names, ", ")} and {last}`
end

function TableSession:pending(view): (number, number)
	local asked, waiting = 0, 0
	for _, player in self.players do
		if not view.asks or view.asks(player) then
			asked += 1
			if not view.answers[player] then
				waiting += 1
			end
		end
	end
	return waiting, asked
end

local function isOffered(view, choice: number): boolean
	return view.options[choice] ~= nil or (view.cards ~= nil and view.cards[choice - #view.options] ~= nil)
end

function TableSession:playView(player: Player)
	local view = self.view
	if not view then
		return nil
	end
	local asked = view.asking and (not view.asks or view.asks(player))
	local status = view.waiting
	if asked and not view.answers[player] then
		status = view.prompt
	elseif view.asking and not view.waiting then
		local waiting, total = self:pending(view)
		status = `{total - waiting} of {total} answered`
	end
	return {
		mode = "play",
		game = self.game,
		id = view.id,
		title = view.title,
		text = view.text,
		detail = view.detail,
		hand = view.hand and view.hand(player),
		options = if asked then view.options else nil,
		tints = view.tints,
		board = view.board,
		columns = view.columns,
		call = self.callFor and self.callFor(player),
		active = asked and not view.answers[player],
		choice = view.answers[player],
		status = status,
		endsAt = view.endsAt,
		length = view.length,
	}
end

function TableSession:viewFor(player: Player)
	local joined = table.find(self.players, player) ~= nil
	local info = self.game and Config.Games[self.game]
	if self.state == "Open" then
		return { mode = "open", game = self.game, title = info.Name }
	elseif self.state == "Play" and joined then
		return self:playView(player)
	elseif self.state == "Lobby" and joined then
		return {
			mode = "lobby",
			game = self.game,
			title = info.Name,
			text = if #self.seated < info.MinPlayers
				then `Needs {info.MinPlayers} players, {#self.seated} at the table`
				else "Asking the table",
			detail = `In: {self:names(self.players)}`,
			endsAt = self.startsAt,
			length = Config.LobbySeconds,
		}
	elseif self.state == "Lobby" and self.replies[player] == nil then
		return {
			mode = "invite",
			game = self.game,
			title = info.Name,
			text = `{self:names({ self.players[1] })} wants to play {info.Name}`,
			detail = info.About,
			endsAt = self.startsAt,
			length = Config.LobbySeconds,
		}
	end
	return { mode = "idle", joinable = info and info.Name, notice = self.notice }
end

function TableSession:push()
	for _, player in self.seated do
		local view = self:viewFor(player)
		if view then
			stateRemote:FireClient(player, view)
		end
	end
end

function TableSession:drop(player: Player)
	local index = table.find(self.players, player)
	if index then
		table.remove(self.players, index)
		player:SetAttribute("CardsLeft", nil)
	end
	if self.view then
		self.view.answers[player] = nil
	end
end

function TableSession:close(notice: string?)
	local thread = self.thread
	self.thread = nil
	self.state = "Idle"
	self.game = nil
	self.view = nil
	self.startsAt = nil
	self.callFor = nil
	self.onCall = nil
	self.notice = notice
	for _, player in self.players do
		player:SetAttribute("CardsLeft", nil)
	end
	table.clear(self.players)
	table.clear(self.replies)
	for _, name in ATTRIBUTES do
		self.marker:SetAttribute(name, nil)
	end
	self:push()
	self.notice = nil
	if thread and thread ~= coroutine.running() then
		task.cancel(thread)
	end
end

function TableSession:check()
	if self.state == "Lobby" and #self.players == 0 or self.state == "Open" and #self.seated == 0 then
		self:close()
	elseif self.state == "Play" and #self.players < Config.Games[self.game].MinPlayers then
		self:close("Not enough players left")
	end
end

function TableSession:update()
	local seated = {}
	for _, seat in self.seats do
		local humanoid = seat.Occupant
		local player = humanoid and Players:GetPlayerFromCharacter(humanoid.Parent)
		if player and player.Parent then
			table.insert(seated, player)
		end
	end
	local before = self.seated
	self.seated = seated
	for _, player in before do
		if not table.find(seated, player) then
			self.replies[player] = nil
			self:drop(player)
			if player.Parent then
				stateRemote:FireClient(player, nil)
			end
		end
	end
	self:check()
	self:push()
end

function TableSession:everyoneReplied(): boolean
	for _, player in self.seated do
		if self.replies[player] == nil then
			return false
		end
	end
	return true
end

function TableSession:gather(): boolean
	local needed = Config.Games[self.game].MinPlayers
	while true do
		local now = Workspace:GetServerTimeNow()
		if #self.seated < needed then
			if self.startsAt then
				self.startsAt = nil
				self:push()
			end
		else
			if not self.startsAt then
				self.startsAt = now + Config.LobbySeconds
				self:push()
			end
			if self:everyoneReplied() or now >= self.startsAt then
				return #self.players >= needed
			end
		end
		task.wait(Config.PollSeconds)
	end
end

function TableSession:run()
	if not self:gather() then
		self:close(if #self.players > 1 then "Not enough players joined" else "Nobody joined this time")
		return
	end
	self.state = "Play"
	self.marker:SetAttribute("Game", self.game)
	for _, player in self.players do
		Analytics.step(player, "Games", "Game Started")
	end
	local ok, message = pcall(games[self.game], self)
	if not ok then
		warn(`[TableGames] {self.game} stopped: {message}`)
	elseif #self.players > 1 then
		for _, player in self.players do
			Profiles.add(player, "GamesPlayed", 1)
			Analytics.step(player, "Games", "Game Finished")
		end
	end
	self:close(if ok then "Good game" else nil)
end

function TableSession:start(player: Player, key: unknown)
	if self.state ~= "Idle" or type(key) ~= "string" or not Config.Games[key] then
		return
	end
	self.game = key
	if Config.Games[key].Open then
		self.state = "Open"
		self.marker:SetAttribute("Game", key)
		games[key].open(self)
		Analytics.event(player, "OpenGamePicked", 1, key)
		self:push()
		return
	end
	self.state = "Lobby"
	self.players = { player }
	self.replies = { [player] = true }
	Analytics.begin(player, "Games", key)
	self:push()
	self.thread = task.defer(self.run, self)
end

function TableSession:join(player: Player)
	if self.state == "Idle" or self.state == "Open" or table.find(self.players, player) then
		return
	end
	self.replies[player] = true
	table.insert(self.players, player)
	Analytics.begin(player, "Games", self.game)
	if self.state == "Play" then
		Analytics.step(player, "Games", "Game Started")
	end
	self:push()
end

function TableSession:leave(player: Player)
	if self.state == "Idle" or self.state == "Open" then
		return
	end
	self.replies[player] = false
	self:drop(player)
	self:check()
	self:push()
end

function TableSession:choose(player: Player, id: unknown, choice: unknown)
	local view = self.view
	if self.state ~= "Play" or not view or not view.asking or id ~= view.id or view.answers[player] then
		return
	end
	if type(choice) ~= "number" or not isOffered(view, choice) or not table.find(self.players, player) then
		return
	end
	if view.asks and not view.asks(player) then
		return
	end
	view.answers[player] = choice
	if view.onAnswer then
		view.onAnswer(player)
	end
	self:push()
end

function TableSession:call(player: Player)
	if self.state == "Play" and self.onCall and table.find(self.players, player) then
		self.onCall(player)
		self:push()
	end
end

local function isKind(key: unknown): boolean
	for _, kind in Config.Questions.Kinds do
		if kind.Key == key then
			return true
		end
	end
	return false
end

function TableSession:askTable(_player: Player, kind: unknown)
	local now = os.clock()
	if self.game ~= "Questions" or not isKind(kind) or now - (self.askedAt or 0) < Config.Questions.GapSeconds then
		return
	end
	self.askedAt = now
	games.Questions.ask(self, kind)
end

function TableSession:seatOf(player: Player): Seat?
	for _, seat in self.seats do
		local humanoid = seat.Occupant
		if humanoid and humanoid.Parent == player.Character then
			return seat
		end
	end
	return nil
end

function TableSession:spin(player: Player)
	if self.game == "Bottle" then
		games.Bottle.spin(self, player)
	end
end

function TableSession:putAway()
	if self.state == "Open" then
		self:close()
	end
end

function TableSession:show(view, seconds: number)
	self.lastId += 1
	view.id = self.lastId
	view.length = seconds
	view.endsAt = Workspace:GetServerTimeNow() + seconds
	view.answers = view.answers or {}
	self.view = view
	self:push()
end

function TableSession:ask(view, seconds: number): { [Player]: number }
	view.asking = true
	self:show(view, seconds)
	while Workspace:GetServerTimeNow() < view.endsAt and self:pending(view) > 0 do
		task.wait(Config.PollSeconds)
	end
	view.asking = false
	return view.answers
end

function TableSession:tell(view, seconds: number)
	self:show(view, seconds)
	task.wait(seconds)
end

function TableSession:lay(card: string, left: number, move: string, mover: Player?)
	local marker = self.marker
	marker:SetAttribute("Card", card)
	marker:SetAttribute("Deck", left)
	marker:SetAttribute("Mover", mover and mover.UserId)
	marker:SetAttribute("Move", move)
	marker:SetAttribute("MoveId", (marker:GetAttribute("MoveId") or 0) + 1)
end

return TableSession
