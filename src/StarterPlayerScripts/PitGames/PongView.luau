local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Boards = require(ReplicatedStorage.PitGames.Boards)
local Config = require(ReplicatedStorage.Config.PitGames)
local Pointer = require(script.Parent.Pointer)

local G = Config.Pong

local PongView = {}
PongView.__index = PongView

function PongView.new(ctx)
	return setmetatable({
		ctx = ctx,
		view = nil,
		model = nil,
		pointer = nil,
		heldSince = nil,
		marker = nil,
		walked = nil,
	}, PongView)
end

local function pit(): Instance?
	local club = Workspace:FindFirstChild("Club")
	return club and club:FindFirstChild("GamesPit")
end

function PongView:setView(view)
	self.view = view
	local place = pit()
	self.model = if view and place then place:FindFirstChild(view.model) else nil
	if not view or not view.active then
		self.heldSince = nil
		self.ctx.hud:setPower(nil)
		if self.marker then
			self.marker.CFrame = CFrame.new(0, -500, 0)
		end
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
	local eye = (pivot * CFrame.new(side * G.CameraBack, G.CameraHeight, 0)).Position
	local look = (pivot * CFrame.new(-side * 3.5, G.TableHeight, 0)).Position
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
	return if self.heldSince then Pointer.swing(os.clock() - self.heldSince, G.PowerPeriod) else 0
end

function PongView:frame()
	local view = self.view
	if not view or not view.active or not self.model then
		return
	end
	if not self.marker then
		local pieces = Pointer.pieces()
		if not pieces then
			return
		end
		self.marker = pieces:WaitForChild("PongTarget"):Clone()
		self.marker.Parent = Workspace.CurrentCamera
	end
	local aim = self:aimPoint()
	if aim then
		self.marker.CFrame = self.model:GetPivot() * CFrame.new(aim.X, G.TableHeight + G.RimHeight + 0.01, aim.Y)
	end
	if self.heldSince then
		self.ctx.hud:setPower(self:power(), G.SweetSpot, G.SweetWidth)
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
		self.heldSince = os.clock()
	elseif kind == "Release" and self.heldSince then
		local power = self:power()
		self.heldSince = nil
		self.ctx.hud:setPower(nil)
		local aim = self:aimPoint()
		if aim then
			self.ctx.send("Throw", { x = aim.X, z = aim.Y, power = power })
		end
	elseif kind == "Cancel" then
		self.heldSince = nil
		self.ctx.hud:setPower(nil)
	end
end

local function arc(a: Vector3, b: Vector3, height: number, t: number): Vector3
	return a:Lerp(b, t) + Vector3.yAxis * height * 4 * t * (1 - t)
end

function PongView:play(payload)
	if payload.kind ~= "PongThrow" then
		return
	end
	local place = pit()
	local model = place and place:FindFirstChild(payload.model)
	local pieces = Pointer.pieces()
	if not model or not pieces then
		return
	end
	local pivot = model:GetPivot()
	local thrower = Players:GetPlayerByUserId(payload.thrower)
	local character = thrower and thrower.Character
	local hand = character
		and (
			character:FindFirstChild("RightHand")
			or character:FindFirstChild("Right Arm")
			or character:FindFirstChild("Head")
		) :: BasePart?
	local start = if hand
		then hand.Position
		else (pivot * CFrame.new(payload.side * G.ThrowX, G.ThrowHeight, 0)).Position
	local top = G.TableHeight + G.RimHeight
	local landing
	local legs = {}
	if payload.result == "cup" then
		local spot = Boards.cupSpots(payload.target)[payload.cup]
		landing = (pivot * CFrame.new(spot.X, top + G.BallRadius, spot.Y)).Position
		table.insert(legs, { landing, landing - pivot.UpVector * 0.3, 0.02, 0.18 })
	elseif payload.result == "rim" then
		local spot = Boards.cupSpots(payload.target)[payload.cup]
		local away = Vector2.new(payload.x, payload.z) - spot
		away = if away.Magnitude > 1e-3 then away.Unit else Vector2.new(-payload.side, 0)
		local rim = spot + away * G.RimRadius
		landing = (pivot * CFrame.new(rim.X, top + G.BallRadius, rim.Y)).Position
		local drop = spot + away * 1.4
		table.insert(
			legs,
			{ landing, (pivot * CFrame.new(drop.X, G.TableHeight + G.BallRadius, drop.Y)).Position, 0.35, 0.35 }
		)
	else
		landing = (pivot * CFrame.new(payload.x, G.TableHeight + G.BallRadius, payload.z)).Position
		local onward = Vector2.new(payload.x - payload.side * 1.6, payload.z)
		table.insert(
			legs,
			{ landing, (pivot * CFrame.new(onward.X, G.TableHeight + G.BallRadius, onward.Y)).Position, 0.4, 0.4 }
		)
	end
	table.insert(legs, 1, { start, landing, G.ArcHeight, G.FlightSeconds })
	local ball = pieces:WaitForChild("PongBall"):Clone()
	ball.Parent = Workspace.CurrentCamera
	local leg, began = 1, os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local current = legs[leg]
		if not current then
			connection:Disconnect()
			task.delay(0.6, function()
				ball:Destroy()
			end)
			return
		end
		local t = math.min((os.clock() - began) / current[4], 1)
		ball:PivotTo(CFrame.new(arc(current[1], current[2], current[3], t) - Vector3.yAxis * G.BallRadius))
		if t >= 1 then
			leg += 1
			began = os.clock()
		end
	end)
end

function PongView:stop()
	self:setView(nil)
	if self.marker then
		self.marker:Destroy()
		self.marker = nil
	end
end

return PongView
