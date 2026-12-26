local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Boards = require(ReplicatedStorage.PitGames.Boards)
local Config = require(ReplicatedStorage.Config.PitGames)
local GameSounds = require(script.Parent.GameSounds)
local Pointer = require(script.Parent.Pointer)
local PongSim = require(ReplicatedStorage.PitGames.PongSim)
local SoundConfig = require(ReplicatedStorage.Config.GameSounds).Pong
local Stand = require(script.Parent.Stand)
local ThrowBody = require(script.Parent.ThrowBody)
local Tipsy = require(script.Parent.Tipsy)

local barScripts = script.Parent.Parent:WaitForChild("Bar")
local ArmReach = require(barScripts:WaitForChild("ArmReach"))
local ItemPoses = require(barScripts:WaitForChild("ItemPoses"))

local G = Config.Pong

local LETTERS = { [1] = "V", [-1] = "B" }

local CONTACTS = {
	Table = { sound = "PongTable", full = SoundConfig.TableSpeed },
	Rim = { sound = "CupRim", full = SoundConfig.RimSpeed },
	Side = { sound = "CupRim", full = SoundConfig.CupSpeed },
	Floor = { sound = "PongFloor" },
}

local PongView = {}
PongView.__index = PongView

function PongView.new(ctx)
	return setmetatable({
		ctx = ctx,
		view = nil,
		model = nil,
		pointer = nil,
		meterSince = nil,
		tipsy = Tipsy.new(),
		thrown = false,
		touching = false,
		marker = nil,
		dots = {},
		walked = nil,
		yaw = 0,
		pitch = G.Watch.Pitch,
		distance = G.Watch.Distance,
		dragFrom = nil,
		seat = nil,
		seatFov = G.CameraFov,
		seatAt = 0,
		blur = Lighting:WaitForChild("PongBlur") :: BlurEffect,
	}, PongView)
end

local function pit(): Instance?
	local club = Workspace:FindFirstChild("Club")
	return club and club:FindFirstChild("GamesPit")
end

function PongView:hideAim()
	if self.marker then
		self.marker.CFrame = CFrame.new(0, -500, 0)
	end
	for _, dot in self.dots do
		dot.CFrame = CFrame.new(0, -500, 0)
	end
end

function PongView:stopMeter()
	self.meterSince = nil
	self.touching = false
	self.ctx.hud:setPower(nil)
end

function PongView:standSpot(): Vector3
	local view = self.view
	return (self.model:GetPivot() * CFrame.new(view.side * G.StandX, 0, view.stand)).Position
end

function PongView:walk()
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not root then
		return
	end
	local here = self.model:GetPivot():PointToObjectSpace(root.Position)
	Stand.go(humanoid, self:standSpot(), here.X * self.view.side < G.HalfLength)
end

function PongView:face(dt: number)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not root then
		return
	end
	local spot = self:standSpot()
	local stand = Vector3.new(spot.X, root.Position.Y, spot.Z)
	if (stand - root.Position).Magnitude < G.FaceWithin then
		local toward = stand - self.model:GetPivot().RightVector * self.view.side
		ThrowBody.turnTo(root, stand, toward, dt, G.FaceFollow)
	else
		Stand.finish(humanoid, stand, G.WalkSeconds)
	end
end

function PongView:setView(view)
	self.view = view
	local place = pit()
	self.model = if view and place then place:FindFirstChild(view.model) else nil
	self.thrown = false
	if not view or not view.active then
		self:stopMeter()
		self:hideAim()
	end
	if not view then
		self.blur.Size = 0
		self.blur.Enabled = false
		self.tipsy = Tipsy.new()
		Pointer.hideCursor(false)
		self.walked = nil
		self.seat = nil
		self.dragFrom = nil
		self.yaw = 0
		self.pitch = G.Watch.Pitch
		self.distance = G.Watch.Distance
	end
	local side = view and view.side
	local key = view and side and `{view.model}/{side}/{view.stand}`
	if key and key ~= self.walked and self.model then
		self.walked = key
		self:walk()
	end
end

function PongView:throwing(): boolean
	return self.model ~= nil and self.model:GetAttribute("Thrower") == Players.LocalPlayer.UserId
end

function PongView:watching(): boolean
	return self.view ~= nil and self.view.side ~= nil and not self:throwing()
end

