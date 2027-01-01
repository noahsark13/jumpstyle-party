local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("TableGames")).FourInARow
local BoardView = require(script.Parent:WaitForChild("BoardView"))
local GameSounds = require(script.Parent.Parent:WaitForChild("PitGames"):WaitForChild("GameSounds"))

local COLUMNS = Config.Columns
local EMPTY = "-"
local CENTER = UDim2.fromScale(0.5, 0.5)

local function markAt(board: string, cell: number): string
	return string.sub(board, cell, cell)
end

local function landing(board: string, column: number): number?
	if markAt(board, column) ~= EMPTY then
		return nil
	end
	local cell = column
	while markAt(board, cell + COLUMNS) == EMPTY do
		cell += COLUMNS
	end
	return cell
end

local function drop(view, cell: number)
	local disc = view.cells[cell].Disc
	local row = (cell - 1) // COLUMNS + 1
	local seconds = Config.FallSeconds * math.sqrt(row)
	disc.Position = CENTER - UDim2.fromScale(0, row)
	TweenService
		:Create(disc, TweenInfo.new(seconds, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out), { Position = CENTER })
		:Play()
	task.delay(seconds * Config.FirstBounce, GameSounds.play, "BoardMark", view.part.Position)
end

BoardView.start({
	game = "FourInARow",
	template = "FourHologram",
	config = Config,
	build = function(view, choose)
		view.cells = {}
		view.columns = {}
		for index = 1, COLUMNS * Config.Rows do
			view.cells[index] = view.panel.Grid[`Cell{index}`]
		end
		for column = 1, COLUMNS do
			local button = view.panel.Columns[`Column{column}`]
			view.columns[column] = button
			button.Activated:Connect(function()
				choose(column)
			end)
		end
	end,
	draw = function(view, before: string, won: { string }?)
		for index, cell in view.cells do
			local mark = markAt(view.board, index)
			cell.Disc.Visible = mark ~= EMPTY
			cell.Disc.Last.Enabled = false
			if mark ~= EMPTY then
				local faded = won ~= nil and table.find(won, tostring(index)) == nil
				cell.Disc.BackgroundColor3 = Config.Colors[mark]
				cell.Disc.BackgroundTransparency = if faded then Config.LoserFade else 0
				if markAt(before, index) == EMPTY then
					view.last = index
					drop(view, index)
				end
			end
		end
		if view.last and markAt(view.board, view.last) ~= EMPTY then
			view.cells[view.last].Disc.Last.Enabled = true
		end
	end,
	step = function(view, mine: boolean)
		local aimed
		for column, button in view.columns do
			local cell = mine and landing(view.board, column)
			local hovered = cell and button.GuiState ~= Enum.GuiState.Idle
			button.Active = cell ~= nil and cell ~= false
			button.BackgroundTransparency = if hovered then Config.HoverFade else 1
			if hovered then
				aimed = cell
			end
		end
		if view.aimed ~= aimed then
			if view.aimed then
				view.cells[view.aimed].Ghost.Visible = false
			end
			view.aimed = aimed
			if aimed then
				local ghost = view.cells[aimed].Ghost
				ghost.BackgroundColor3 = Config.Colors[view.turn]
				ghost.BackgroundTransparency = Config.GhostFade
				ghost.Visible = true
			end
		end
	end,
})
