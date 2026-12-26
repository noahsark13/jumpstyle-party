local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Vr"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))

local BIND_NAME = "VrScreen"
local PART_DEPTH = 0.05

type Surface = { gui: SurfaceGui, root: Frame, part: Part }

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local screenGui = playerGui:WaitForChild("VrScreen")
local stripGui = playerGui:WaitForChild("VrStrip")
local toggle = playerGui:WaitForChild("VrControls"):WaitForChild("Toggle")
local Screen, Strip = Config.Screen, Config.Strip

local popups: { [GuiObject]: Frame } = {}
local open = false
local dismissed = false
local popupCount = 0
local screenOffset = CFrame.identity
local stripFacing: Vector3? = nil

local function lists(list: { [string]: { string } }, gui: string, part: string): boolean
	local names = list[gui]
	return names ~= nil and table.find(names, part) ~= nil
end

local function makeSurface(gui: SurfaceGui): Surface
	local part = Instance.new("Part")
	part.Name = gui.Name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = Workspace
	gui.Adornee = part
	return { gui = gui, root = gui:WaitForChild("Root") :: Frame, part = part }
end

local function setCanvas(surface: Surface, canvas: Vector2, height: number)
	surface.gui.CanvasSize = canvas
	surface.root.Size = UDim2.fromOffset(canvas.X, canvas.Y)
	surface.part.Size = Vector3.new(height * canvas.X / canvas.Y, height, PART_DEPTH)
end

local function layerFor(surface: Surface, source: ScreenGui): Frame
	local layer = surface.gui.Templates.Layer:Clone()
	layer.Name = source.Name
	layer.ZIndex = math.max(source.DisplayOrder, 0) + 1
	layer.Visible = source.Enabled
	source:GetPropertyChangedSignal("Enabled"):Connect(function()
		layer.Visible = source.Enabled
	end)
	source.Destroying:Once(function()
		layer:Destroy()
	end)
	layer.Parent = surface.root
	return layer
end

local function adopt(source: Instance, screen: Surface, strip: Surface)
	if not source:IsA("ScreenGui") or Config.LeftOut[source.Name] then
		return
	end
	local onScreen = layerFor(screen, source)
	local onStrip = if Config.StripParts[source.Name] then layerFor(strip, source) else nil

	local function move(child: Instance)
		if not child:IsA("GuiObject") or lists(Config.LeftOutParts, source.Name, child.Name) then
			return
		end
		if onStrip and lists(Config.StripParts, source.Name, child.Name) then
			child.Parent = onStrip
			return
		end
		if lists(Config.Popups, source.Name, child.Name) then
			popups[child] = onScreen
			child.Destroying:Once(function()
				popups[child] = nil
			end)
		end
		child.Parent = onScreen
	end

	source.ChildAdded:Connect(function(child)
		task.defer(move, child)
	end)
	for _, child in source:GetChildren() do
		move(child)
	end
end

local function shownPopups(): number
	local count = 0
	for popup, layer in popups do
		if popup.Visible and layer.Visible then
			count += 1
		end
	end
	return count
end

local function level(direction: Vector3): Vector3
	local flat = direction * Vector3.new(1, 0, 1)
	return if flat.Magnitude > 0.01 then flat.Unit else -Vector3.zAxis
end

local function facingPlayer(head: CFrame, facing: Vector3, distance: number, drop: number, tilt: number): CFrame
	local scale = Workspace.CurrentCamera.HeadScale
	local position = head.Position + (facing * distance - Vector3.yAxis * drop) * scale
	return CFrame.lookAlong(position, -facing) * CFrame.Angles(math.rad(-tilt), 0, 0)
end

local function bringScreen()
	local head = Headset.head()
	local place = facingPlayer(head, level(head.LookVector), Screen.Distance, Screen.Drop, 0)
	screenOffset = Workspace.CurrentCamera.CFrame:ToObjectSpace(place)
end

local function start()
	local screen, strip = makeSurface(screenGui), makeSurface(stripGui)
	local camera = Workspace.CurrentCamera

	local function fit()
		local scale = camera.HeadScale
		setCanvas(screen, Screen.Canvas, Screen.Height * scale)
		setCanvas(strip, Strip.Canvas, Strip.Height * scale)
	end
	camera:GetPropertyChangedSignal("HeadScale"):Connect(fit)
	fit()

	while playerGui:FindFirstChild("IntroGui") or not player:GetAttribute("IntroStarted") do
		task.wait()
	end
	task.wait(Config.OpenAfterSeconds)

	playerGui.ChildAdded:Connect(function(child)
		task.delay(Config.OpenAfterSeconds, adopt, child, screen, strip)
	end)
	for _, child in playerGui:GetChildren() do
		adopt(child, screen, strip)
	end

	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(screenGui) then
			GuiService.SelectedObject = nil
		end
	end)

	local button = toggle.Stick.KeyCode
	for _, binding in playerGui:QueryDescendants("InputBinding") do
		if binding ~= toggle.Stick and binding.KeyCode == button then
			binding.KeyCode = Enum.KeyCode.None
		end
	end

	toggle.Pressed:Connect(function()
		if screen.gui.Enabled then
			open = false
			dismissed = true
		else
			open = true
			dismissed = false
		end
	end)

	open = true
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Last.Value, function(deltaTime: number)
		local count = shownPopups()
		if count > popupCount then
			dismissed = false
		elseif count == 0 and popupCount > 0 then
			open = false
		end
		popupCount = count
		local shown = open or (count > 0 and not dismissed)
		if shown and not screen.gui.Enabled then
			bringScreen()
		end
		screen.gui.Enabled = shown
		screen.part.CanQuery = shown
		stripGui.Enabled = true
		screen.part.CFrame = camera.CFrame * screenOffset

		local head = Headset.head()
		local facing = level(head.LookVector)
		stripFacing = if stripFacing
			then level(stripFacing:Lerp(facing, 1 - math.exp(-deltaTime * Strip.FollowRate)))
			else facing
		strip.part.CFrame = facingPlayer(head, stripFacing, Strip.Distance, Strip.Drop, Strip.TiltDegrees)
	end)
end

Headset.whenOn(start)
