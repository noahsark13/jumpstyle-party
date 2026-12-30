local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Boards = require(ReplicatedStorage.PitGames.Boards)
local Config = require(ReplicatedStorage.Config.PitGames)
local GameSounds = require(script.Parent.GameSounds)
local HandSway = require(script.Parent.HandSway)
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))
local Pointer = require(script.Parent.Pointer)
local Stand = require(script.Parent.Stand)
local ThrowBody = require(script.Parent.ThrowBody)
local Tipsy = require(script.Parent.Tipsy)

local D = Config.Darts
local READING = require(ReplicatedStorage.Config.HowToPlay).ReadingAttribute

local DartsView = {}
DartsView.__index = DartsView

local random = Random.new()

function DartsView.new(ctx)
	return setmetatable({
		ctx = ctx,
		view = nil,
		model = nil,
		look = Vector2.zero,
		moved = 0,
		dragFrom = nil,
		locked = false,
		freed = false,
		holding = false,
		sway = HandSway.new(),
		tipsy = Tipsy.new(),
		thrown = {},
		walked = nil,
		turning = false,
		turnAt = 0,
		asideAt = nil,
		cleared = {},
	}, DartsView)
end

local function pit(): Instance?
	local club = Workspace:FindFirstChild("Club")
	return club and club:FindFirstChild("GamesPit")
end

function DartsView:release()
	self.holding = false
end

local function screenStill(): boolean
	return GuiService.ReducedMotionEnabled or not PlayerSettings.get("CameraMovement")
end

local function throwing(view): boolean
	return view ~= nil and view.thrower == Players.LocalPlayer.UserId
end

local function spotOf(model: Model, spot: { number }): Vector3
	return (model:GetPivot() * CFrame.new(spot[1], spot[2], spot[3])).Position
end

local function localHumanoid(): Humanoid?
	local character = Players.LocalPlayer.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

function DartsView:showLane()
	for part in self.cleared do
		part.LocalTransparencyModifier = 0
	end
	table.clear(self.cleared)
end

function DartsView:clearLane()
	local model = self.model :: Model
	local pivot = model:GetPivot()
	local back = D.CameraSpot[3]
	self:showLane()
	for _, other in Players:GetPlayers() do
		local character = other ~= Players.LocalPlayer and other.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			local at = pivot:PointToObjectSpace(root.Position)
			if math.abs(at.X) < D.LaneWidth and at.Z > back - 1 and at.Z < 0 then
				for _, part in character:GetDescendants() do
					if part:IsA("BasePart") or part:IsA("Decal") then
						part.LocalTransparencyModifier = 1
						self.cleared[part] = true
					end
				end
			end
		end
	end
end

function DartsView:setView(view)
	local was = throwing(self.view)
	self.view = view
	local place = pit()
	self.model = if view and place then place:FindFirstChild(view.model) else nil
	if not view or not view.active then
		self:release()
		self.ctx.hud:setReticle(nil)
	end
	if not view then
		self.walked = nil
		self.freed = false
		self.look = Vector2.zero
	end
	if not throwing(view) then
		self:lockMouse()
	end
	local turnKey = view and view.active and `{view.model}/{view.round}`
	if turnKey and turnKey ~= self.walked and self.model then
		self.walked = turnKey
		local humanoid = localHumanoid()
		if humanoid then
			Stand.go(humanoid, spotOf(self.model, D.ThrowSpot), false)
		end
	end
	if was and not throwing(view) then
		self:showLane()
		local humanoid = localHumanoid()
		if view and view.thrower and self.model and humanoid then
			humanoid:MoveTo(spotOf(self.model, D.AsideSpot))
			self.asideAt = os.clock()
			humanoid.MoveToFinished:Once(function()
				self.asideAt = nil
				self.turning = self.view ~= nil and not throwing(self.view)
				self.turnAt = os.clock()
			end)
		end
	end
end

function DartsView:boardPoint(right: number, up: number): Vector3
	return Boards.dartPoint(self.model :: Model, right, up)
end

