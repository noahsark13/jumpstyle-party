local CaptureService = game:GetService("CaptureService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))
local FilmLook = require(script.Parent.FilmLook)
local FlashLight = require(script.Parent.FlashLight)
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local HudHider = require(script.Parent.Parent:WaitForChild("Intro"):WaitForChild("HudHider"))
local LookPicker = require(script.Parent.LookPicker)
local PhotoAlbum = require(script.Parent.PhotoAlbum)
local PhotoLooks = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PhotoLooks"))
local PhotoPaper = require(script.Parent.PhotoPaper)
local PhotoPoses = require(script.Parent.PhotoPoses)

local BIND_NAME = "PhotoCamera"
local ARM_SECONDS = 0.2
local FLASH_FRAMES = 3
local KEYBOARD_KEYS = { Flip = "V", Album = "K", FilmBack = "Q", FilmNext = "E" }
local PAD_KEYS = { Flip = "Y", Album = "X", FilmBack = "L1", FilmNext = "R1" }

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("PhotoGui")
local finder = gui:WaitForChild("Finder")
local square = finder:WaitForChild("Square")
local buttons = finder:WaitForChild("Buttons")
local keys = finder:WaitForChild("Keys")
local flash = gui:WaitForChild("Flash")
local controls = gui:WaitForChild("PhotoControls")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local actionRemote = remotes:WaitForChild("Photo_Action")
local eventRemote = remotes:WaitForChild("Photo_Event")

local mode: string? = nil
local showHud: (() -> ())? = nil
local tilt = 0
local readyAt = 0
local latest = nil
local bodyDistance = 0
local returning = false
local baseView = 0
local zoom = 1
local shownZoom = 1
local pinchedFrom = nil
local held: Tool? = nil
local shooting = false

local function humanoidOf(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function fitSquare()
	local size = gui.AbsoluteSize
	local side = math.min(size.X, size.Y)
	square.Size = UDim2.fromOffset(side, side)
	local across = math.max((size.X - side) / 2, 0)
	local down = math.max((size.Y - side) / 2, 0)
	finder.Left.Size = UDim2.new(0, across, 1, 0)
	finder.Right.Size = UDim2.new(0, across, 1, 0)
	finder.Top.Size = UDim2.new(1, 0, 0, down)
	finder.Bottom.Size = UDim2.new(1, 0, 0, down)
end

local function stepSelfie()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = PhotoPoses.selfie(root, Config.Pose.selfieView, tilt)
	camera.Focus = root.CFrame
	for _, part in character:QueryDescendants("BasePart") do
		part.LocalTransparencyModifier = 0
	end
end

local function isPermanent(): boolean
	return held ~= nil and held:GetAttribute("Look") == nil
end

local function lookId(): string
	return held and held:GetAttribute("Look") or LookPicker.current()
end

local function showLook()
	if not shooting then
		FilmLook.show(if mode then lookId() else nil)
	end
end

local function changeLook(by: number)
	if mode and isPermanent() and not shooting then
		LookPicker.step(by)
	end
end

local function drawMode()
	local words = { if mode == "Selfie" then "SELFIE" else "PHOTO" }
	if zoom > 1 then
		table.insert(words, string.format("%.1fx", zoom))
	end
	local shots = held and held:GetAttribute("Shots")
	if held and not isPermanent() then
		table.insert(words, string.upper(PhotoLooks.Looks[lookId()].Name))
	end
	if shots then
		table.insert(words, `{shots} LEFT`)
	end
	finder.Mode.Text = table.concat(words, "    ")
end

local function setZoom(wanted: number)
	if mode then
		zoom = math.clamp(wanted, 1, if mode == "Selfie" then Config.Zoom.selfie else Config.Zoom.eye)
		drawMode()
	end
end

local function step(dt: number)
	if mode == "Selfie" then
		stepSelfie()
	end
	shownZoom += (zoom - shownZoom) * (1 - math.exp(-dt * Config.Zoom.follow))
	local wide = if mode == "Selfie" then Config.Selfie.fieldOfView else baseView
	local half = math.tan(math.rad(wide / 2)) / shownZoom
	Workspace.CurrentCamera.FieldOfView = math.deg(2 * math.atan(half))
	UserInputService.MouseDeltaSensitivity = 1 / shownZoom
end

local function turn(delta: Vector2)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if mode == "Selfie" and root then
		root.CFrame *= CFrame.Angles(0, -delta.X * Config.Selfie.turnSpeed, 0)
		tilt = math.clamp(tilt - delta.Y * Config.Selfie.tiltSpeed, Config.Selfie.least, Config.Selfie.most)
	end
end

local function leaveSelfie()
	local humanoid = humanoidOf()
	if humanoid then
		humanoid.AutoRotate = true
	end
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
end

local function distanceOut(): number
	local camera = Workspace.CurrentCamera
	return (camera.CFrame.Position - camera.Focus.Position).Magnitude
end

local function backToThirdPerson()
	player.CameraMode = Enum.CameraMode.Classic
	if returning then
		return
	end
	returning = true
	local least = player.CameraMinZoomDistance
	local away = math.min(bodyDistance, player.CameraMaxZoomDistance)
	player.CameraMinZoomDistance = math.max(away, least)
	local giveUpAt = os.clock() + Config.Lower.mostSeconds
	repeat
		RunService.RenderStepped:Wait()
	until mode or distanceOut() >= away * Config.Lower.nearlyOut or os.clock() > giveUpAt
	player.CameraMinZoomDistance = least
	returning = false
	if not mode then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
end

local function drawKeys()
	local pad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local shown = if pad then PAD_KEYS else KEYBOARD_KEYS
	buttons.Visible = touch
	keys.Visible = not touch
	keys.Flip.Key.Text = shown.Flip
	keys.Album.Key.Text = shown.Album
	keys.Film.Key.Text = shown.FilmBack
	keys.Film.Key2.Text = shown.FilmNext
	keys.Film.Visible = isPermanent()
	keys.Lower.Key.Visible = pad
	keys.Lower.Mouse.Visible = not pad
end

local function setMode(wanted: string?)
	local before = mode
	if before == wanted then
		return
	end
	mode = wanted
	player:SetAttribute("CameraUp", wanted)
	actionRemote:FireServer("Aim", wanted)
	if not before then
		local camera = Workspace.CurrentCamera
		baseView = camera.FieldOfView
		if not returning then
			bodyDistance = math.max(distanceOut(), Config.Lower.leastDistance)
		end
		showHud = HudHider.start(gui)
		readyAt = os.clock() + ARM_SECONDS
		fitSquare()
		UserInputService.MouseIconEnabled = false
		RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Last.Value, step)
	end
	zoom = 1
	shownZoom = 1
	pinchedFrom = nil
	if before == "Selfie" then
		leaveSelfie()
	end
	if wanted == "Eye" then
		Workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		player.CameraMode = Enum.CameraMode.LockFirstPerson
	elseif wanted == "Selfie" then
		player.CameraMode = Enum.CameraMode.Classic
		tilt = 0
		local humanoid = humanoidOf()
		if humanoid then
			humanoid.AutoRotate = false
		end
	end
	finder.Visible = wanted ~= nil
	controls.Enabled = wanted ~= nil
	LookPicker.setVisible(isPermanent())
	drawMode()
	drawKeys()
	showLook()
	if not wanted then
		RunService:UnbindFromRenderStep(BIND_NAME)
		Workspace.CurrentCamera.FieldOfView = baseView
		UserInputService.MouseDeltaSensitivity = 1
		UserInputService.MouseIconEnabled = true
		if showHud then
			showHud()
			showHud = nil
		end
		backToThirdPerson()
	end
end

local function shoot()
	if not mode or os.clock() < readyAt or (held and held:GetAttribute("Shots") == 0) then
		return
	end
	readyAt = os.clock() + Config.ShotSeconds
	local camera = Workspace.CurrentCamera
	local at = camera.CFrame
	local selfie = mode == "Selfie"
	local shot = { capture = nil }
	latest = shot
	shooting = true
	FlashLight.fire(at, if selfie then Config.Flash.selfieBrightness else Config.Flash.brightness)
	for _ = 1, FLASH_FRAMES do
		RunService.RenderStepped:Wait()
	end
	local ok, problem = pcall(function()
		CaptureService:TakeScreenshotCaptureAsync(function(result, capture)
			if result == Enum.ScreenshotCaptureResult.Success then
				shot.capture = capture
			end
		end, { UICaptureMode = Enum.UICaptureMode.None })
	end)
	if not ok then
		warn(`[Photos] Screenshot failed: {problem}`)
	end
	actionRemote:FireServer("Shoot")
	task.wait(Config.Flash.seconds)
	shooting = false
	showLook()
	flash.BackgroundTransparency = 0
	TweenService:Create(flash, TweenInfo.new(Config.Flash.fadeSeconds), { BackgroundTransparency = 1 }):Play()
end

local function lower()
	setMode(nil)
end

local function openAlbum()
	if mode then
		task.spawn(lower)
		task.defer(PhotoAlbum.open, false)
	end
end

local function flip()
	if mode then
		setMode(if mode == "Eye" then "Selfie" else "Eye")
	end
end

controls:WaitForChild("Shoot").Pressed:Connect(shoot)
controls:WaitForChild("Flip").Pressed:Connect(flip)
controls:WaitForChild("Lower").Pressed:Connect(lower)
controls:WaitForChild("Album").Pressed:Connect(openAlbum)
controls:WaitForChild("LookBack").Pressed:Connect(function()
	changeLook(-1)
end)
controls:WaitForChild("LookNext").Pressed:Connect(function()
	changeLook(1)
end)

local function watchTool(tool: Instance)
	if not tool:IsA("Tool") or tool:GetAttribute("PhotoItem") ~= "Camera" then
		return
	end
	held = tool
	local shots = tool:GetAttributeChangedSignal("Shots"):Connect(drawMode)
	local activated = tool.Activated:Connect(function()
		if
			not mode
			and not Headset.on()
			and not player:GetAttribute("PhotoHover")
			and not player:GetAttribute("GameView")
			and not player:GetAttribute("Down")
		then
			setMode("Eye")
		end
	end)
	tool.AncestryChanged:Once(function()
		activated:Disconnect()
		shots:Disconnect()
		lower()
	end)
end

local function watch(character: Model)
	lower()
	character.ChildAdded:Connect(watchTool)
	for _, child in character:GetChildren() do
		watchTool(child)
	end
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.Died:Once(lower)
end

UserInputService.InputChanged:Connect(function(input, processed)
	local mouse = input.UserInputType == Enum.UserInputType.MouseMovement
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		setZoom(zoom * Config.Zoom.step ^ input.Position.Z)
	elseif mouse or (input.UserInputType == Enum.UserInputType.Touch and not processed and not pinchedFrom) then
		turn(Vector2.new(input.Delta.X, input.Delta.Y))
	end
end)

UserInputService.TouchPinch:Connect(function(_, scale, _, state)
	if not mode or state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		pinchedFrom = nil
		return
	end
	pinchedFrom = pinchedFrom or zoom
	setZoom(pinchedFrom * scale)
end)

controls:WaitForChild("ZoomIn").Pressed:Connect(function()
	setZoom(zoom * Config.Zoom.step ^ 2)
end)
controls:WaitForChild("ZoomOut").Pressed:Connect(function()
	setZoom(zoom / Config.Zoom.step ^ 2)
end)

for _, name in { "GameView", "Down" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		if player:GetAttribute(name) then
			lower()
		end
	end)
end

eventRemote.OnClientEvent:Connect(function(packet)
	if packet.kind == "Shot" and packet.userId == player.UserId and latest then
		PhotoPaper.remember(packet.id, latest)
		latest = nil
	end
end)

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitSquare)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(drawKeys)
LookPicker.start(showLook)
LookPicker.setVisible(false)
drawKeys()
fitSquare()
finder.Visible = false
controls.Enabled = false
player.CharacterAdded:Connect(watch)
if player.Character then
	watch(player.Character)
end
