local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("TableGames")).TicTacToe
local BoardView = require(script.Parent:WaitForChild("BoardView"))
local GameSounds = require(script.Parent.Parent:WaitForChild("PitGames"):WaitForChild("GameSounds"))

local CELLS = 9
local EMPTY = "-"

local function paint(cell, mark: string, faded: boolean)
	local color = Config.Colors[mark]
	local transparency = if faded then Config.LoserFade else 0
	cell.X.Visible = mark == "X"
	cell.O.Visible = mark == "O"
	if mark == "X" then
		for _, stroke in { cell.X.Stroke1, cell.X.Stroke2 } do
			stroke.BackgroundColor3 = color
			stroke.BackgroundTransparency = transparency
		end
	elseif mark == "O" then
		cell.O.Ring.Color = color
		cell.O.Ring.Transparency = transparency
	end
end

BoardView.start({
	game = "TicTacToe",
	template = "BoardHologram",
	config = Config,
	build = function(view, choose)
		view.cells = {}
		for index = 1, CELLS do
			local cell = view.panel.Grid[`Cell{index}`]
			view.cells[index] = cell
			cell.Activated:Connect(function()
				choose(index)
			end)
		end
	end,
	draw = function(view, before: string, won: { string }?)
		if #before == #view.board and before ~= view.board and string.find(view.board, "[XO]") then
			GameSounds.play("BoardMark", view.part.Position)
		end
		for index, cell in view.cells do
			paint(cell, string.sub(view.board, index, index), won ~= nil and table.find(won, tostring(index)) == nil)
		end
	end,
	step = function(view, mine: boolean)
		for index, cell in view.cells do
			local free = mine and string.sub(view.board, index, index) == EMPTY
			cell.Active = free
			cell.BackgroundTransparency = if free and cell.GuiState ~= Enum.GuiState.Idle then Config.HoverFade else 1
		end
	end,
})
