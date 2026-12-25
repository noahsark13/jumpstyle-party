local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Config.TableGames).TicTacToe
local Cash = require(ServerScriptService.Cash.Cash)
local Profiles = require(ServerScriptService.Profiles.Profiles)

local TITLE = "Tic Tac Toe"
local EMPTY = "-"
local CELLS = 9
local MARKS = { "X", "O" }
local LINES = {
	{ 1, 2, 3 },
	{ 4, 5, 6 },
	{ 7, 8, 9 },
	{ 1, 4, 7 },
	{ 2, 5, 8 },
	{ 3, 6, 9 },
	{ 1, 5, 9 },
	{ 3, 5, 7 },
}

local TicTacToe = {}
TicTacToe.__index = TicTacToe

function TicTacToe:inGame(player: Player): boolean
	return table.find(self.session.players, player) ~= nil
end

function TicTacToe:refreshQueue()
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

function TicTacToe:score(): string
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

function TicTacToe:display(line: string, turn: string?, won: { number }?)
	local marker = self.session.marker
	marker:SetAttribute("Board", table.concat(self.board))
	marker:SetAttribute("BoardLine", line)
	marker:SetAttribute("BoardTurn", turn)
	marker:SetAttribute("BoardWon", won and table.concat(won))
	marker:SetAttribute("BoardId", (marker:GetAttribute("BoardId") or 0) + 1)
end

function TicTacToe:view(view)
	view.title = TITLE
	view.detail = self:score()
	view.board = table.concat(self.board)
	return view
end

function TicTacToe:lineOf(mark: string): { number }?
	for _, line in LINES do
		if self.board[line[1]] == mark and self.board[line[2]] == mark and self.board[line[3]] == mark then
			return line
		end
	end
	return nil
end

function TicTacToe:noteMiss(player: Player, missed: boolean)
	self.misses[player] = if missed then (self.misses[player] or 0) + 1 else 0
	if self.misses[player] >= Config.MissedTurns and self:inGame(player) then
		task.defer(self.session.leave, self.session, player)
		task.wait()
	end
end

function TicTacToe:move(turn: number): (Player?, string?, { number }?)
	local mover, other = self.pair[turn], self.pair[3 - turn]
	local mark = MARKS[turn]
	local free = {}
	for cell = 1, CELLS do
		free[cell] = if self.board[cell] == EMPTY then true else nil
	end
	self:display(`{mover.DisplayName}'s turn`, mark)
	local answers = self.session:ask(
		self:view({
			options = {},
			cards = free,
			prompt = `Your turn, you're {mark}`,
			waiting = `{mover.DisplayName}'s turn ({mark})`,
			asks = function(player)
				return player == mover and self:inGame(other)
			end,
		}),
		Config.TurnSeconds
	)
	if not self:inGame(other) then
		return mover, `{other.DisplayName} left`
	elseif not self:inGame(mover) then
		return other, `{mover.DisplayName} left`
	end
	local cell = answers[mover]
	self:noteMiss(mover, cell == nil)
	if not cell then
		return other, `{mover.DisplayName} ran out of time`
	end
	self.board[cell] = mark
	local line = self:lineOf(mark)
	if line then
		return mover, `{mover.DisplayName} wins!`, line
	end
	return nil
end

function TicTacToe:round()
	self.board = table.create(CELLS, EMPTY)
	self.pair = { self.queue[1], self.queue[2] }
	local winner, line, won
	for count = 1, CELLS do
		winner, line, won = self:move((count - 1) % 2 + 1)
		if winner then
			break
		end
	end
	if winner then
		self.wins[winner] += 1
		if won then
			Profiles.add(winner, "TicTacToeWins", 1)
			Cash.wonGame(winner)
		end
	end
	line = line or "It's a draw"
	self:display(line, nil, won)
	self.session:tell(self:view({ waiting = line }), Config.ResultSeconds)
	self:rotate(winner or self.pair[1])
end

function TicTacToe:rotate(stays: Player)
	local goes = if self.pair[1] == stays then self.pair[2] else self.pair[1]
	local queue = table.move(self.queue, 3, #self.queue, 1, {})
	table.insert(queue, goes)
	table.insert(queue, 2, stays)
	self.queue = queue
end

return function(session)
	local self = setmetatable({ session = session, queue = {}, pair = {}, wins = {}, misses = {} }, TicTacToe)
	while true do
		self:refreshQueue()
		self:round()
	end
end
