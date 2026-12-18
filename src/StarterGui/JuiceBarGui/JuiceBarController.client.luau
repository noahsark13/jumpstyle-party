local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("JuiceBar"))
local LeverConfig = Config.Lever
local BlenderConfig = Config.Blender

local TRACK_HEIGHT = 212
local HANDLE_HALF_HEIGHT = 14
local MAX_FRAME_SECONDS = 0.05
local RESULT_SHOW_SECONDS = 0.35
local MERCY_FLOOR = 0.1
local MERCY_MESSAGE = "Almost there..."
local MERCY_MESSAGE_SECONDS = 2
local TAP_PACE_BASE = 0.5
local TAP_PACE_STEP = 0.06
local TETHER_SWEET = 0.25
local TETHER_FAR = 0.55
local TETHER_X_FALLOFF = 60
local BLEND_RELEASE_MIN_CHARGE = 0.05
local BLEND_FAIL_SECONDS = 0.7
local BLEND_DONE_SECONDS = 0.8
local BLEND_NEXT_ROUND_SECONDS = 0.5
local DRINK_NOTICE_SECONDS = 3

local COLOR = {
	juicerTitle = Color3.fromRGB(255, 200, 60),
	blenderTitle = Color3.fromRGB(80, 160, 255),
	emptySlot = Color3.fromRGB(40, 35, 30),
	unknownFruit = Color3.fromRGB(200, 200, 200),
	handleIdle = Color3.fromRGB(255, 90, 50),
	handleGrabbed = Color3.fromRGB(255, 255, 200),
	handleWinning = Color3.fromRGB(60, 220, 80),
	zoneIdle = Color3.fromRGB(60, 180, 80),
	zoneActive = Color3.fromRGB(60, 255, 100),
	holdText = Color3.fromRGB(80, 255, 120),
	juicedText = Color3.fromRGB(255, 220, 60),
	mercyText = Color3.fromRGB(180, 255, 160),
	beatIdle = Color3.fromRGB(40, 35, 55),
	beatZone = Color3.fromRGB(60, 210, 90),
	chargeLow = Color3.fromRGB(80, 160, 255),
	chargeInZone = Color3.fromRGB(60, 210, 90),
	chargeOver = Color3.fromRGB(255, 80, 60),
	releaseGood = Color3.fromRGB(60, 220, 80),
	failText = Color3.fromRGB(255, 80, 80),
	successText = Color3.fromRGB(80, 220, 120),
}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local startMinigameRemote = remotes:WaitForChild("JB_StartMinigame")
local minigameResultRemote = remotes:WaitForChild("JB_MinigameResult")
local giveDrinkRemote = remotes:WaitForChild("JB_GiveDrink")
local updateStationRemote = remotes:WaitForChild("JB_UpdateStation")

local gui = script.Parent
local hud = gui:WaitForChild("StationHUD")
local hudTitle = hud:WaitForChild("Title")
local hudSub = hud:WaitForChild("Sub")
local slotRow = hud:WaitForChild("SlotRow")
local blendButton = hud:WaitForChild("BlendButton")
local leverPanel = gui:WaitForChild("LeverPanel")
local track = leverPanel:WaitForChild("Track")
local leverHandle = track:WaitForChild("LeverHandle")
local targetZone = track:WaitForChild("TargetZone")
local repLabel = leverPanel:WaitForChild("RepLabel")
local leverResult = leverPanel:WaitForChild("ResultFlash")
local resistFill = leverPanel:WaitForChild("ResistBg"):WaitForChild("ResistFill")
local tapFill = leverPanel:WaitForChild("TapMeterBg"):WaitForChild("TapMeterFill")
local tether = leverPanel:WaitForChild("Tether")
local blendPanel = gui:WaitForChild("BlendPanel")
local blendFill = blendPanel:WaitForChild("BlendProgress"):WaitForChild("Fill")
local blendStatus = blendPanel:WaitForChild("Status")
local blendResult = blendPanel:WaitForChild("ResultFlash")
local drinkNotice = gui:WaitForChild("DrinkNotice")
local minigameControls = gui:WaitForChild("MinigameControls")
local pumpAction = minigameControls:WaitForChild("Pump")
local blendControls = gui:WaitForChild("BlendControls")
local blendAction = blendControls:WaitForChild("Blend")

