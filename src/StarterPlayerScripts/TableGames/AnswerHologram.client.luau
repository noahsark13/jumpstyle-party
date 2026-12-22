local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("TableGames")).Answers
local TableLayout = require(ReplicatedStorage:WaitForChild("TableGames"):WaitForChild("TableLayout"))

local GAME = "Answers"
local SEPARATOR = "\n"
local STEP_NAME = "AnswerHolograms"

local props = ReplicatedStorage:WaitForChild("TableGameProps")
local template = props:WaitForChild("AnswerHologram")
local cardTemplate = props:WaitForChild("AnswerCard")
local backTemplate = props:WaitForChild("CardBack")

local views = {}

local function clearCards(view)
	for _, card in view.cards do
		card:Destroy()
	end
	table.clear(view.cards)
end

local function addCard(view, index: number, text: string?, winner: number?)
	local card = cardTemplate:Clone()
	card.LayoutOrder = index
	card.Words.Visible = text ~= nil
	card.Words.Text = text or ""
	card.Edge.Visible = text ~= nil
	if not text then
		backTemplate:Clone().Parent = card
	elseif winner == index then
		card.Edge.UIStroke.Color = Config.WinnerColor
		card.Words.TextColor3 = Config.WinnerColor
	elseif winner then
		card.GroupTransparency = Config.LoserFade
	end
	card.Parent = view.part.Front.Answers
	table.insert(view.cards, card)
end

local function draw(view)
	local marker = view.marker
	local panel = view.part.Front.Panel
	panel.Words.Text = marker:GetAttribute("Prompt")
	panel.Line.Text = marker:GetAttribute("Line")
	clearCards(view)
	local answers = marker:GetAttribute("Answers")
	if answers then
		for index, text in string.split(answers, SEPARATOR) do
			addCard(view, index, text, marker:GetAttribute("Winner"))
		end
	else
		for index = 1, marker:GetAttribute("Played") do
			addCard(view, index)
		end
	end
end

local function refresh(marker: BasePart)
	local view = views[marker]
	if marker:GetAttribute("Game") ~= GAME or not marker:GetAttribute("RoundId") then
		if view then
			view.part:Destroy()
			views[marker] = nil
		end
		return
	end
	if not view then
		view = { marker = marker, part = template:Clone(), cards = {} }
		view.part.Parent = Workspace
		views[marker] = view
	end
	draw(view)
end

local watched = {}

local function add(marker: Instance)
	if watched[marker] then
		return
	end
	watched[marker] = marker:GetAttributeChangedSignal("RoundId"):Connect(function()
		refresh(marker :: BasePart)
	end)
	refresh(marker :: BasePart)
end

local function remove(marker: Instance)
	if watched[marker] then
		watched[marker]:Disconnect()
		watched[marker] = nil
	end
	if views[marker] then
		views[marker].part:Destroy()
		views[marker] = nil
	end
end

CollectionService:GetInstanceAddedSignal(TableLayout.TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(TableLayout.TAG):Connect(remove)
for _, marker in CollectionService:GetTagged(TableLayout.TAG) do
	add(marker)
end

RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function()
	local eye = Workspace.CurrentCamera.CFrame.Position
	local bob = math.sin(os.clock() / Config.BobSeconds * 2 * math.pi) * Config.BobHeight
	for marker, view in views do
		view.part.CFrame = CFrame.lookAt(marker.Position + Vector3.yAxis * (Config.Height + bob), eye)
	end
end)
