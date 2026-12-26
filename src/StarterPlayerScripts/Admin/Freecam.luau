--!strict
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Freecam"))

local BIND_NAME = "AdminFreecam"
local Keys = Enum.KeyCode
local MOVES: { [Enum.KeyCode]: Vector3 } = {
	[Keys.W] = -Vector3.zAxis,
	[Keys.S] = Vector3.zAxis,
	[Keys.A] = -Vector3.xAxis,
	[Keys.D] = Vector3.xAxis,
	[Keys.E] = Vector3.yAxis,
	[Keys.Q] = -Vector3.yAxis,
}
local HELD = {
	Keys.W,
	Keys.A,
	Keys.S,
	Keys.D,
	Keys.Q,
	Keys.E,
	Keys.Up,
	Keys.Down,
	Keys.Left,
	Keys.Right,
	Keys.Space,
	Keys.LeftShift,
	Keys.LeftControl,
}

local player = Players.LocalPlayer
local Freecam = {}

local flying = false
local speed = Config.Speed
local position = Vector3.zero
local velocity = Vector3.zero
local turn = Vector2.zero
local wantedTurn = Vector2.zero
local scroll: RBXScriptConnection? = nil

local context = Instance.new("InputContext")
context.Name = "FreecamKeys"
context.Priority = Config.Priority
context.Sink = true
context.Enabled = false
for _, key in HELD do
	local action = Instance.new("InputAction")
	action.Name = key.Name
	action.Type = Enum.InputActionType.Bool
	local binding = Instance.new("InputBinding")
	binding.KeyCode = key
	binding.Parent = action
	action.Parent = context
end
context.Parent = player:WaitForChild("PlayerGui")

local function sink(): Enum.ContextActionResult
	return Enum.ContextActionResult.Sink
end

local function push(): Vector3
	local direction = Vector3.zero
	if UserInputService:GetFocusedTextBox() then
		return direction
	end
	for key, way in MOVES do
		if UserInputService:IsKeyDown(key) then
			direction += way
		end
	end
	if direction.Magnitude < 0.01 then
		return Vector3.zero
	end
	local pace = speed
	if UserInputService:IsKeyDown(Keys.LeftShift) then
		pace *= Config.FastTimes
	elseif UserInputService:IsKeyDown(Keys.LeftControl) then
		pace *= Config.SlowTimes
	end
	return direction.Unit * pace
end

local function step(deltaTime: number)
	local typing = UserInputService:GetFocusedTextBox() ~= nil
	UserInputService.MouseBehavior = if typing then Enum.MouseBehavior.Default else Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = typing
	if not typing then
		local moved = UserInputService:GetMouseDelta() * Config.TurnPerPixel
		wantedTurn = Vector2.new(
			math.clamp(wantedTurn.X - moved.Y, -Config.HighestPitch, Config.HighestPitch),
			wantedTurn.Y - moved.X
		)
	end
	turn = turn:Lerp(wantedTurn, 1 - math.exp(-Config.TurnSmoothing * deltaTime))
	local facing = CFrame.fromOrientation(turn.X, turn.Y, 0)
	velocity = velocity:Lerp(facing:VectorToWorldSpace(push()), 1 - math.exp(-Config.MoveSmoothing * deltaTime))
	position += velocity * deltaTime
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = facing + position
	camera.Focus = camera.CFrame
end

function Freecam.isOn(): boolean
	return flying
end

function Freecam.stop()
	if not flying then
		return
	end
	flying = false
	RunService:UnbindFromRenderStep(BIND_NAME)
	context.Enabled = false
	ContextActionService:UnbindAction(BIND_NAME)
	if scroll then
		scroll:Disconnect()
		scroll = nil
	end
	ProximityPromptService.Enabled = true
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
	local camera = Workspace.CurrentCamera
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
	camera.CameraType = Enum.CameraType.Custom
end

function Freecam.start(): string?
	if player:GetAttribute("CameraUp") then
		return "Put your camera down first"
	elseif player:GetAttribute("GameView") then
		return "Leave the game you're playing first"
	end
	flying = true
	local camera = Workspace.CurrentCamera
	local pitch, yaw = camera.CFrame:ToOrientation()
	position = camera.CFrame.Position
	velocity = Vector3.zero
	turn = Vector2.new(pitch, yaw)
	wantedTurn = turn
	speed = Config.Speed
	context.Enabled = true
	ContextActionService:BindActionAtPriority(BIND_NAME, sink, false, Config.Priority, table.unpack(HELD))
	ProximityPromptService.Enabled = false
	scroll = UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel and not UserInputService:GetFocusedTextBox() then
			speed = math.clamp(speed * Config.ScrollStep ^ input.Position.Z, Config.Slowest, Config.Fastest)
		end
	end)
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Last.Value + 1, step)
	return nil
end

for _, name in { "CameraUp", "GameView" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		if player:GetAttribute(name) then
			Freecam.stop()
		end
	end)
end

return Freecam
