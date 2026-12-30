local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local DartsView = require(script.Parent.DartsView)
local Hud = require(script.Parent.Hud)
local PongView = require(script.Parent.PongView)
local PoolView = require(script.Parent.PoolView)
local Stand = require(script.Parent.Stand)
local ThrowBody = require(script.Parent.ThrowBody)

local READING = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("HowToPlay")).ReadingAttribute

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local stateRemote = remotes:WaitForChild("PG_State")
local actionRemote = remotes:WaitForChild("PG_Action")
local playRemote = remotes:WaitForChild("PG_Play")

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("PitGamesGui") :: ScreenGui

local function send(kind: string, data: any?)
	actionRemote:FireServer(kind, data)
end

local ctx = { send = send }
ctx.hud = Hud.new(gui, send)

local views = {
	Pool = PoolView.new(ctx),
	Darts = DartsView.new(ctx),
	Pong = PongView.new(ctx),
}

ThrowBody.start()

local current = nil
local cameraTaken = false
local savedFov = nil

local function activeView()
	return current and views[current.game]
end

local function showBoards(view)
	local club = Workspace:FindFirstChild("Club")
	local pit = club and club:FindFirstChild("GamesPit")
	local stations = pit and pit:FindFirstChild("Stations")
	if not stations then
		return
	end
	for _, anchor in stations:GetChildren() do
		local board = anchor:FindFirstChild("Board")
		if board and board:IsA("BillboardGui") then
			board.Enabled = view == nil
		end
	end
end

stateRemote.OnClientEvent:Connect(function(view)
	current = view
	showBoards(view)
	ProximityPromptService.Enabled = view == nil
	ctx.hud:show(view)
	for key, controller in views do
		controller:setView(if view and view.game == key then view else nil)
	end
end)

playRemote.OnClientEvent:Connect(function(payload)
	if payload.kind == "Call" then
		if payload.out or (current and current.model == payload.model) then
			ctx.hud:announce(payload.call, payload.game)
		end
		return
	end
	local controller = type(payload) == "table" and views[payload.game]
	if controller then
		controller:play(payload)
	end
end)

local function setSelfHidden(hidden: boolean)
	local character = player.Character
	if not character then
		return
	end
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

local function releaseCamera()
	Stand.keep(nil)
	if cameraTaken then
		cameraTaken = false
		setSelfHidden(false)
		local camera = Workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Custom
		if savedFov then
			camera.FieldOfView = savedFov
		end
	end
end

RunService:BindToRenderStep("PitGames", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	ctx.hud:tick()
	local controller = activeView()
	if controller then
		controller:frame(dt)
		local cframe, fov, showSelf = controller:camera()
		if cframe then
			local camera = Workspace.CurrentCamera
			if not cameraTaken then
				cameraTaken = true
				savedFov = camera.FieldOfView
			end
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = cframe
			camera.FieldOfView = fov
			setSelfHidden(not showSelf)
			Stand.keep(player.Character and player.Character:FindFirstChildOfClass("Humanoid"))
			return
		end
	end
	releaseCamera()
end)

local function pointerInput(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

UserInputService.InputBegan:Connect(function(input, processed)
	local controller = activeView()
	if not controller then
		return
	end
	local position = Vector2.new(input.Position.X, input.Position.Y)
	if pointerInput(input) and not processed then
		if not player:GetAttribute(READING) then
			controller:input("Press", position)
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.Escape then
		controller:input("Cancel", nil)
		if input.UserInputType == Enum.UserInputType.MouseButton2 and not processed then
			controller:input("LookStart", position)
		end
	end
end)

UserInputService.InputChanged:Connect(function(input, processed)
	local controller = activeView()
	if controller and input.UserInputType == Enum.UserInputType.MouseWheel then
		if not processed then
			controller:input("Zoom", nil, input.Position.Z)
		end
	elseif
		controller
		and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch)
	then
		controller:input("Move", Vector2.new(input.Position.X, input.Position.Y))
	end
end)

UserInputService.InputEnded:Connect(function(input)
	local controller = activeView()
	if controller and pointerInput(input) then
		controller:input("Release", Vector2.new(input.Position.X, input.Position.Y))
	elseif controller and input.UserInputType == Enum.UserInputType.MouseButton2 then
		controller:input("LookEnd", nil)
	end
end)

player:GetAttributeChangedSignal(READING):Connect(function()
	local controller = activeView()
	if controller and player:GetAttribute(READING) then
		controller:input("Pause", nil)
	end
end)

player.CharacterAdded:Connect(function()
	releaseCamera()
end)
