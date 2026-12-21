local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Boards = require(ReplicatedStorage.PitGames.Boards)
local Config = require(ReplicatedStorage.Config.PitGames)
local Pointer = require(script.Parent.Pointer)
local PongSim = require(ReplicatedStorage.PitGames.PongSim)

local G = Config.Pong

local LETTERS = { [1] = "V", [-1] = "B" }

local PongView = {}
PongView.__index = PongView

function PongView.new(ctx)
	return setmetatable({
		ctx = ctx,
		view = nil,
		model = nil,
		pointer = nil,
		locked = nil,
		meterSince = nil,
		marker = nil,
		dots = {},
		walked = nil,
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

function PongView:unlock()
	self.locked = nil
	self.meterSince = nil
	self.ctx.hud:setPower(nil)
end

function PongView:setView(view)
	self.view = view
	local place = pit()
	self.model = if view and place then place:FindFirstChild(view.model) else nil
	if not view or not view.active then
		self:unlock()
		self:hideAim()
	end
	local side = view and view.side
	local key = view and side and `{view.model}/{side}`
	if key and key ~= self.walked and self.model then
		self.walked = key
		local humanoid = Players.LocalPlayer.Character
			and Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid:MoveTo((self.model:GetPivot() * CFrame.new(side * G.StandX, 0, 0)).Position)
		end
	end
end

function PongView:camera()
	local model = self.model
	local side = self.view and self.view.side
	if not model or not side then
		return nil
	end
	local pivot = model:GetPivot()
	local eye = (pivot * CFrame.new(side * G.CameraBack, G.CameraHeight, side * G.CameraSide)).Position
	local look = (pivot * CFrame.new(-side * G.CameraLookX, G.TableHeight, 0)).Position
	return CFrame.lookAt(eye, look), G.CameraFov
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
	return Vector2.new(here.X, here.Z)
end

function PongView:power(): number
	return if self.meterSince then Pointer.sweep(os.clock() - self.meterSince, G.PowerPeriod) else 0
end

function PongView:ease(dt: number)
	local view = self.view
	local losing = if view and view.losing then view.losing else 0
	local share = math.clamp((losing - G.LosingFrom) / (G.LosingFull - G.LosingFrom), 0, 1)
	local goal = G.BlurMax * share
	local blur = self.blur
	blur.Size += (goal - blur.Size) * math.min(dt * G.BlurEase, 1)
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
	if not view or not view.active or not self.model or not self:ensureAimProps() then
		return
	end
	local aim = self.locked or self:aimPoint()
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
		dot.Transparency = if self.locked then G.ArcLockedTransparency else G.ArcTransparency
	end
	if self.meterSince then
		self.ctx.hud:setPower(self:power())
	end
end

function PongView:input(kind: string, position: Vector2?)
	if position then
		self.pointer = position
	end
	local view = self.view
	if not view or not view.active then
		return
	end
	if kind == "Press" then
		if not self.locked then
			local aim = self:aimPoint()
			if aim then
				self.locked = aim
				self.meterSince = os.clock()
			end
			return
		end
		local power = self:power()
		local aim = self.locked
		self:unlock()
		self:hideAim()
		self.ctx.send("Throw", { x = aim.X, z = aim.Y, power = power })
	elseif kind == "Cancel" then
		self:unlock()
	end
end

local function headOf(userId: number?): BasePart?
	local player = userId and Players:GetPlayerByUserId(userId)
	local character = player and player.Character
	return character and character:FindFirstChild("Head") :: BasePart?
end

function PongView:sip(model: Model, payload)
	local pieces = Pointer.pieces()
	local head = headOf(payload.drinker)
	if not pieces or not head then
		return
	end
	local spot = Boards.cupSpots(payload.target)[payload.cup]
	local cup = pieces:WaitForChild(`Cup{LETTERS[payload.target]}`):Clone()
	local from = model:GetPivot() * CFrame.new(spot.X, G.TableHeight + 0.002, spot.Y)
	cup:PivotTo(from)
	cup.Parent = Workspace.CurrentCamera
	local own = payload.drinker == Players.LocalPlayer.UserId
	if own then
		self.ctx.hud:flash("Drink!", 1.2, false)
	end
	local began = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - began) / G.SipSeconds
		if t >= 1 or not head.Parent then
			connection:Disconnect()
			cup:Destroy()
			return
		end
		local mouth = if own
			then Workspace.CurrentCamera.CFrame * CFrame.new(0, -0.55, -1.5)
			else head.CFrame * CFrame.new(0, -0.35, -0.75)
		local lift = math.clamp(t / 0.35, 0, 1)
		local tip = math.clamp((t - 0.35) / 0.4, 0, 1)
		local place = from.Position:Lerp(mouth.Position, 1 - (1 - lift) ^ 3)
		cup:PivotTo(CFrame.new(place) * mouth.Rotation * CFrame.Angles(math.rad(-75) * math.sin(tip * math.pi), 0, 0))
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
		self:sip(model, payload)
		return
	end
	if payload.kind ~= "PongThrow" then
		return
	end
	local spots = Boards.cupSpots(payload.target)
	local cups = {}
	for _, index in payload.cups do
		table.insert(cups, { index = index, spot = spots[index] })
	end
	local flight = PongSim.run(payload.start, payload.velocity, cups)
	local pivot = model:GetPivot()
	local ball = pieces:WaitForChild("PongBall"):Clone()
	ball.Parent = Workspace.CurrentCamera
	local began = os.clock()
	local sinkFrom = nil
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - began
		local here
		if t < flight.seconds then
			here = PongSim.at(flight, t)
		elseif flight.result == "cup" and flight.cup then
			sinkFrom = sinkFrom or flight.path[#flight.path]
			local spot = spots[flight.cup]
			local bottom = Vector3.new(spot.X, G.TableHeight + G.BallRadius + 0.05, spot.Y)
			here = sinkFrom:Lerp(bottom, math.min((t - flight.seconds) / G.SinkSeconds, 1))
		else
			here = flight.path[#flight.path]
		end
		ball:PivotTo(pivot * CFrame.new(here - Vector3.yAxis * G.BallRadius))
		if t > flight.seconds + G.SinkSeconds + 0.5 then
			connection:Disconnect()
			ball:Destroy()
		end
	end)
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
