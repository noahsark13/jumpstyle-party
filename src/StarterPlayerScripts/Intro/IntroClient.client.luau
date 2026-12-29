local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ArrivalBody = require(script.Parent:WaitForChild("ArrivalBody"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Intro"))
local FrontDoors = require(script.Parent:WaitForChild("FrontDoors"))
local GuestHider = require(script.Parent:WaitForChild("GuestHider"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local HudHider = require(script.Parent:WaitForChild("HudHider"))
local IntroSounds = require(script.Parent:WaitForChild("IntroSounds"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))
local StreetLighting = require(script.Parent:WaitForChild("StreetLighting"))
local WalkPath = require(script.Parent:WaitForChild("WalkPath"))

local BIND_NAME = "IntroCamera"
local MUFFLE_ATTRIBUTE = "MusicMuffle"
local MUFFLE_STEP = 0.01
local SEEN_KEY = "IntroSeen2"
local ARRIVED_STUDS = 0.02
local CLUB_PARTS = { FrontLeafA = true, FrontLeafB = true, DoorEdge = true }

local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera
local gui = player:WaitForChild("PlayerGui"):WaitForChild("IntroGui")
local cover = gui:WaitForChild("Cover")
local title = gui:WaitForChild("Title")
local skipButton = gui:WaitForChild("Corner"):WaitForChild("Skip")
local controls = gui:WaitForChild("IntroControls")
local changeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Settings_Change")

player:SetAttribute("IntroStarted", true)

local bobbing = PlayerSettings.get("CameraMovement") and not GuiService.ReducedMotionEnabled
local view = CFrame.lookAt(Config.Walk[1].eye, Config.Walk[1].look)
local facing = view.Rotation
local strode = 0
local footfalls = 0
local skipped = false
local clubReady = false
local bodyHidden = 1
local settled = false

local pace = Config.FirstVisit

local showHud = HudHider.start(gui)
local lighting = StreetLighting.start()
local sounds = IntroSounds.start()

local alwaysFull = Config.AlwaysFullInStudio and RunService:IsStudio()

local function isReturning(): boolean
	return PlayerSettings.get(SEEN_KEY) and not alwaysFull
end

local function setMuffle(amount: number)
	local current = player:GetAttribute(MUFFLE_ATTRIBUTE)
	if amount == 0 or not current or math.abs(current - amount) >= MUFFLE_STEP then
		player:SetAttribute(MUFFLE_ATTRIBUTE, amount)
	end
end

local function fade(instance: Instance, seconds: number, goal: { [string]: any }): Tween
	local tween = TweenService:Create(instance, TweenInfo.new(seconds, Enum.EasingStyle.Sine), goal)
	tween:Play()
	return tween
end

local function waitUntil(seconds: number, ready: () -> boolean): boolean
	local deadline = os.clock() + seconds
	while not ready() do
		if os.clock() > deadline then
			return false
		end
		task.wait()
	end
	return true
end

local function fadeBody(hidden: number)
	local character = player.Character
	if not character then
		return
	end
	for _, instance in character:GetDescendants() do
		if instance:IsA("BasePart") or instance:IsA("Decal") then
			instance.LocalTransparencyModifier = hidden
		end
	end
end

local function hinge(model: Model, degrees: number): (number) -> ()
	local closed = model:GetPivot()
	local last = 0
	return function(open: number)
		if open ~= last then
			last = open
			model:PivotTo(closed * CFrame.Angles(0, math.rad(degrees * open), 0))
		end
	end
end

local function streetArrived(street: Model): boolean
	local parts = 0
	for _, instance in street:GetDescendants() do
		if instance:IsA("BasePart") then
			parts += 1
		end
	end
	return parts >= street:GetAttribute("PartCount")
end

local function throughOwnEyes(): CFrame
	local arrival = ArrivalBody.arrival()
	return CFrame.lookAlong(arrival.Position + Vector3.yAxis * Config.Arrival.SubjectHeight, arrival.LookVector)
end

local function arrivalView(): CFrame
	local arrival = Config.Arrival
	return throughOwnEyes() * CFrame.Angles(math.rad(arrival.PitchDegrees), 0, 0) * CFrame.new(0, 0, arrival.Distance)
end

local function pose(point: WalkPath.Point, speed: number, deltaTime: number)
	local bob = Config.Bob
	strode += speed * deltaTime
	local steps = strode / bob.StrideStuds
	if math.floor(steps) > footfalls then
		footfalls = math.floor(steps)
		sounds.footstep()
	end
	facing = facing:Lerp(CFrame.lookAt(point.eye, point.look).Rotation, 1 - math.exp(-deltaTime / Config.TurnSeconds))
	view = CFrame.new(point.eye) * facing
	if bobbing then
		local strength = math.min(speed / bob.FadeSpeed, 1)
		local side = math.sin(steps * math.pi) * strength
		local lift = math.abs(math.sin(steps * math.pi)) * strength
		view *= CFrame.new(side * bob.Sway, lift * bob.Rise, 0) * CFrame.Angles(0, 0, math.rad(-side * bob.RollDegrees))
	end
end

local function walk(points: { WalkPath.Point }, topSpeed: number, each: (WalkPath.Point, number) -> ())
	local path = WalkPath.new(points)
	local distance, speed = 0, 0
	while not skipped and path.length - distance > ARRIVED_STUDS do
		local deltaTime = RunService.PreRender:Wait()
		local braking = math.sqrt(2 * pace.Acceleration * (path.length - distance))
		speed = math.min(speed + pace.Acceleration * deltaTime, topSpeed, braking)
		distance = math.min(distance + speed * deltaTime, path.length)
		local point = path:at(distance)
		each(point, speed)
		pose(point, speed, deltaTime)
	end
end

local function waitForClub()
	waitUntil(Config.ClubWaitSeconds, function()
		return clubReady
	end)
	ArrivalBody.ready()
end

local function loadClub()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	ContentProvider:PreloadAsync({ Workspace:WaitForChild("Club"):WaitForChild("Entry") })
	clubReady = true
end

local function clearStreet(street: Model)
	local behind = Config.BehindDoors
	for _, child in street:GetChildren() do
		if table.find(behind.Folders, child.Name) then
			for _, part in child:GetChildren() do
				if (part.Position - Config.Threshold).Magnitude > behind.Within then
					part:Destroy()
				end
			end
		elseif not CLUB_PARTS[child.Name] and not table.find(behind.Models, child.Name) then
			child:Destroy()
		end
	end
	FrontDoors.dimWhenClosed(street:WaitForChild("Lights"))
end

local function closeBehind(street: Model)
	local doorway = Config.Threshold
	while (camera.CFrame.Position - doorway).Magnitude < Config.FrontDoors.CloseDistance do
		task.wait()
	end
	local open = if skipped then 0 else 1
	while open > 0 do
		open = math.max(open - RunService.PreRender:Wait() / Config.FrontDoors.CloseSeconds, 0)
		FrontDoors.set(TweenService:GetValue(open, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
	end
	clearStreet(street)
end

local function loadStreet(): Model?
	local street = Workspace:WaitForChild("Club"):WaitForChild("Street", Config.StreetWaitSeconds)
	if not street then
		return nil
	end
	local arrived = waitUntil(Config.StreetWaitSeconds, function()
		return streetArrived(street)
	end)
	if not arrived then
		return nil
	end
	local pending = {}
	for _, instance in street:GetDescendants() do
		if instance:IsA("MeshPart") or instance:IsA("Decal") then
			table.insert(pending, instance)
		end
	end
	table.insert(pending, sounds.folder)
	local waiting = gui:GetAttribute("Progress")
	local loaded = 0
	local finished = false
	task.spawn(function()
		ContentProvider:PreloadAsync(pending, function()
			loaded += 1
			gui:SetAttribute("Progress", math.lerp(waiting, Config.FillBeforeData, math.min(loaded / #pending, 1)))
		end)
		finished = true
	end)
	waitUntil(Config.StreetWaitSeconds, function()
		return finished
	end)
	return street
end

local function offerSkip()
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Gamepad then
		skipButton.Text = "Skip  [A]"
	elseif input == Enum.PreferredInput.KeyboardAndMouse then
		skipButton.Text = "Skip  [Space]"
	end
	controls.Enabled = true
	skipButton.Visible = true
	controls:WaitForChild("Skip").Pressed:Once(function()
		skipped = true
	end)
end

local function reveal()
	fade(cover, pace.CoverFadeSeconds, { BackgroundTransparency = 1 })
	task.delay(pace.TitleLingerSeconds, function()
		fade(title, Config.TitleFadeSeconds, { GroupTransparency = 1 })
	end)
end

local function zoomOut()
	local arrival = Config.Arrival
	local from, to = view, arrivalView()
	local elapsed = 0
	while elapsed < pace.ZoomOutSeconds and not skipped do
		elapsed = math.min(elapsed + RunService.PreRender:Wait(), pace.ZoomOutSeconds)
		local along =
			TweenService:GetValue(elapsed / pace.ZoomOutSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		view = from:Lerp(to, along)
		local distance = (view.Position - from.Position).Magnitude
		bodyHidden = 1 - math.clamp(math.map(distance, arrival.HiddenWithin, arrival.SolidFrom, 0, 1), 0, 1)
	end
end

local function openAndEnter()
	local doors = Config.FrontDoors
	local last = Config.Walk[#Config.Walk]
	task.wait(pace.DoorPauseSeconds)
	if skipped then
		return
	end
	sounds.play("FrontDoors")
	ArrivalBody.enter()
	local elapsed = 0
	local opening = RunService.PreRender:Connect(function(deltaTime: number)
		elapsed = math.min(elapsed + deltaTime, pace.DoorOpenSeconds)
		local open =
			TweenService:GetValue(elapsed / pace.DoorOpenSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		FrontDoors.set(open)
		setMuffle(last.muffle * (1 - open))
	end)
	while elapsed < pace.DoorOpenSeconds * doors.EnterAt and not skipped do
		task.wait()
	end
	local eyes = throughOwnEyes()
	local ahead = eyes.Position + eyes.LookVector * Config.Arrival.LookAhead
	walk(
		{
			last,
			{ eye = Config.Threshold, look = ahead, outdoors = 0, muffle = 0, gate = 1 },
			{ eye = eyes.Position, look = ahead, outdoors = 0, muffle = 0, gate = 1 },
		},
		pace.EnterSpeed,
		function(point, speed)
			ArrivalBody.follow(point.eye, speed)
		end
	)
	ArrivalBody.settle()
	while elapsed < pace.DoorOpenSeconds and not skipped do
		task.wait()
	end
	opening:Disconnect()
	if skipped then
		return
	end
	task.wait(pace.SettleSeconds)
	zoomOut()
end

local function play(street: Model)
	local walkPoints = Config.Walk
	local last = walkPoints[#walkPoints]
	local seen = isReturning()
	local setStreetDoor = hinge(street:WaitForChild("StreetDoor") :: Model, Config.StreetDoor.OpenDegrees)

	local start = if seen then last else walkPoints[1]
	facing = CFrame.lookAt(start.eye, start.look).Rotation
	view = CFrame.new(start.eye) * facing
	lighting.apply(start.outdoors)
	setMuffle(start.muffle)
	sounds.street(start.outdoors)
	reveal()
	offerSkip()

	if not seen then
		local doorHeard = false
		walk(walkPoints, Config.WalkSpeed, function(point)
			lighting.apply(point.outdoors)
			sounds.street(point.outdoors)
			setMuffle(point.muffle)
			setStreetDoor(point.gate)
			if point.gate > 0 and not doorHeard then
				doorHeard = true
				sounds.play("StreetDoor")
			end
		end)
	end
	if not skipped then
		waitForClub()
		openAndEnter()
	end
end

local function finish(street: Model?)
	controls.Enabled = false
	skipButton.Visible = false
	if skipped then
		fade(cover, Config.SkipFadeSeconds, { BackgroundTransparency = 0 }).Completed:Wait()
		title.Visible = false
	end
	waitForClub()
	ArrivalBody.finish(StarterPlayer.CharacterWalkSpeed)
	if skipped then
		FrontDoors.set(0)
	end
	lighting.stop()
	setMuffle(0)
	RunService:UnbindFromRenderStep(BIND_NAME)
	fadeBody(0)
	camera.CFrame = arrivalView()
	camera.CameraType = Enum.CameraType.Custom
	GuestHider.stop()
	FrontDoors.welcomeGuests()
	showHud()
	fade(cover, Config.SkipFadeSeconds, { BackgroundTransparency = 1 }).Completed:Wait()
	gui:Destroy()
	sounds.stop()
	if not alwaysFull and not PlayerSettings.get(SEEN_KEY) then
		PlayerSettings.set(SEEN_KEY, true)
		changeRemote:FireServer(SEEN_KEY, true)
	end
	if street then
		closeBehind(street)
	end
end

RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Last.Value, function()
	GuestHider.update()
	if Headset.on() then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = Config.FieldOfView
	camera.CFrame = view
	camera.Focus = view
	fadeBody(bodyHidden)
end)

Headset.whenOn(function()
	if gui.Parent then
		skipped = true
		camera.CameraType = Enum.CameraType.Custom
	end
end)

task.spawn(loadClub)
task.spawn(function()
	waitUntil(Config.DataWaitSeconds, function()
		return player:GetAttribute("SettingsLoaded") == true
	end)
	if isReturning() then
		pace = Config.Returning
	end
	gui:SetAttribute("FillSeconds", pace.FillSeconds)
	settled = true
end)

local street = loadStreet()
local dataLoaded = waitUntil(Config.DataWaitSeconds, function()
	return settled and player:GetAttribute("DataLoaded") == true
end)
if not dataLoaded then
	warn("[Intro] The saved data never arrived, going in without it")
end
gui:SetAttribute("Progress", 1)
waitUntil(Config.WarningWaitSeconds, function()
	return gui:GetAttribute("Warned") == true
end)
waitUntil(Config.FillWaitSeconds, function()
	return gui:GetAttribute("Filled") == true
end)
task.wait(pace.TitleHoldSeconds)

if street then
	FrontDoors.bind(street)
	local ok, err = true, nil
	if not skipped then
		ok, err = pcall(play, street)
	end
	if not ok then
		warn(`[Intro] Stopped early: {err}`)
		skipped = true
	end
else
	warn("[Intro] The street never arrived, going straight in")
	skipped = true
end
finish(street)
