local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("TableGames")).Bottle
local SoundConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("GameSounds")).Bottle
local TableLayout = require(ReplicatedStorage:WaitForChild("TableGames"):WaitForChild("TableLayout"))
local pitGames = script.Parent.Parent:WaitForChild("PitGames")
local GameSounds = require(pitGames:WaitForChild("GameSounds"))

local GAME = "Bottle"
local STEP_NAME = "BottleHolograms"
local FULL_TURN = 2 * math.pi
local LYING_DOWN = CFrame.Angles(-math.pi / 2, 0, 0)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TG_Action")
local template = ReplicatedStorage:WaitForChild("TableGameProps"):WaitForChild("BottleHologram")

local views = {}
local watched = {}

local function sitsAt(marker: Instance): boolean
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	return seat ~= nil and string.match(seat.Name, "^(.*)_%d+$") == marker.Name
end

local function startSpin(view)
	local marker = view.marker
	if marker:GetAttribute("SpinId") == 0 then
		return
	end
	local ahead = (marker:GetAttribute("SpinAngle") - view.angle) % FULL_TURN
	view.from = view.angle
	view.travel = ahead + marker:GetAttribute("SpinTurns") * FULL_TURN
	view.spinAt = marker:GetAttribute("SpinAt")
	view.ticks = 0
	view.stopped = Workspace:GetServerTimeNow() - view.spinAt >= Config.SpinSeconds
end

local function open(marker: BasePart)
	local part = template:Clone()
	local gui = part.Label
	local view = {
		marker = marker,
		part = part,
		gui = gui,
		angle = 0,
		from = 0,
		travel = 0,
		spinAt = nil,
		ticks = 0,
		stopped = true,
	}
	part.Parent = Workspace
	gui.Adornee = part
	gui.Parent = playerGui
	gui.Press.Activated:Connect(function()
		if sitsAt(marker) then
			actionRemote:FireServer("Spin")
		end
	end)
	view.spun = marker:GetAttributeChangedSignal("SpinId"):Connect(function()
		if marker:GetAttribute("SpinId") then
			startSpin(view)
		end
	end)
	startSpin(view)
	views[marker] = view
end

local function close(marker: Instance)
	local view = views[marker]
	if view then
		views[marker] = nil
		view.spun:Disconnect()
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

local function sound(view, before: number, done: number, dt: number)
	if view.stopped then
		return
	end
	local ticks = math.floor((view.angle - view.from) / FULL_TURN * SoundConfig.TicksPerTurn)
	if done == 1 then
		view.stopped = true
		GameSounds.play("BottleStop", view.part.Position)
	elseif ticks > view.ticks then
		view.ticks = ticks
		local turnsPerSecond = (view.angle - before) / FULL_TURN / dt
		local strength = math.max(turnsPerSecond / SoundConfig.FullSpeedTurns, SoundConfig.SlowestTick)
		GameSounds.play("BottleTick", view.part.Position, strength)
	end
end

local function advance(view, dt: number): boolean
	if not view.spinAt then
		view.angle += Config.IdleTurnsPerSecond * FULL_TURN * dt
		return false
	end
	local done = math.clamp((Workspace:GetServerTimeNow() - view.spinAt) / Config.SpinSeconds, 0, 1)
	local before = view.angle
	view.angle = view.from + view.travel * (1 - (1 - done) ^ Config.SlowDown)
	sound(view, before, done, dt)
	return done == 1
end

local function draw(view, landed: boolean)
	local seated = sitsAt(view.marker)
	local spinning = view.spinAt ~= nil and not landed
	local gui = view.gui
	gui.Press.Active = seated and not spinning
	gui.Press.Visible = seated
	gui.Hint.Visible = seated and not spinning
	gui.Who.Visible = view.spinAt ~= nil
	if landed then
		gui.Who.Text = view.marker:GetAttribute("SpinPick")
	elseif spinning then
		gui.Who.Text = `{view.marker:GetAttribute("SpinBy")} spun it`
	end
	gui.Who.TextColor3 = if landed then Config.PickedColor else Config.Color
	view.part.Color = if landed then Config.PickedColor else Config.Color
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

RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	local bob = math.sin(os.clock() / Config.BobSeconds * FULL_TURN) * Config.BobHeight
	for marker, view in views do
		local landed = advance(view, dt)
		view.part.CFrame = CFrame.new(marker.Position + Vector3.yAxis * (Config.Height + bob))
			* CFrame.Angles(0, view.angle, 0)
			* LYING_DOWN
		draw(view, landed)
	end
end)
