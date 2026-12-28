local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("TipJar"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local Placement = require(ReplicatedStorage:WaitForChild("Bar"):WaitForChild("Placement"))

local RAY_LENGTH = 80
local GHOST_TRANSPARENCY = 0.45
local GHOST_OK = Color3.fromRGB(225, 235, 240)
local GHOST_BAD = Color3.fromRGB(200, 60, 60)

local player = Players.LocalPlayer
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TipJar_Action")
local template = ReplicatedStorage:WaitForChild("PartyProps"):WaitForChild("TipJar") :: Model

local ghost: Model? = nil
local shownClear: boolean? = nil

local function makeGhost(): Model
	local model = template:Clone()
	for _, child in model:GetDescendants() do
		if child:IsA("BasePart") then
			child.Material = Enum.Material.SmoothPlastic
			child.Transparency = GHOST_TRANSPARENCY
			child.CanQuery = false
		else
			child:Destroy()
		end
	end
	return model
end

local function heldJar(): Tool?
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	return if tool and tool:GetAttribute("TipJar") then tool else nil
end

local function aim(): Ray
	if Headset.on() then
		return Headset.pointer()
	end
	local camera = Workspace.CurrentCamera
	local point = if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		then camera.ViewportSize / 2
		else UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(point.X, point.Y)
end

local function findSpot(): (Vector3?, boolean)
	local character = player.Character
	local root = character and character.PrimaryPart
	local feet = root and Placement.feet(character)
	if not root or not feet then
		return nil, false
	end
	local ray = aim()
	local hit = Placement.cast(ray.Origin, ray.Direction * RAY_LENGTH)
	if not hit or not Placement.isSurface(hit, feet) or (hit.Position - root.Position).Magnitude > Config.Reach then
		return nil, false
	end
	local spot = Placement.centered(hit.Position, Config.Radius)
	return spot, Placement.isFree(spot, Config.Radius, Placement.obstacles())
end

local function hideGhost()
	if ghost then
		ghost.Parent = nil
	end
end

local function drawGhost(spot: Vector3, isClear: boolean)
	local model = ghost or makeGhost()
	ghost = model
	if shownClear ~= isClear then
		shownClear = isClear
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Color = if isClear then GHOST_OK else GHOST_BAD
			end
		end
	end
	local toward = (player.Character.PrimaryPart.Position - spot) * Vector3.new(1, 0, 1)
	model:PivotTo(if toward.Magnitude > 0.1 then CFrame.lookAlong(spot, toward.Unit) else CFrame.new(spot))
	model.Parent = Workspace.CurrentCamera
end

local function setDown()
	local ray = aim()
	local hit = Placement.cast(ray.Origin, ray.Direction * RAY_LENGTH)
	if hit then
		actionRemote:FireServer("SetDown", hit.Position)
	end
end

local function watch(character: Model)
	local function onTool(tool: Instance)
		if tool:IsA("Tool") and tool:GetAttribute("TipJar") and not tool:GetAttribute("Watched") then
			tool:SetAttribute("Watched", true)
			tool.Activated:Connect(setDown)
		end
	end
	character.ChildAdded:Connect(onTool)
	for _, child in character:GetChildren() do
		onTool(child)
	end
end

player.CharacterAdded:Connect(watch)
if player.Character then
	watch(player.Character)
end
RunService.RenderStepped:Connect(function()
	local isTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local spot, isClear = nil, false
	if heldJar() and not isTouch then
		spot, isClear = findSpot()
	end
	if spot then
		drawGhost(spot, isClear)
	else
		hideGhost()
	end
end)