function PongView:watchCamera(pivot: CFrame, side: number): CFrame
	local focus = pivot * Vector3.new(0, G.TableHeight + G.Watch.LookUp, 0)
	local yaw, pitch = math.rad(self.yaw), math.rad(self.pitch)
	local flat = math.cos(pitch)
	local out =
		pivot:VectorToWorldSpace(Vector3.new(side * math.cos(yaw) * flat, math.sin(pitch), side * math.sin(yaw) * flat))
	local ignored = { pit(), Workspace.CurrentCamera }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignored, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(focus, out * (self.distance + G.Watch.WallGap), params)
	local distance = if hit then math.max(hit.Distance - G.Watch.WallGap, G.Watch.WallGap) else self.distance
	return CFrame.lookAt(focus + out * distance, focus)
end

function PongView:look(kind: string, position: Vector2?, wheel: number?)
	local W = G.Watch
	if kind == "Zoom" and wheel then
		self.distance = math.clamp(self.distance - wheel * W.ZoomStep, W.DistanceMin, W.DistanceMax)
	elseif kind == "Press" or kind == "LookStart" then
		self.dragFrom = position
	elseif kind == "Release" or kind == "LookEnd" then
		self.dragFrom = nil
	elseif kind == "Move" and position and self.dragFrom then
		local moved = position - self.dragFrom
		self.dragFrom = position
		self.yaw += moved.X * W.DegreesPerPixel
		self.pitch = math.clamp(self.pitch + moved.Y * W.DegreesPerPixel, W.PitchMin, W.PitchMax)
	end
end

function PongView:camera()
	local model = self.model
	local side = self.view and self.view.side
	if not model or not side then
		return nil
	end
	local pivot = model:GetPivot()
	local goal, fov
	if self:throwing() then
		local eye = (pivot * CFrame.new(side * G.CameraBack, G.CameraHeight, side * G.CameraSide)).Position
		local look = (pivot * CFrame.new(-side * G.CameraLookX, G.TableHeight, 0)).Position
		goal, fov = CFrame.lookAt(eye, look), G.CameraFov
	else
		goal, fov = self:watchCamera(pivot, side), G.Watch.Fov
	end
	local now = os.clock()
	local share = 1 - math.exp(-(now - self.seatAt) * G.CameraEase)
	self.seatAt = now
	self.seatFov = if self.seat then self.seatFov + (fov - self.seatFov) * share else fov
	self.seat = if self.seat then self.seat:Lerp(goal, share) else goal
	local inside = pivot:PointToObjectSpace(self.seat.Position).X * side < G.Watch.ShowSelfInside
	return self.seat * self.tipsy:camera(), self.seatFov, inside
end

function PongView:aimPoint(): Vector2?
	local model = self.model
	if not model or not self.pointer then
		return nil
	end
	local pivot = model:GetPivot()
	local hit =
		Pointer.onPlane(self.pointer, (pivot * CFrame.new(0, G.TableHeight + G.RimHeight, 0)).Position, pivot.UpVector)
	if not hit then
		return nil
	end
	local here = pivot:PointToObjectSpace(hit)
	return Vector2.new(here.X, here.Z) + self.tipsy:aim()
end

function PongView:power(): number
	return if self.meterSince then Pointer.sweep(self.tipsy.phase, 1) ^ G.PowerCurve else 0
end

function PongView:ease(dt: number)
	local view = self.view
	self.tipsy:step(dt, if view and view.drunk then view.drunk else 0)
	local blur = self.blur
	blur.Size = self.tipsy:blur()
	blur.Enabled = blur.Size > 0.05
end

function PongView:ensureAimProps(): boolean
	if self.marker and self.marker.Parent and #self.dots == G.ArcDots then
		return true
	end
	local pieces = Pointer.pieces()
	if not pieces then
		return false
	end
	self.marker = pieces:WaitForChild("PongTarget"):Clone()
	self.marker.Parent = Workspace.CurrentCamera
	local template = pieces:WaitForChild("ArcDot")
	for _ = 1, G.ArcDots do
		local dot = template:Clone()
		dot.Parent = Workspace.CurrentCamera
		table.insert(self.dots, dot)
	end
	return true
end

