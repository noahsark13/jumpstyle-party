local ServerScriptService = game:GetService("ServerScriptService")

local Analytics = require(ServerScriptService.Profiles.Analytics)
local Cash = require(ServerScriptService.Cash.Cash)
local Profiles = require(ServerScriptService.Profiles.Profiles)

local MARKS = { "X", "O" }

local BoardDuel = {}
BoardDuel.__index = BoardDuel
BoardDuel.EMPTY = "-"

function BoardDuel:inGame(player: Player): boolean
	return table.find(self.session.players, player) ~= nil
end

function BoardDuel:refreshQueue()
	for index = #self.queue, 1, -1 do
		if not self:inGame(self.queue[index]) then
			table.remove(self.queue, index)
		end
	end
	for _, player in self.session.players do
		if not table.find(self.queue, player) then
			table.insert(self.queue, player)
		end
		self.wins[player] = self.wins[player] or 0
	end
end

function BoardDuel:score(): string
	local parts = {}
	for _, player in self.queue do
		if self:inGame(player) then
			table.insert(parts, `{player.DisplayName} {self.wins[player]}`)
		end
	end
	local text = table.concat(parts, "   ")
	local nextUp = self.queue[#self.pair + 1]
	return if nextUp and self:inGame(nextUp) then `{text}\nNext up: {nextUp.DisplayName}` else text
end

function BoardDuel:display(line: string, turn: string?, won: { number }?)
	local marker = self.session.marker
	marker:SetAttribute("Board", table.concat(self.board))
	marker:SetAttribute("BoardLine", line)
	marker:SetAttribute("BoardTurn", turn)
	marker:SetAttribute("BoardWon", won and table.concat(won, ","))
	marker:SetAttribute("BoardId", (marker:GetAttribute("BoardId") or 0) + 1)
end

function BoardDuel:view(view)
	view.title = self.rules.title
	view.detail = self:score()
	view.board = if self.rules.columns then nil else table.concat(self.board)
	view.columns = self.rules.columns
	return view
end

function BoardDuel:noteMiss(player: Player, missed: boolean)
	self.misses[player] = if missed then (self.misses[player] or 0) + 1 else 0
	if self.misses[player] >= self.rules.config.MissedTurns and self:inGame(player) then
		task.defer(self.session.leave, self.session, player)
		task.wait()
	end
end

function BoardDuel:move(turn: number): (Player?, string?, { number }?)
	local mover, other = self.pair[turn], self.pair[3 - turn]
	local mark = MARKS[turn]
	self:display(`{mover.DisplayName}'s turn`, mark)
	local answers = self.session:ask(
		self:view({
			options = {},
			cards = self.rules.open(self.board),
			prompt = `Your turn, you're {self.rules.names[turn]}`,
			waiting = `{mover.DisplayName}'s turn ({self.rules.names[turn]})`,
			asks = function(player)
				return player == mover and self:inGame(other)
			end,
		}),
		self.rules.config.TurnSeconds
	)
	if not self:inGame(other) then
		return mover, `{other.DisplayName} left`
	elseif not self:inGame(mover) then
		return other, `{mover.DisplayName} left`
	end
	local choice = answers[mover]
	self:noteMiss(mover, choice == nil)
	if not choice then
		return other, `{mover.DisplayName} ran out of time`
	end
	local cell = self.rules.land(self.board, choice)
	self.board[cell] = mark
	local line = self.rules.lineAt(self.board, cell)
	if line then
		return mover, `{mover.DisplayName} wins!`, line
	end
	return nil
end

function BoardDuel:round()
	self.board = table.create(self.rules.cells, BoardDuel.EMPTY)
	self.pair = { self.queue[1], self.queue[2] }
	local winner, line, won
	for count = 1, self.rules.cells do
		winner, line, won = self:move((count - 1) % 2 + 1)
		if winner then
			break
		end
	end
	if winner then
		self.wins[winner] += 1
		if won then
			Profiles.add(winner, self.rules.stat, 1)
			Cash.wonGame(winner)
		end
	end
	if won or not winner then
		for _, player in self.pair do
			Profiles.add(player, "GamesPlayed", 1)
			Analytics.step(player, "Games", "Game Finished")
		end
	end
	line = line or "It's a draw"
	self:display(line, nil, won)
	self.session:tell(self:view({ waiting = line }), self.rules.config.ResultSeconds)
	self:rotate(winner or self.pair[1])
end

function BoardDuel:rotate(stays: Player)
	local goes = if self.pair[1] == stays then self.pair[2] else self.pair[1]
	local queue = table.move(self.queue, 3, #self.queue, 1, {})
	table.insert(queue, goes)
	table.insert(queue, 2, stays)
	self.queue = queue
end

function BoardDuel.run(session, rules)
	local self =
		setmetatable({ session = session, rules = rules, queue = {}, pair = {}, wins = {}, misses = {} }, BoardDuel)
	while true do
		self:refreshQueue()
		self:round()
	end
end

return BoardDuel
