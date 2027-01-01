local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TableLayout = require(ReplicatedStorage:WaitForChild("TableGames"):WaitForChild("TableLayout"))

local WHITE = Color3.new(1, 1, 1)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local stateRemote = remotes:WaitForChild("TG_State")
local actionRemote = remotes:WaitForChild("TG_Action")
local props = ReplicatedStorage:WaitForChild("TableGameProps")

local BoardView = {}

local function sitsAt(marker: Instance): boolean
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	return seat ~= nil and TableLayout.hasSeat(marker, seat)
end

function BoardView.start(kind)
	local config = kind.config
	local template = props:WaitForChild(kind.template)
	local views = {}
	local watched = {}
	local turnId: number? = nil

	local function draw(view)
		local marker = view.marker
		local board = marker:GetAttribute("Board")
		if not board then
			return
		end
		local won = marker:GetAttribute("BoardWon")
		local turn = marker:GetAttribute("BoardTurn")
		local before = view.board
		view.board = board
		view.turn = turn
		view.panel.Line.Text = marker:GetAttribute("BoardLine")
		view.panel.Line.TextColor3 = if turn then config.Colors[turn] else WHITE
		kind.draw(view, before, won and string.split(won, ","))
	end

	local function open(marker: BasePart)
		local part = template:Clone()
		local gui = part.Front
		local view = { marker = marker, part = part, gui = gui, panel = gui.Panel, board = "" }
		part.Parent = Workspace
		gui.Adornee = part
		gui.Parent = playerGui
		kind.build(view, function(choice: number)
			if turnId and sitsAt(marker) then
				actionRemote:FireServer("Choose", turnId, choice)
			end
		end)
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
		local wanted = marker:GetAttribute("Game") == kind.game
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
		turnId = if new and new.game == kind.game and new.active then new.id else nil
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

	RunService:BindToRenderStep(kind.template, Enum.RenderPriority.Camera.Value + 1, function()
		local eye = Workspace.CurrentCamera.CFrame.Position
		local bob = math.sin(os.clock() / config.BobSeconds * 2 * math.pi) * config.BobHeight
		for marker, view in views do
			local center = marker.Position + Vector3.yAxis * (config.Height + bob)
			local mine = turnId ~= nil and sitsAt(marker)
			view.part.CFrame = CFrame.lookAt(center, eye)
			view.part.CanQuery = mine
			kind.step(view, mine)
		end
	end)
end

return BoardView