function DartsView:fov(): number
	return D.CameraFov + (D.FocusFov - D.CameraFov) * self.sway.focus
end

function DartsView:camera()
	local model = self.model
	if not model or not throwing(self.view) then
		return nil
	end
	local spot = D.CameraSpot
	local eye = (model:GetPivot() * CFrame.new(spot[1], spot[2], spot[3])).Position
	local at = if screenStill() then self.look else self:aimPoint()
	return CFrame.lookAt(eye, Boards.dartPoint(model, at.X, at.Y)), self:fov()
end

function DartsView:aimPoint(): Vector2
	return self.look + self.sway:offset() + self.tipsy:sway() * D.AimSway
end

function DartsView:turn(moved: Vector2, perPixel: number, travel: number)
	self.moved += moved.Magnitude * perPixel / travel
	self.look = Vector2.new(
		math.clamp(self.look.X + moved.X * perPixel, -D.AimLimit, D.AimLimit),
		math.clamp(self.look.Y - moved.Y * perPixel, -D.AimLimit, D.AimLimit)
	)
end

function DartsView:lockMouse()
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local mine = throwing(self.view)
	local reading = Players.LocalPlayer:GetAttribute(READING) == true
	local lock = mine and not self.freed and not touch and not reading
	if lock then
		if self.locked then
			self:turn(UserInputService:GetMouseDelta(), D.AimPerPixel * self:fov() / D.CameraFov, D.Sway.RushTravel)
		end
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	elseif self.locked then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	self.locked = lock
	Pointer.hideCursor(lock)
end

function DartsView:face(dt: number)
	local humanoid = localHumanoid()
	local root = humanoid and humanoid.RootPart
	if not root then
		return
	end
	local spot = spotOf(self.model, D.ThrowSpot)
	local stand = Vector3.new(spot.X, root.Position.Y, spot.Z)
	if (stand - root.Position).Magnitude < D.FaceWithin then
		ThrowBody.turnTo(root, stand, Boards.dartFace(self.model).Position, dt, D.FaceFollow)
	else
		Stand.finish(humanoid, stand, D.WalkSeconds)
	end
end

function DartsView:watch(dt: number)
	local humanoid = localHumanoid()
	local root = humanoid and humanoid.RootPart
	if not root or humanoid.Sit then
		self.turning = false
		return
	elseif humanoid.MoveDirection.Magnitude > 0.1 then
		if os.clock() - self.turnAt < D.StopSeconds then
			return
		end
		self.turning = false
		return
	end
	self.turning = not ThrowBody.turnTo(root, root.Position, Boards.dartFace(self.model).Position, dt, D.FaceFollow)
end

function DartsView:frame(dt: number)
	self.tipsy:step(dt)
	local view = self.view
	if self.model and throwing(view) then
		self.sway:step(dt, self.holding, self.moved)
		self.moved = 0
		self:lockMouse()
		self:face(dt)
		self:clearLane()
	elseif self.model and self.asideAt then
		local humanoid = localHumanoid()
		local root = humanoid and humanoid.RootPart
		if root and os.clock() - self.asideAt > D.AsideSeconds then
			self.asideAt = nil
			humanoid:MoveTo(root.Position)
		end
	elseif self.model and self.turning then
		self:watch(dt)
	end
	if not view or not view.active then
		return
	end
	local aim = self:aimPoint()
	local camera = Workspace.CurrentCamera
	local screen, onScreen = camera:WorldToScreenPoint(self:boardPoint(aim.X, aim.Y))
	if not onScreen then
		self.ctx.hud:setReticle(nil)
		return
	end
	local spread = self.sway:spread()
	local ring = Boards.dartRing(spread)
	local edge = camera:WorldToScreenPoint(self:boardPoint(aim.X + ring, aim.Y))
	local radius = (Vector2.new(edge.X, edge.Y) - Vector2.new(screen.X, screen.Y)).Magnitude
	self.ctx.hud:setReticle(Vector2.new(screen.X, screen.Y), radius, spread < D.TightShare)
end

