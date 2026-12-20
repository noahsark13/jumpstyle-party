local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("TableGames")).Hologram
local TableLayout = require(ReplicatedStorage:WaitForChild("TableGames"):WaitForChild("TableLayout"))

local RED = Color3.fromRGB(255, 96, 118)
local PALE = Color3.fromRGB(214, 226, 255)
local HAND_OFFSET = CFrame.new(0, 0, -1.2)
local STEP_NAME = "TableHolograms"

local template = ReplicatedStorage:WaitForChild("TableGameProps"):WaitForChild("Hologram")

local folder = Instance.new("Folder")
folder.Name = "TableGameCards"
folder.Parent = Workspace

local views = {}

local function writeFace(card, text: string)
	local rank = string.match(text, "^[%w?]+")
	local suit = string.sub(text, #rank + 1)
	local face = card.Front.FaceUp
	local color = if suit == "♥" or suit == "♦" then RED else PALE
	face.Rank.Text = rank
	face.Rank.TextColor3 = color
	face.Suit.Text = suit
	if suit == "" then
		face.Rank.Position = UDim2.new()
		face.Rank.Size = UDim2.fromScale(1, 1)
	end
	face.Suit.TextColor3 = color
end

local function newCard(face: string?)
	local card = template:Clone()
	card.Front.FaceUp.Visible = face ~= nil
	card.Front.FaceDown.Visible = face == nil
	if face then
		writeFace(card, face)
	end
	card.Parent = folder
	return card
end

local function clear(view)
	for _, flight in view.flights do
		flight.card:Destroy()
	end
	for _, name in { "deck", "shown" } do
		if view[name] then
			view[name]:Destroy()
			view[name] = nil
		end
	end
	view.flights = {}
end

local function showDeck(view, left: number)
	if left == 0 then
		if view.deck then
			view.deck:Destroy()
			view.deck = nil
		end
		return
	end
	view.deck = view.deck or newCard()
	view.deck.Front.FaceDown.Count.Text = tostring(left)
end

local function turnUp(view, card)
	if view.shown then
		view.shown:Destroy()
	end
	view.shown = card
end

local function fly(view, from: string, to: string, face: string?)
	local card = newCard(face)
	if not face then
		card.Front.FaceDown.Count.Text = ""
	end
	table.insert(view.flights, {
		card = card,
		from = from,
		to = to,
		mover = Players:GetPlayerByUserId(view.marker:GetAttribute("Mover") or 0),
		elapsed = 0,
	})
end

local function rewrite(view, face: string)
	if view.shown then
		writeFace(view.shown, face)
	end
	for _, flight in view.flights do
		if flight.to == "pile" then
			writeFace(flight.card, face)
		end
	end
end

local function refresh(view)
	local marker = view.marker
	if not marker:GetAttribute("MoveId") then
		clear(view)
		return
	end
	local face = marker:GetAttribute("Card")
	local move = marker:GetAttribute("Move")
	showDeck(view, marker:GetAttribute("Deck"))
	if move == "Flip" then
		fly(view, "deck", "pile", face)
	elseif not view.shown and #view.flights == 0 then
		turnUp(view, newCard(face))
	elseif move == "Draw" then
		fly(view, "deck", "hand")
	elseif move == "Play" then
		fly(view, "hand", "pile", face)
	elseif move == "Call" then
		rewrite(view, face)
	end
end

local function add(marker: Instance)
	if views[marker] then
		return
	end
	local view = { marker = marker, flights = {} }
	views[marker] = view
	view.connection = marker:GetAttributeChangedSignal("MoveId"):Connect(function()
		refresh(view)
	end)
	refresh(view)
end

local function remove(marker: Instance)
	local view = views[marker]
	if view then
		view.connection:Disconnect()
		clear(view)
		views[marker] = nil
	end
end

CollectionService:GetInstanceAddedSignal(TableLayout.TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(TableLayout.TAG):Connect(remove)
for _, marker in CollectionService:GetTagged(TableLayout.TAG) do
	add(marker)
end

local function handSpot(mover: Player?, middle: CFrame): CFrame
	local root = mover and mover.Character and mover.Character.PrimaryPart
	if not root then
		return middle
	end
	return middle.Rotation + (root.CFrame * HAND_OFFSET).Position
end

local function spot(name: string, flight, middle: CFrame): CFrame
	if name == "hand" then
		return handSpot(flight.mover, middle)
	end
	local side = if name == "deck" then 0.5 else -0.5
	return middle * CFrame.new(side * Config.Spread, 0, 0)
end

local function advance(view, flight, middle: CFrame, dt: number): boolean
	flight.elapsed += dt
	local alpha = math.min(flight.elapsed / Config.FlightSeconds, 1)
	local eased = alpha * alpha * (3 - 2 * alpha)
	local lift = Vector3.yAxis * math.sin(eased * math.pi) * Config.FlightLift
	local from, to = spot(flight.from, flight, middle), spot(flight.to, flight, middle)
	flight.card.CFrame = from:Lerp(to, eased) + lift
	if alpha < 1 then
		return false
	end
	if flight.to == "pile" then
		turnUp(view, flight.card)
	else
		flight.card:Destroy()
	end
	return true
end

RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	local eye = Workspace.CurrentCamera.CFrame.Position
	local bob = math.sin(os.clock() / Config.BobSeconds * 2 * math.pi) * Config.BobHeight
	for _, view in views do
		if not view.deck and not view.shown and #view.flights == 0 then
			continue
		end
		local center = view.marker.Position + Vector3.yAxis * (Config.Height + bob)
		local middle = CFrame.lookAt(center, eye)
		for index = #view.flights, 1, -1 do
			if advance(view, view.flights[index], middle, dt) then
				table.remove(view.flights, index)
			end
		end
		if view.deck then
			view.deck.CFrame = spot("deck", nil, middle)
		end
		if view.shown then
			view.shown.CFrame = spot("pile", nil, middle)
		end
	end
end)