local beats = {}
for index = 1, 4 do
	beats[index] = blendPanel:FindFirstChild("Beat" .. index, true)
end

local currentStation: string? = nil
local stationState = {}
local minigameActive = false
local noticeToken = 0

local function isPointerPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function isPointerMove(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

local function isTyping(): boolean
	return UserInputService:GetFocusedTextBox() ~= nil
end

local function canBlend(): boolean
	return currentStation == "Blender" and #(stationState.fruits or {}) > 0 and not stationState.minigameActive
end

local function updateHUD()
	hud.Visible = currentStation ~= nil
	blendButton.Visible = canBlend()
	blendControls.Enabled = blendButton.Visible
	if not currentStation then
		return
	end

	local isJuicer = currentStation == "Juicer"
	hudTitle.Text = if isJuicer then "JUICER" else "BLENDER"
	hudTitle.TextColor3 = if isJuicer then COLOR.juicerTitle else COLOR.blenderTitle

	local fruits = stationState.fruits or {}
	if not stationState.glassPlaced then
		hudSub.Text = "Equip glass then press [E] near station"
	elseif #fruits == 0 then
		hudSub.Text = "Equip fruit then press [F] to load"
	elseif isJuicer then
		hudSub.Text =
			string.format("Rep %d/%d — equip fruit, press [F]", stationState.juiceReps, Config.JuicerLoadsRequired)
	else
		hudSub.Text = string.format("%d/%d fruits loaded — press [G] to blend", #fruits, Config.BlenderMaxFruits)
	end

	for index = 1, 3 do
		local slot = slotRow:FindFirstChild("Slot" .. index)
		if slot then
			local fruit = fruits[index] and Config.Fruits[fruits[index]]
			slot.BackgroundColor3 = if fruit
				then fruit.Color
				elseif fruits[index] then COLOR.unknownFruit
				else COLOR.emptySlot
		end
	end
end

local function setMinigameActive(active: boolean)
	minigameActive = active
	minigameControls.Enabled = active
end

local function startLeverMinigame(repsCompleted: number)
	if minigameActive then
		return
	end
	setMinigameActive(true)
	leverPanel.Visible = true

	local leverPos = 0
	local leverVel = 0
	local resistance = LeverConfig.BaseResistance + repsCompleted * LeverConfig.ResistancePerRep
	local maxResistance = LeverConfig.BaseResistance
		+ LeverConfig.ResistancePerRep * (Config.JuicerLoadsRequired - 1)
		+ LeverConfig.WaveAmplitudeMax

	repLabel.Text = string.format("Rep %d / %d", repsCompleted + 1, Config.JuicerLoadsRequired)
	leverResult.Text = ""
	targetZone.Position = UDim2.fromOffset(0, LeverConfig.WinThreshold * TRACK_HEIGHT)
	targetZone.Size = UDim2.new(1, 0, 0, (1 - LeverConfig.WinThreshold) * TRACK_HEIGHT)
	targetZone.BackgroundColor3 = COLOR.zoneIdle
	targetZone.BackgroundTransparency = 0.4

	local isDragging = false
	local pointer = UserInputService:GetMouseLocation()
	local pointerX, pointerY = pointer.X, pointer.Y
	local tapVelocity = 0
	local tapTimes = {}
	local connections = {}

	local trackTop, trackBottom = 0, 0
	local trackReady = false
	task.defer(function()
		trackTop = track.AbsolutePosition.Y
		trackBottom = trackTop + track.AbsoluteSize.Y
		trackReady = true
	end)

	local function pointerToTrack(y: number): number
		if not trackReady or trackBottom - trackTop <= 0 then
			return leverPos
		end
		return math.clamp((y - trackTop) / (trackBottom - trackTop), 0, 1)
	end

	local function finish(success: boolean)
		for _, connection in connections do
			connection:Disconnect()
		end
		tether.Visible = false
		leverPanel.Visible = false
		setMinigameActive(false)
		minigameResultRemote:FireServer("Juicer", success)
	end

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed or not isPointerPress(input) then
				return
			end
			isDragging = true
			pointerX, pointerY = input.Position.X, input.Position.Y
			leverHandle.BackgroundColor3 = COLOR.handleGrabbed
		end)
	)

	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input)
			if isPointerPress(input) then
				isDragging = false
			end
		end)
	)

	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input)
			if isPointerMove(input) then
				pointerX, pointerY = input.Position.X, input.Position.Y
			end
		end)
	)

	table.insert(
		connections,
		pumpAction.Pressed:Connect(function()
			if isTyping() then
				return
			end
			local now = os.clock()
			table.insert(tapTimes, now)
			while #tapTimes > 0 and now - tapTimes[1] > LeverConfig.TapPaceWindowSeconds do
				table.remove(tapTimes, 1)
			end
			local pace = math.clamp(#tapTimes, 1, LeverConfig.TapPaceMax)
			tapVelocity = math.min(
				tapVelocity + LeverConfig.TapImpulse * (TAP_PACE_BASE + pace * TAP_PACE_STEP),
				LeverConfig.TapImpulseMax
			)
		end)
	)

	local elapsed = 0
	local frequency1 = 0.12 + math.random() * 0.1
	local phase1 = math.random() * math.pi * 2
	local frequency2 = 0.3 + math.random() * 0.18
	local phase2 = math.random() * math.pi * 2
	local holdTime = 0
	local mercyShown = false

	table.insert(
		connections,
		RunService.Heartbeat:Connect(function(dt)
			dt = math.min(dt, MAX_FRAME_SECONDS)
			elapsed += dt

			local escalation = math.min(elapsed / LeverConfig.EscalateSeconds, 1)
			local mercy = 1
			if elapsed > LeverConfig.MercyAfterSeconds then
				local fade = math.min((elapsed - LeverConfig.MercyAfterSeconds) / LeverConfig.MercyFadeSeconds, 1)
				mercy = 1 - fade * (1 - MERCY_FLOOR)
				if not mercyShown then
					mercyShown = true
					leverResult.Text = MERCY_MESSAGE
					leverResult.TextColor3 = COLOR.mercyText
					task.delay(MERCY_MESSAGE_SECONDS, function()
						if leverResult.Text == MERCY_MESSAGE then
							leverResult.Text = ""
						end
					end)
				end
			end

			local wave = math.clamp(
				math.sin(elapsed * frequency1 * math.pi * 2 + phase1)
					+ math.sin(elapsed * frequency2 * math.pi * 2 + phase2) * 0.45,
				-1,
				1
			)
			local amplitude = LeverConfig.WaveAmplitudeMin
				+ escalation * (LeverConfig.WaveAmplitudeMax - LeverConfig.WaveAmplitudeMin)
			local wavePush = math.max(0, wave) * amplitude
			local totalResistance = (resistance + wavePush) * mercy

			leverVel -= totalResistance * dt

			if isDragging then
				local diff = pointerToTrack(pointerY) - leverPos
				local distance = math.abs(diff)
				local forceFraction
				if distance <= LeverConfig.PullDeadzone then
					forceFraction = 0
				elseif distance <= LeverConfig.PullSweetSpot then
					forceFraction = (distance - LeverConfig.PullDeadzone)
						/ (LeverConfig.PullSweetSpot - LeverConfig.PullDeadzone)
				else
					forceFraction = 1
						- math.clamp(
							(distance - LeverConfig.PullSweetSpot)
								/ (LeverConfig.PullFarDistance - LeverConfig.PullSweetSpot),
							0,
							1
						)
				end
				leverVel += LeverConfig.PullForce * forceFraction * math.sign(diff) * dt
			end

			if tapVelocity > 0 then
				leverVel += tapVelocity * dt
				tapVelocity = math.max(0, tapVelocity - LeverConfig.TapDecayPerSecond * dt)
			end

			leverVel *= math.max(0, 1 - LeverConfig.Damping * dt)
			leverPos = math.clamp(leverPos + leverVel * dt, 0, 1)
			if (leverPos <= 0 and leverVel < 0) or (leverPos >= 1 and leverVel > 0) then
				leverVel = 0
			end

			leverHandle.Position = UDim2.fromOffset(2, 2 + leverPos * TRACK_HEIGHT)

			if isDragging then
				local anchorX = track.AbsolutePosition.X + track.AbsoluteSize.X * 0.5
				local anchorY = trackTop + leverPos * TRACK_HEIGHT + HANDLE_HALF_HEIGHT
				local dx = pointerX - anchorX
				local dy = pointerY - anchorY
				local length = math.sqrt(dx * dx + dy * dy)
				tether.Position =
					UDim2.fromOffset(anchorX - leverPanel.AbsolutePosition.X, anchorY - leverPanel.AbsolutePosition.Y)
				tether.Size = UDim2.fromOffset(3, length)
				tether.Rotation = math.deg(math.atan2(dx, dy))
				tether.Visible = length > 4

				local distance = math.abs(pointerToTrack(pointerY) - leverPos)
				local strength = if distance <= LeverConfig.PullDeadzone
					then 0
					elseif distance <= TETHER_SWEET then (distance - LeverConfig.PullDeadzone)
						/ (TETHER_SWEET - LeverConfig.PullDeadzone)
					else 1 - math.clamp((distance - TETHER_SWEET) / (TETHER_FAR - TETHER_SWEET), 0, 1)
				strength *= 1 - math.clamp(math.abs(dx) / TETHER_X_FALLOFF, 0, 1)
				tether.BackgroundColor3 =
					Color3.fromRGB(math.floor(255 * (1 - strength)), math.floor(210 * strength), 30)
			else
				tether.Visible = false
			end

			local atBottom = leverPos >= LeverConfig.WinThreshold
			if atBottom then
				holdTime += dt
				leverResult.Text = "HOLD... " .. math.floor(holdTime / LeverConfig.HoldToWinSeconds * 100) .. "%"
				leverResult.TextColor3 = COLOR.holdText
				if holdTime >= LeverConfig.HoldToWinSeconds then
					for _, connection in connections do
						connection:Disconnect()
					end
					leverResult.Text = "JUICED!"
					leverResult.TextColor3 = COLOR.juicedText
					task.wait(RESULT_SHOW_SECONDS)
					finish(true)
					return
				end
			else
				holdTime = 0
				if string.find(leverResult.Text, "HOLD", 1, true) then
					leverResult.Text = ""
				end
			end

			local heat = math.clamp(wavePush / (LeverConfig.WaveAmplitudeMax + 0.01), 0, 1)
			if atBottom then
				leverHandle.BackgroundColor3 = COLOR.handleWinning
			elseif isDragging then
				leverHandle.BackgroundColor3 =
					Color3.fromRGB(255, math.floor(255 - heat * 150), math.floor(200 - heat * 140))
			else
				leverHandle.BackgroundColor3 = COLOR.handleIdle
			end

			targetZone.BackgroundColor3 = if atBottom then COLOR.zoneActive else COLOR.zoneIdle
			targetZone.BackgroundTransparency = if atBottom then 0.15 else 0.45
			resistFill.Size = UDim2.fromScale(math.clamp(totalResistance / maxResistance, 0, 1), 1)
			resistFill.BackgroundColor3 = Color3.fromRGB(255, math.floor(90 - heat * 60), math.floor(40 - heat * 30))
			tapFill.Size = UDim2.fromScale(math.clamp(tapVelocity / LeverConfig.TapImpulseMax, 0, 1), 1)
		end)
	)
end

local function startBlenderMinigame()
	if minigameActive then
		return
	end
	setMinigameActive(true)
	blendPanel.Visible = true

	local zones = BlenderConfig.Zones
	local charge = 0
	local round = 0
	local released = false
	local connection: RBXScriptConnection? = nil

	local function finish(success: boolean)
		blendPanel.Visible = false
		setMinigameActive(false)
		minigameResultRemote:FireServer("Blender", success)
	end

	local function startRound()
		round += 1
		charge = 0
		released = false
		local zone = zones[round]
		blendStatus.Text = string.format("Round %d / %d  —  release in the GREEN zone!", round, #zones)
		for index, beat in beats do
			local fraction = index / 4
			beat.BackgroundColor3 = if fraction >= zone.min and fraction <= zone.max
				then COLOR.beatZone
				else COLOR.beatIdle
		end
		blendFill.Size = UDim2.fromScale(0, 1)
		blendFill.BackgroundColor3 = COLOR.chargeLow
		blendResult.Text = ""
	end

	local tick

	local function finishRound(inZone: boolean)
		if connection then
			connection:Disconnect()
			connection = nil
		end
		if not inZone then
			blendResult.Text = if charge > zones[round].max then "TOO MUCH!" else "TOO WEAK!"
			blendResult.TextColor3 = COLOR.failText
			task.wait(BLEND_FAIL_SECONDS)
			finish(false)
			return
		end
		blendResult.Text = if round >= #zones then "BLENDED!" else "Nice! Keep going!"
		blendResult.TextColor3 = COLOR.successText
		if round >= #zones then
			task.wait(BLEND_DONE_SECONDS)
			finish(true)
		else
			task.wait(BLEND_NEXT_ROUND_SECONDS)
			startRound()
			connection = RunService.Heartbeat:Connect(tick)
		end
	end

	tick = function(dt: number)
		local zone = zones[round]
		if pumpAction:GetState() and not isTyping() then
			charge = math.min(1, charge + BlenderConfig.ChargePerSecond * dt)
		elseif not released and charge > BLEND_RELEASE_MIN_CHARGE then
			released = true
			local inZone = charge >= zone.min and charge <= zone.max
			blendFill.BackgroundColor3 = if inZone then COLOR.releaseGood else COLOR.chargeOver
			finishRound(inZone)
			return
		else
			charge = math.max(0, charge - BlenderConfig.DrainPerSecond * dt)
		end

		blendFill.Size = UDim2.fromScale(charge, 1)
		blendFill.BackgroundColor3 = if charge < zone.min
			then COLOR.chargeLow
			elseif charge <= zone.max then COLOR.chargeInZone
			else COLOR.chargeOver
	end

	startRound()
	connection = RunService.Heartbeat:Connect(tick)
end

blendAction.Pressed:Connect(function()
	if canBlend() and not isTyping() then
		startMinigameRemote:FireServer("Blender")
	end
end)

startMinigameRemote.OnClientEvent:Connect(function(station)
	if station == "Juicer" then
		startLeverMinigame(stationState.juiceReps or 0)
	elseif station == "Blender" then
		startBlenderMinigame()
	end
end)

updateStationRemote.OnClientEvent:Connect(function(station, state)
	currentStation = station
	stationState = state or {}
	updateHUD()
end)

giveDrinkRemote.OnClientEvent:Connect(function(drink)
	noticeToken += 1
	local token = noticeToken
	drinkNotice.BackgroundColor3 = drink.Color
	drinkNotice.Text = "🥤 " .. drink.Name .. " ready!"
	drinkNotice.Visible = true
	task.delay(DRINK_NOTICE_SECONDS, function()
		if noticeToken == token then
			drinkNotice.Visible = false
		end
	end)
end)

updateHUD()
