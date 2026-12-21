local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Boards = require(ReplicatedStorage.PitGames.Boards)
local Config = require(ReplicatedStorage.Config.PitGames)
local Pointer = require(script.Parent.Pointer)

local D = Config.Darts

local DartsView = {}
DartsView.__index = DartsView

local random = Random.new()

function DartsView.new(ctx)
	return setmetatable({
		ctx = ctx,
		view = nil,
		model = nil,
		pointer = nil,
		holding = false,
		holdSince = 0,
		locked = nil,
		samples = {},
		startY = 0,
		lowestY = 0,
		zoom = 0,
		seed = random:NextNumber(0, 100),
		reticle = nil,
		thrown = {},
		walked = nil,
	}, DartsView)
end

local function pit(): Instance?
	local club = Workspace:FindFirstChild("Club")
	return club and club:FindFirstChild("GamesPit")
end

function DartsView:release()
	if self.holding then
		self.holding = false
		UserInputService.MouseIconEnabled = true
	end
end

function DartsView:setView(view)
	self.view = view
	local place = pit()
	self.model = if view and place then place:FindFirstChild(view.model) else nil
	if not view or not view.active then
		self:release()
		self.ctx.hud:setReticle(nil)
	end
	local turnKey = view and view.active and `{view.model}/{view.round}`
	if turnKey and turnKey ~= self.walked and self.model then
		self.walked = turnKey
		local humanoid = Players.LocalPlayer.Character
			and Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
		local spot = D.ThrowSpot
		if humanoid then
			humanoid:MoveTo((self.model:GetPivot() * CFrame.new(spot[1], spot[2], spot[3])).Position)
		end
	end
end

function DartsView:boardPoint(right: number, up: number): Vector3
	return Boards.dartPoint(self.model :: Model, right, up)
end

function DartsView:camera()
	local model = self.model
	if not model then
		return nil
	end
	local spot = D.CameraSpot
	local eye = (model:GetPivot() * CFrame.new(spot[1], spot[2], spot[3])).Position
	local centre = Boards.dartFace(model).Position
	local ease = 1 - (1 - self.zoom) ^ 2
	local look = centre
	if self.reticle then
		look = centre:Lerp(self:boardPoint(self.reticle.X, self.reticle.Y), ease * D.ZoomFollow)
	end
	return CFrame.lookAt(eye, look), D.CameraFov + (D.ZoomFov - D.CameraFov) * ease
end

function DartsView:aimPoint(): Vector2?
	local model = self.model
	if not model or not self.pointer then
		return nil
	end
	local face = Boards.dartFace(model)
	local hit = Pointer.onPlane(self.pointer, face.Position, face.LookVector)
	if not hit then
		return nil
	end
	local here = face:PointToObjectSpace(hit)
	return Vector2.new(math.clamp(-here.X, -D.AimLimit, D.AimLimit), math.clamp(here.Y, -D.AimLimit, D.AimLimit))
end

function DartsView:swayAmount(held: number): (number, boolean)
	if held < D.SteadyFrom then
		return D.SwayStart + (D.SwaySteady - D.SwayStart) * (held / D.SteadyFrom), false
	elseif held < D.SteadyTo then
		return D.SwaySteady, true
	end
	local grow = math.min((held - D.SteadyTo) / D.SwayGrowSeconds, 1)
	return D.SwaySteady + (D.SwayMax - D.SwaySteady) * grow, false
end

function DartsView:frame(dt: number)
	local view = self.view
	local active = view ~= nil and view.active and self.model ~= nil
	local goal = if active and self.holding then 1 else 0
	local stepSize = dt / D.ZoomSeconds
	self.zoom = math.clamp(self.zoom + math.clamp(goal - self.zoom, -stepSize, stepSize), 0, 1)
	if not active then
		self.reticle = nil
		return
	end
	local now = os.clock()
	local amount, steady = 0, false
	if self.holding and self.locked then
		amount, steady = self:swayAmount(now - self.holdSince)
		local t = now * D.SwaySpeed
		local wander = Vector2.new(math.noise(t, self.seed, 0.5), math.noise(self.seed, t, 2.5)) * 2
		self.reticle = self.locked + wander * amount
	else
		self.reticle = self:aimPoint()
	end
	if not self.reticle then
		self.ctx.hud:setReticle(nil)
		return
	end
	local camera = Workspace.CurrentCamera
	local centre = self:boardPoint(self.reticle.X, self.reticle.Y)
	local screen, onScreen = camera:WorldToScreenPoint(centre)
	if not onScreen then
		self.ctx.hud:setReticle(nil)
		return
	end
	local edge = camera:WorldToScreenPoint(self:boardPoint(self.reticle.X + math.max(amount, 0.01), self.reticle.Y))
	local radius = (Vector2.new(edge.X, edge.Y) - Vector2.new(screen.X, screen.Y)).Magnitude
	self.ctx.hud:setReticle(Vector2.new(screen.X, screen.Y), radius, steady)
end