function DartsView:input(kind: string, position: Vector2?)
	local view = self.view
	if not throwing(view) then
		return
	end
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	if kind == "Move" then
		if touch and self.dragFrom and position then
			self:turn(position - self.dragFrom, D.AimPerPixelTouch, D.Sway.RushTravelTouch)
			self.dragFrom = position
		end
		return
	elseif kind == "Pause" then
		self:release()
		self.dragFrom = nil
		return
	elseif kind == "Cancel" then
		self:release()
		self.freed = true
		return
	elseif kind == "Press" and self.freed then
		self.freed = false
		return
	end
	if kind == "Press" then
		self.dragFrom = position
		self.holding = view.active
	elseif kind == "Release" then
		self.dragFrom = nil
		if self.holding and view.active then
			local aim = self:aimPoint()
			self:release()
			self.ctx.send("Throw", { right = aim.X, up = aim.Y, spread = self.sway:spread() })
		end
	end
end

function DartsView:clear(modelName: string)
	local list = self.thrown[modelName]
	if list then
		GameSounds.play("DartPull", list[1]:GetPivot().Position)
		for _, dart in list do
			dart:Destroy()
		end
		self.thrown[modelName] = nil
	end
end

local function pop(dart: Model, payload)
	local pieces = Pointer.pieces()
	local part = dart:FindFirstChildWhichIsA("BasePart", true)
	if not pieces or not part then
		return
	end
	local gui = pieces:WaitForChild("DartPop"):Clone()
	local label = gui:WaitForChild("Text")
	label.Text = payload.label
	gui.Adornee = part
	gui.Parent = dart
	local info = TweenInfo.new(D.PopSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(gui, info, { StudsOffset = gui.StudsOffset + Vector3.yAxis * D.PopRise }):Play()
	TweenService:Create(label, info, { TextTransparency = 1 }):Play()
	TweenService:Create(label:WaitForChild("UIStroke"), info, { Transparency = 1 }):Play()
	task.delay(D.PopSeconds, function()
		gui:Destroy()
	end)
end

function DartsView:fly(model: Model, payload, own: boolean)
	local pieces = Pointer.pieces()
	if not pieces then
		return
	end
	local face = Boards.dartFace(model)
	local normal = face.LookVector
	local target = Boards.dartPoint(model, payload.right, payload.up) - normal * 0.03
	local spot, hand = D.ThrowSpot, D.HandOffset
	local start = if own
		then Workspace.CurrentCamera.CFrame * Vector3.new(hand[1], hand[2], hand[3])
		else ThrowBody.hand(model) or (model:GetPivot() * CFrame.new(spot[1], spot[2] + 5, spot[3])).Position
	local tilt = CFrame.Angles(math.rad(random:NextNumber(-7, 7)), math.rad(random:NextNumber(-7, 7)), 0)
	local rest = CFrame.lookAt(target, target + normal) * tilt
	local dart = pieces:WaitForChild("Dart"):Clone()
	dart:ScaleTo(D.DartScale)
	dart:PivotTo(CFrame.new(start))
	dart.Parent = Workspace.CurrentCamera
	GameSounds.play("DartThrow", start)
	local trail = dart:FindFirstChildWhichIsA("Trail", true)
	if trail then
		trail.Enabled = true
	end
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
		GameSounds.play(if payload.label == "Miss" then "DartMiss" else "DartHit", target)
		if trail then
			trail.Enabled = false
		end
		if not own then
			pop(dart, payload)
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

function DartsView:play(payload)
	local place = pit()
	local model = place and place:FindFirstChild(payload.model)
	if payload.kind == "DartsClear" then
		self:clear(payload.model)
		return
	end
	if payload.kind ~= "Dart" or not model then
		return
	end
	ThrowBody.throw(model)
	if Players.LocalPlayer.UserId == payload.thrower then
		self:fly(model, payload, true)
	else
		task.delay(Boards.releaseSeconds(D.Body), function()
			self:fly(model, payload, false)
		end)
	end
end

function DartsView:stop()
	self:setView(nil)
end

return DartsView
