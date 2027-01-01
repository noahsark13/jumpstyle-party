local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardDuel = require(script.Parent.BoardDuel)
local Config = require(ReplicatedStorage.Config.TableGames)

local COLUMNS = Config.FourInARow.Columns
local ROWS = Config.FourInARow.Rows
local NEEDED = 4
local DIRECTIONS = { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } }

local rules = {
	title = Config.Games.FourInARow.Name,
	config = Config.FourInARow,
	stat = "FourInARowWins",
	cells = COLUMNS * ROWS,
	columns = COLUMNS,
	names = Config.FourInARow.Names,
}

function rules.open(board: { string }): { [number]: boolean }
	local open = {}
	for column = 1, COLUMNS do
		if board[column] == BoardDuel.EMPTY then
			open[column] = true
		end
	end
	return open
end

function rules.land(board: { string }, column: number): number
	local cell = column
	while cell + COLUMNS <= #board and board[cell + COLUMNS] == BoardDuel.EMPTY do
		cell += COLUMNS
	end
	return cell
end

function rules.lineAt(board: { string }, cell: number): { number }?
	local mark = board[cell]
	local column, row = (cell - 1) % COLUMNS + 1, (cell - 1) // COLUMNS + 1
	for _, direction in DIRECTIONS do
		local line = { cell }
		for _, way in { 1, -1 } do
			local x, y = column + direction[1] * way, row + direction[2] * way
			while x >= 1 and x <= COLUMNS and y >= 1 and y <= ROWS and board[(y - 1) * COLUMNS + x] == mark do
				table.insert(line, (y - 1) * COLUMNS + x)
				x += direction[1] * way
				y += direction[2] * way
			end
		end
		if #line >= NEEDED then
			return line
		end
	end
	return nil
end

return function(session)
	BoardDuel.run(session, rules)
end