function PongView:frame(dt: number)
	self:ease(dt)
	local view = self.view
	if view and view.side and self.model then
		self:face(dt)
	end
	if not view or not view.active or self.thrown or not self.model or not self:ensureAimProps() then
		Pointer.hideCursor(false)
		return
	end
	Pointer.hideCursor(self.tipsy.share > 0 and Pointer.isBelow(self.pointer, self.ctx.hud:bottom()))
	if self.meterSince then
		self.tipsy:bar(dt, G.PowerPeriod)
	else
		self.meterSince = os.clock()
		self.tipsy:startBar()
	end
	self.ctx.hud:setPower(self:power(), true)
	local aim = self:aimPoint()
	if not aim then
		self:hideAim()
		return
	end
	local pivot = self.model:GetPivot()
	local start = PongSim.start(view.side)
	local velocity = PongSim.launch(start, aim)
	local seconds = PongSim.airtime(start, velocity, aim)
	local contact = Vector3.new(aim.X, G.TableHeight + G.RimHeight, aim.Y)
	self.marker.CFrame = pivot * CFrame.new(contact + Vector3.yAxis * 0.01) * CFrame.Angles(0, 0, math.rad(90))
	local count = #self.dots
	for index, dot in self.dots do
		local share = G.PreviewSkip + (1 - G.PreviewSkip) * index / count
		dot.CFrame = pivot * CFrame.new(PongSim.arc(start, velocity, seconds * share))
		dot.Transparency = G.ArcTransparency
	end
end

function PongView:throw()
	local aim = self:aimPoint()
	if self.thrown or not aim or not self.meterSince or os.clock() - self.meterSince < G.ThrowReadySeconds then
		return
	end
	local power = self:power()
	self.thrown = true
	self:stopMeter()
	self:hideAim()
	self.ctx.send("Throw", { x = aim.X, z = aim.Y, power = power })
end

function PongView:input(kind: string, position: Vector2?, wheel: number?)
	if position then
		self.pointer = position
	end
	if self:watching() then
		self:look(kind, position, wheel)
	else
		self.dragFrom = nil
	end
	local view = self.view
	if not view or not view.active then
		return
	end
	if kind == "Press" then
		if UserInputService:GetLastInputType() == Enum.UserInputType.Touch then
			self.touching = true
		else
			self:throw()
		end
	elseif kind == "Pause" then
		self.touching = false
	elseif kind == "Release" and self.touching then
		self.touching = false
		self:throw()
	end
end

function PongView:sip(model: Model, payload)
	local pieces = Pointer.pieces()
	local drinker = payload.drinker and Players:GetPlayerByUserId(payload.drinker)
	local character = drinker and drinker.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not pieces or not head or not root then
		return
	end
	local spot = payload.spot
	local cup = pieces:WaitForChild(`Cup{LETTERS[payload.target]}`):Clone()
	local from = model:GetPivot() * CFrame.new(spot.X, G.TableHeight + 0.002, spot.Y)
	cup:PivotTo(from)
	cup.Parent = Workspace.CurrentCamera
	task.delay(SoundConfig.SipDelay * G.SipSeconds, function()
		if head.Parent then
			GameSounds.play("CupSip", head.Position)
		end
	end)
	local own = drinker == Players.LocalPlayer
	local began = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - began) / G.SipSeconds
		if t >= 1 or not head.Parent or not root.Parent then
			connection:Disconnect()
			cup:Destroy()
			return
		end
		local lift = 1 - (1 - math.clamp(t / 0.35, 0, 1)) ^ 3
		local tip = math.sin(math.clamp((t - 0.35) / 0.5, 0, 1) * math.pi)
		if own then
			local mouth = Workspace.CurrentCamera.CFrame * CFrame.new(0, -0.55, -1.5)
			local place = from.Position:Lerp(mouth.Position, lift)
			cup:PivotTo(CFrame.new(place) * mouth.Rotation * CFrame.Angles(math.rad(75) * tip, 0, 0))
			return
		end
		local mouth = ItemPoses.drink(root, head, G.SipTilt * tip, G.CupHeight, G.CupRadius)
		local grabbed = math.clamp((t - G.SipGrab) / (0.35 - G.SipGrab), 0, 1)
		local place = from:Lerp(mouth, grabbed * grabbed * (3 - 2 * grabbed))
		cup:PivotTo(place)
		ArmReach.to(character, "Right", place:PointToWorldSpace(Vector3.yAxis * G.CupHeight * G.CupGrip), G.CupRadius)
	end)
end

