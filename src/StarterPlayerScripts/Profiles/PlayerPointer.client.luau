local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Profiles")).Pointer

local POINTING = "PointingAt"
local BLOCKER = "BlocksPointer"

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local menu = playerGui:WaitForChild("ProfileMenu") :: ScreenGui
local barHud = playerGui:WaitForChild("BarHud")

local press: { target: Player, at: number, position: Vector2 }? = nil

local highlight = Instance.new("Highlight")
highlight.Name = "PlayerHighlight"
highlight.DepthMode = Enum.HighlightDepthMode.Occluded
highlight.FillTransparency = 1
highlight.OutlineColor = Config.Color
highlight.OutlineTransparency = 0
highlight.Enabled = false
highlight.Parent = playerGui

local function ownerOf(part: Instance): Player?
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		local found = Players:GetPlayerFromCharacter(model)
		if found then
			return found
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

local function playerAt(point: Vector2): Player?
	local ray = Workspace.CurrentCamera:ViewportPointToRay(point.X, point.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignored: { Instance } = { player.Character :: any }
	local reach = Config.Range
		+ (Workspace.CurrentCamera.CFrame.Position - Workspace.CurrentCamera.Focus.Position).Magnitude
	for _ = 1, Config.MaxPierce do
		params.FilterDescendantsInstances = ignored
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * reach, params)
		if not hit then
			return nil
		end
		local owner = ownerOf(hit.Instance)
		if owner then
			return owner
		elseif hit.Instance.Transparency < Config.SeeThrough or hit.Instance:GetAttribute(BLOCKER) then
			return nil
		end
		table.insert(ignored, hit.Instance)
	end
	return nil
end

local function overGui(point: Vector2): boolean
	local inset = GuiService:GetGuiInset()
	for _, object in playerGui:GetGuiObjectsAtPosition(point.X - inset.X, point.Y - inset.Y) do
		if object.Active or object:IsA("GuiButton") then
			return true
		end
	end
	return false
end

local function free(): boolean
	return menu.Enabled
		and menu:GetAttribute("Viewing") == nil
		and not player:GetAttribute("GameView")
		and not player:GetAttribute("PassedOut")
		and not player:GetAttribute("HandsBusy")
		and not barHud:GetAttribute("ClaimsPointer")
end

local function point(target: Player?)
	local character = target and target.Character
	highlight.Adornee = character
	highlight.Enabled = character ~= nil
	local id = if target then target.UserId else nil
	if player:GetAttribute(POINTING) ~= id then
		player:SetAttribute(POINTING, id)
	end
end

RunService:BindToRenderStep("PlayerPointer", Enum.RenderPriority.Camera.Value + 1, function()
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	if touch and press and free() then
		point(press.target)
		return
	elseif touch or UserInputService.PreferredInput == Enum.PreferredInput.Gamepad or not free() then
		point(nil)
		return
	elseif UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
		return
	end
	local mouse = UserInputService:GetMouseLocation()
	point(if overGui(mouse) then nil else playerAt(mouse))
end)

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function placeOf(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
end

UserInputService.InputBegan:Connect(function(input, processed)
	if not isPress(input) or processed or not free() then
		return
	end
	local at = placeOf(input)
	local target = playerAt(at)
	press = if target then { target = target, at = os.clock(), position = at } else nil
	if target and input.UserInputType == Enum.UserInputType.Touch then
		point(target)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	local started = press
	if not started or not isPress(input) then
		return
	end
	local quick = os.clock() - started.at <= Config.ClickSeconds
	local still = (placeOf(input) - started.position).Magnitude <= Config.ClickPixels
	task.defer(function()
		press = nil
		if quick and still and free() and started.target.Parent then
			menu:SetAttribute("Viewing", started.target.UserId)
		end
	end)
end)
