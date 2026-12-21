local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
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
		heldSince = nil,
		thrown = {},
		walked = nil,
	}, DartsView)
end

local function pit(): Instance?
	local club = Workspace:FindFirstChild("Club")
	return club and club:FindFirstChild("GamesPit")
end

function DartsView:setView(view)
	self.view = view
	local place = pit()
	self.model = if view and place then place:FindFirstChild(view.model) else nil
	if not view or not view.active then
		self.heldSince = nil
		self.ctx.hud:setPower(nil)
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

function DartsView:camera()
	local model = self.model
	if not model then
		return nil
	end
	local spot = D.CameraSpot
	local eye = (model:GetPivot() * CFrame.new(spot[1], spot[2], spot[3])).Position
	return CFrame.lookAt(eye, Boards.dartFace(model).Position), D.CameraFov
end

function DartsView:aimPoint(): (number?, number?)
	local model = self.model
	if not model or not self.pointer then
		return nil, nil
	end
	local face = Boards.dartFace(model)
	local hit = Pointer.onPlane(self.pointer, face.Position, face.LookVector)
	if not hit then
		return nil, nil
	end
	local here = face:PointToObjectSpace(hit)
	return -here.X, here.Y
end

function DartsView:power(): number
	return if self.heldSince then Pointer.swing(os.clock() - self.heldSince, D.PowerPeriod) else 0
end

function DartsView:frame()
	if self.heldSince then
		self.ctx.hud:setPower(self:power(), D.SweetSpot, D.SweetWidth)
	end
end

function DartsView:input(kind: string, position: Vector2?)
	if position then
		self.pointer = position
	end
	local view = self.view
	if not view or not view.active then
		return
	end
	if kind == "Press" then
		self.heldSince = os.clock()
	elseif kind == "Release" and self.heldSince then
		local power = self:power()
		self.heldSince = nil
		self.ctx.hud:setPower(nil)
		local right, up = self:aimPoint()
		if right and up then
			self.ctx.send("Throw", { right = right, up = up, power = power })
		end
	elseif kind == "Cancel" then
		self.heldSince = nil
		self.ctx.hud:setPower(nil)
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

function DartsView:play(payload)
	local place = pit()
	local model = place and place:FindFirstChild(payload.model)
	if payload.kind == "DartsClear" then
		local list = self.thrown[payload.model]
		if list then
			for _, dart in list do
				dart:Destroy()
			end
			self.thrown[payload.model] = nil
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
	local tilt = CFrame.Angles(math.rad(random:NextNumber(-8, 8)), math.rad(random:NextNumber(-8, 8)), 0)
	local rest = CFrame.lookAt(target, target + normal) * tilt
	local dart = pieces:WaitForChild("Dart"):Clone()
	dart:PivotTo(CFrame.new(start))
	dart.Parent = Workspace.CurrentCamera
	local list = self.thrown[payload.model] or {}
	self.thrown[payload.model] = list
	table.insert(list, dart)
	local began = os.clock()
	local lift = 0.35
	local connection
	connection = RunService.RenderStepped:Connect(function()
		if not dart.Parent then
			connection:Disconnect()
			return
		end
		local t = math.min((os.clock() - began) / D.FlightSeconds, 1)
		local here = start:Lerp(target, t) + Vector3.yAxis * lift * 4 * t * (1 - t)
		local nextPoint = start:Lerp(target, math.min(t + 0.05, 1)) + Vector3.yAxis * lift * 4 * (t + 0.05) * (0.95 - t)
		local heading = nextPoint - here
		if t >= 1 then
			dart:PivotTo(rest)
			connection:Disconnect()
		elseif heading.Magnitude > 1e-4 then
			dart:PivotTo(CFrame.lookAt(here, here - heading))
		end
	end)
end

function DartsView:stop()
	self:setView(nil)
end

return DartsView