function PongView:rerack(model: Model, payload)
	local folder = model:FindFirstChild("Cups")
	if not folder then
		return
	end
	local pivot = model:GetPivot()
	local sliding = {}
	for _, move in payload.moves do
		local cup = folder:FindFirstChild(`Cup{LETTERS[payload.target]}_{move.index}`)
		if cup then
			table.insert(sliding, { cup = cup, from = move.from, to = move.to })
		end
	end
	local began = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = math.min((os.clock() - began) / G.RerackSeconds, 1)
		local eased = t * t * (3 - 2 * t)
		for _, slide in sliding do
			if slide.cup.Parent then
				local spot = slide.from:Lerp(slide.to, eased)
				slide.cup:PivotTo(pivot * CFrame.new(spot.X, G.TableHeight + 0.002, spot.Y))
			end
		end
		if t >= 1 then
			connection:Disconnect()
			for _, slide in sliding do
				task.delay(math.random() * SoundConfig.SetSpread, function()
					GameSounds.play("CupSet", pivot * Vector3.new(slide.to.X, G.TableHeight, slide.to.Y))
				end)
			end
		end
	end)
end

function PongView:fly(model: Model, payload, hand: Vector3?)
	local pieces = Pointer.pieces()
	if not pieces then
		return
	end
	local spots = {}
	for _, cup in payload.cups do
		spots[cup.index] = cup.spot
	end
	local flight = PongSim.run(payload.start, payload.velocity, payload.cups)
	local pivot = model:GetPivot()
	local fromHand = if hand then pivot:PointToObjectSpace(hand) - payload.start else Vector3.zero
	if fromHand.Magnitude > G.HandReach then
		fromHand = Vector3.zero
	end
	local ball = pieces:WaitForChild("PongBall"):Clone()
	ball.Parent = Workspace.CurrentCamera
	GameSounds.play("PongThrow", pivot * payload.start)
	local began = os.clock()
	local sinkFrom = nil
	local touched = 0
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - began
		while touched < #flight.contacts and flight.contacts[touched + 1].at <= t do
			touched += 1
			local contact = flight.contacts[touched]
			local info = CONTACTS[contact.kind]
			GameSounds.play(info.sound, pivot * contact.position, info.full and contact.speed / info.full)
		end
		local here
		if t < flight.seconds then
			here = PongSim.at(flight, t)
		elseif flight.result == "cup" and flight.cup then
			if not sinkFrom then
				sinkFrom = flight.path[#flight.path]
				GameSounds.play("CupSink", pivot * sinkFrom)
				task.delay(SoundConfig.SplashDelay, GameSounds.play, "CupSplash", pivot * sinkFrom)
			end
			local spot = spots[flight.cup]
			local bottom = Vector3.new(spot.X, G.TableHeight + G.BallRadius + 0.05, spot.Y)
			here = sinkFrom:Lerp(bottom, math.min((t - flight.seconds) / G.SinkSeconds, 1))
		else
			here = flight.path[#flight.path]
		end
		here += fromHand * (1 - math.min(t / G.HandBlend, 1))
		ball:PivotTo(pivot * CFrame.new(here - Vector3.yAxis * G.BallRadius))
		if t > flight.seconds + G.SinkSeconds + 0.5 then
			connection:Disconnect()
			ball:Destroy()
		end
	end)
end

function PongView:play(payload)
	local place = pit()
	local model = place and place:FindFirstChild(payload.model)
	local pieces = Pointer.pieces()
	if not model or not pieces then
		return
	end
	if payload.kind == "PongSip" then
		local spot = payload.spot
		GameSounds.play("CupLift", model:GetPivot() * Vector3.new(spot.X, G.TableHeight, spot.Y))
		self:sip(model, payload)
		return
	end
	if payload.kind == "PongRerack" then
		self:rerack(model, payload)
		return
	end
	if payload.kind ~= "PongThrow" then
		return
	end
	ThrowBody.throw(model)
	if payload.thrower == Players.LocalPlayer.UserId then
		self:fly(model, payload, nil)
	else
		task.delay(Boards.releaseSeconds(G.Body), function()
			self:fly(model, payload, ThrowBody.hand(model))
		end)
	end
end

function PongView:stop()
	self:setView(nil)
	self.blur.Size = 0
	self.blur.Enabled = false
	if self.marker then
		self.marker:Destroy()
		self.marker = nil
	end
	for _, dot in self.dots do
		dot:Destroy()
	end
	table.clear(self.dots)
end

return PongView
