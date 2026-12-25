local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("TableGames")).TicTacToe
local TableLayout = require(ReplicatedStorage:WaitForChild("TableGames"):WaitForChild("TableLayout"))
local pitGames = script.Parent.Parent:WaitForChild("PitGames")
local GameSounds = require(pitGames:WaitForChild("GameSounds"))

local GAME = "TicTacToe"
local STEP_NAME = "BoardHolograms"
local CELLS = 9
local EMPTY = "-"
local WHITE = Color3.new(1, 1, 1)

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local stateRemote = remotes:WaitForChild("TG_State")
local actionRemote = remotes:WaitForChild("TG_Action")
local template = ReplicatedStorage:WaitForChild("TableGameProps"):WaitForChild("BoardHologram")

local views = {}
local watched = {}
local turnId: number? = nil

local function sitsAt(marker: Instance): boolean
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	return seat ~= nil and string.match(seat.Name, "^(.*)_%d+$") == marker.Name
end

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

local function draw(view)
	local marker = view.marker
	local board = marker:GetAttribute("Board")
	if not board then
		return
	end
	local won = marker:GetAttribute("BoardWon")
	local turn = marker:GetAttribute("BoardTurn")
	if #view.board == #board and board ~= view.board and string.find(board, "[XO]") then
		GameSounds.play("BoardMark", view.part.Position)
	end
	view.board = board
	view.panel.Line.Text = marker:GetAttribute("BoardLine")
	view.panel.Line.TextColor3 = if turn then Config.Colors[turn] else WHITE
	for index, cell in view.cells do
		paint(cell, string.sub(board, index, index), won ~= nil and not string.find(won, tostring(index), 1, true))
	end
end

local function open(marker: BasePart)
	local part = template:Clone()
	local gui = part.Front
	local view = { marker = marker, part = part, gui = gui, panel = gui.Panel, cells = {}, board = "" }
	part.Parent = Workspace
	gui.Adornee = part
	gui.Parent = playerGui
	for index = 1, CELLS do
		local cell = gui.Panel.Grid[`Cell{index}`]
		view.cells[index] = cell
		cell.Activated:Connect(function()
			if turnId and sitsAt(marker) then
				actionRemote:FireServer("Choose", turnId, index)
			end
		end)
	end
	view.moved = marker:GetAttributeChangedSignal("BoardId"):Connect(function()
		draw(view)
	end)
	draw(view)
	views[marker] = view
end

local function close(marker: Instance)
	local view = views[marker]
	if view then
		views[marker] = nil
		view.moved:Disconnect()
		view.gui:Destroy()
		view.part:Destroy()
	end
end

local function refresh(marker: Instance)
	local wanted = marker:GetAttribute("Game") == GAME
	if wanted and not views[marker] then
		open(marker :: BasePart)
	elseif not wanted then
		close(marker)
	end
end

local function add(marker: Instance)
	if not watched[marker] then
		watched[marker] = marker:GetAttributeChangedSignal("Game"):Connect(function()
			refresh(marker)
		end)
		refresh(marker)
	end
end

stateRemote.OnClientEvent:Connect(function(new)
	turnId = if new and new.board and new.active then new.id else nil
end)

CollectionService:GetInstanceAddedSignal(TableLayout.TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(TableLayout.TAG):Connect(function(marker)
	if watched[marker] then
		watched[marker]:Disconnect()
		watched[marker] = nil
	end
	close(marker)
end)
for _, marker in CollectionService:GetTagged(TableLayout.TAG) do
	add(marker)
end

RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function()
	local eye = Workspace.CurrentCamera.CFrame.Position
	local bob = math.sin(os.clock() / Config.BobSeconds * 2 * math.pi) * Config.BobHeight
	for marker, view in views do
		local center = marker.Position + Vector3.yAxis * (Config.Height + bob)
		local mine = turnId ~= nil and sitsAt(marker)
		view.part.CFrame = CFrame.lookAt(center, eye)
		view.part.CanQuery = mine
		for index, cell in view.cells do
			local free = mine and string.sub(view.board, index, index) == EMPTY
			cell.Active = free
			cell.BackgroundTransparency = if free and cell.GuiState ~= Enum.GuiState.Idle then Config.HoverFade else 1
		end
	end
end)