function DartsView:flick(): (number, number, boolean)
	local samples = self.samples
	local last = samples[#samples]
	if not last then
		return 0, 0, false
	end
	local first = last
	for index = #samples, 1, -1 do
		if last.t - samples[index].t > D.FlickWindow then
			break
		end
		first = samples[index]
	end
	local height = math.max(Workspace.CurrentCamera.ViewportSize.Y, 1)
	local span = math.max(last.t - first.t, 1 / 120)
	local moved = (last.p - first.p) / height
	local speed = -moved.Y / span
	local drift = if moved.Y < -1e-3 then moved.X / -moved.Y else 0
	local pulled = (self.lowestY - self.startY) / height >= D.PullBackMin
	return speed, drift, pulled
end

function DartsView:input(kind: string, position: Vector2?)
	if position then
		self.pointer = position
	end
	local view = self.view
	if not view or not view.active then
		return
	end
	if kind == "Press" and not self.holding then
		local aim = self:aimPoint()
		if not aim then
			return
		end
		self.holding = true
		self.holdSince = os.clock()
		self.locked = aim
		self.seed = random:NextNumber(0, 100)
		table.clear(self.samples)
		self.startY = if position then position.Y else 0
		self.lowestY = self.startY
		UserInputService.MouseIconEnabled = false
	elseif kind == "Move" and self.holding and position then
		table.insert(self.samples, { t = os.clock(), p = position })
		if #self.samples > 60 then
			table.remove(self.samples, 1)
		end
		self.lowestY = math.max(self.lowestY, position.Y)
	elseif kind == "Release" and self.holding then
		if position then
			table.insert(self.samples, { t = os.clock(), p = position })
		end
		local speed, drift, pulled = self:flick()
		local aim = self.reticle
		self:release()
		if speed < D.FlickMin or not pulled or not aim then
			self.ctx.hud:flash("Pull back, then flick up", 1.2, false)
			return
		end
		self.ctx.send("Throw", { right = aim.X, up = aim.Y, speed = speed, drift = drift })
	elseif kind == "Cancel" then
		self:release()
	end
end

local function throwerHand(userId: number?): Vector3?
	local thrower = userId and Players:GetPlayerByUserId(userId)
	local character = thrower and thrower.Character
	local hand = character
		and (
			character:FindFirstChild("RightHand")
			or character:FindFirstChild("Right Arm")
			or character:FindFirstChild("Head")
		) :: BasePart?
	return hand and hand.Position
end

function DartsView:clear(modelName: string)
	local list = self.thrown[modelName]
	if list then
		for _, dart in list do
			dart:Destroy()
		end
		self.thrown[modelName] = nil
	end
end

local function fall(dart: Model, floorY: number)
	local start = dart:GetPivot()
	local began = os.clock()
	local spin = random:NextNumber(-8, 8)
	local connection
	connection = RunService.RenderStepped:Connect(function()
		if not dart.Parent then
			connection:Disconnect()
			return
		end
		local t = os.clock() - began
		local drop = math.min(0.5 * 60 * t * t, start.Y - floorY)
		dart:PivotTo(CFrame.new(start.Position - Vector3.yAxis * drop) * start.Rotation * CFrame.Angles(spin * t, 0, 0))
		if t > D.FallSeconds then
			connection:Disconnect()
			dart:Destroy()
		end
	end)
end

function DartsView:play(payload)
	local place = pit()
	local model = place and place:FindFirstChild(payload.model)
	if payload.kind == "DartsClear" then
		self:clear(payload.model)
		return
	end
	local mine = self.view ~= nil and self.view.model == payload.model
	if payload.kind == "DartsCallout" then
		if mine then
			self.ctx.hud:flash(payload.text, D.CalloutSeconds, true)
		end
		return
	end
	if payload.kind ~= "Dart" or not model then
		return
	end
	local pieces = Pointer.pieces()
	if not pieces then
		return
	end
	local face = Boards.dartFace(model)
	local normal = face.LookVector
	local target = Boards.dartPoint(model, payload.right, payload.up) - normal * 0.03
	local spot = D.ThrowSpot
	local start = throwerHand(payload.thrower)
		or (model:GetPivot() * CFrame.new(spot[1], spot[2] + 5, spot[3])).Position
	local tilt = CFrame.Angles(math.rad(random:NextNumber(-7, 7)), math.rad(random:NextNumber(-7, 7)), 0)
	local rest = CFrame.lookAt(target, target + normal) * tilt
	local dart = pieces:WaitForChild("Dart"):Clone()
	dart:PivotTo(CFrame.new(start))
	dart.Parent = Workspace.CurrentCamera
	local list = self.thrown[payload.model] or {}
	self.thrown[payload.model] = list
	table.insert(list, dart)
	local began = os.clock()
	local function along(t: number): Vector3
		return start:Lerp(target, t) + Vector3.yAxis * D.FlightLift * 4 * t * (1 - t)
	end
	local connection
	connection = RunService.RenderStepped:Connect(function()
		if not dart.Parent then
			connection:Disconnect()
			return
		end
		local t = math.min((os.clock() - began) / D.FlightSeconds, 1)
		if t < 1 then
			local here = along(t)
			local heading = along(math.min(t + 0.04, 1)) - here
			if heading.Magnitude > 1e-4 then
				dart:PivotTo(CFrame.lookAt(here, here - heading))
			end
			return
		end
		connection:Disconnect()
		dart:PivotTo(rest)
		if mine then
			local text = payload.label
			if payload.feel and Players.LocalPlayer.UserId == payload.thrower then
				text = `{text}  ·  {payload.feel}`
			end
			self.ctx.hud:flash(text, 1.1, false)
		end
		if payload.bounce then
			task.delay(0.08, function()
				fall(dart, model:GetPivot().Y + 0.05)
			end)
			return
		end
		local wobble = Instance.new("NumberValue")
		wobble.Value = 1
		local tween = TweenService:Create(wobble, TweenInfo.new(0.35, Enum.EasingStyle.Sine), { Value = 0 })
		local shake = wobble.Changed:Connect(function(value)
			if dart.Parent then
				local swing = math.sin((1 - value) * 30) * value * math.rad(6)
				dart:PivotTo(rest * CFrame.Angles(swing, swing * 0.6, 0))
			end
		end)
		tween.Completed:Once(function()
			shake:Disconnect()
			wobble:Destroy()
			if dart.Parent then
				dart:PivotTo(rest)
			end
		end)
		tween:Play()
	end)
end

function DartsView:stop()
	self:setView(nil)
end

return DartsView
