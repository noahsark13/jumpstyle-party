local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardDuel = require(script.Parent.BoardDuel)
local Config = require(ReplicatedStorage.Config.TableGames)

local CELLS = 9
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

local rules = {
	title = Config.Games.TicTacToe.Name,
	config = Config.TicTacToe,
	stat = "TicTacToeWins",
	cells = CELLS,
	names = { "X", "O" },
}

function rules.open(board: { string }): { [number]: boolean }
	local open = {}
	for cell = 1, CELLS do
		if board[cell] == BoardDuel.EMPTY then
			open[cell] = true
		end
	end
	return open
end

function rules.land(_board: { string }, choice: number): number
	return choice
end

function rules.lineAt(board: { string }, cell: number): { number }?
	local mark = board[cell]
	for _, line in LINES do
		if board[line[1]] == mark and board[line[2]] == mark and board[line[3]] == mark then
			return line
		end
	end
	return nil
end

return function(session)
	BoardDuel.run(session, rules)
end
