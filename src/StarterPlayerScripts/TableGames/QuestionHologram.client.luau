local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("TableGames")).Questions
local TableLayout = require(ReplicatedStorage:WaitForChild("TableGames"):WaitForChild("TableLayout"))
local pitGames = script.Parent.Parent:WaitForChild("PitGames")
local GameSounds = require(pitGames:WaitForChild("GameSounds"))

local GAME = "Questions"
local STEP_NAME = "QuestionHolograms"

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TG_Action")
local template = ReplicatedStorage:WaitForChild("TableGameProps"):WaitForChild("QuestionHologram")

local colors = {}
for _, kind in Config.Kinds do
	colors[kind.Key] = kind.Color
end

local views = {}

local function sitsAt(marker: Instance): boolean
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	return seat ~= nil and string.match(seat.Name, "^(.*)_%d+$") == marker.Name
end

local function draw(view)
	local panel = view.panel
	local text = view.marker:GetAttribute("Question")
	local kind = view.marker:GetAttribute("Kind")
	panel.Kinds.Visible = view.choosing
	panel.Asked.Visible = not view.choosing and text ~= nil
	panel.Start.Visible = not view.choosing and text == nil
	if text then
		panel.Asked.Kind.Text = kind
		panel.Asked.Kind.TextColor3 = colors[kind]
		panel.Asked.Words.Text = text
	end
end

local function flip(view, choosing: boolean)
	GameSounds.play("CardDraw", view.part.Position)
	view.choosing = choosing
	view.turned = 0
	view.drawn = false
end

local function open(marker: BasePart)
	local part = template:Clone()
	local gui = part.Front
	local panel = gui.Panel
	local view = { marker = marker, part = part, gui = gui, panel = panel, choosing = false, turned = 1, drawn = true }
	part.Parent = Workspace
	gui.Adornee = part
	gui.Parent = playerGui
	panel.Press.Activated:Connect(function()
		if sitsAt(marker) then
			flip(view, not view.choosing)
		end
	end)
	for _, kind in Config.Kinds do
		local word = panel.Kinds[kind.Key]
		word.Text = kind.Key
		word.TextColor3 = kind.Color
		word.Activated:Connect(function()
			if view.choosing and sitsAt(marker) then
				actionRemote:FireServer("Ask", kind.Key)
				flip(view, false)
			end
		end)
	end
	view.asked = marker:GetAttributeChangedSignal("AskId"):Connect(function()
		if not view.choosing then
			flip(view, false)
		end
	end)
	draw(view)
	views[marker] = view
end

local function close(marker: Instance)
	local view = views[marker]
	if view then
		views[marker] = nil
		view.asked:Disconnect()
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

local watched = {}
local function add(marker: Instance)
	if not watched[marker] then
		watched[marker] = marker:GetAttributeChangedSignal("Game"):Connect(function()
			refresh(marker)
		end)
		refresh(marker)
	end
end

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

local function turn(view, dt: number): number
	view.turned = math.min(view.turned + dt / Config.FlipSeconds, 1)
	if view.turned >= 0.5 and not view.drawn then
		view.drawn = true
		draw(view)
	end
	return if view.turned < 0.5 then view.turned * math.pi else (view.turned - 1) * math.pi
end

RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	local eye = Workspace.CurrentCamera.CFrame.Position
	local bob = math.sin(os.clock() / Config.BobSeconds * 2 * math.pi) * Config.BobHeight
	for marker, view in views do
		local seated = sitsAt(marker)
		if view.choosing and not seated then
			flip(view, false)
		end
		view.panel.Press.Active = seated
		view.panel.Start.Hint.Visible = seated
		view.panel.Asked.Hint.Visible = seated
		view.part.CanQuery = seated
		local center = marker.Position + Vector3.yAxis * (Config.Height + bob)
		view.part.CFrame = CFrame.lookAt(center, eye) * CFrame.Angles(0, turn(view, dt), 0)
	end
end)
