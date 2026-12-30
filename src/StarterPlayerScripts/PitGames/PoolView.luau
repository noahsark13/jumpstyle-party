local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.PitGames)
local GameSounds = require(script.Parent.GameSounds)
local Pointer = require(script.Parent.Pointer)
local SoundConfig = require(ReplicatedStorage.Config.GameSounds).Pool
local PoolSim = require(ReplicatedStorage.PitGames.PoolSim)
local Tipsy = require(script.Parent.Tipsy)

local P = Config.Pool
local FOCUS_ATTRIBUTE = "GameFocus"
local HEADROOM_ATTRIBUTE = "CameraHeadroom"
local R = P.BallRadius

local PoolView = {}
PoolView.__index = PoolView

function PoolView.new(ctx)
	local self = setmetatable({
		ctx = ctx,
		view = nil,
		model = nil,
		pointer = nil,
		pressing = false,
		pressAt = nil,
		placed = nil,
		sent = false,
		power = 0,
		animating = {},
		cue = nil,
		guide = nil,
		hidden = {},
		cleared = nil,
		tipsy = Tipsy.new(),
	}, PoolView)
	return self
end

local function pit(): Instance?
	local club = Workspace:FindFirstChild("Club")
	return club and club:FindFirstChild("GamesPit")
end

local function ballParts(model: Model)
	local folder = model:FindFirstChild("Balls")
	local parts = {}
	for k = 0, 15 do
		parts[k] = folder and folder:FindFirstChild(`Ball_{k}`)
	end
	return parts
end

function PoolView:snapshot()
	local model = self.model
	local pivot = model:GetPivot()
	local spots = {}
	for k, part in ballParts(model) do
		local here = pivot:ToObjectSpace(part.CFrame)
		if here.Y > P.BallHeight - 0.1 then
			spots[k] = { x = here.X, z = here.Z, rot = here.Rotation }
		end
	end
	return PoolSim.new(spots)
end

function PoolView:ensureProps()
	if self.cue and self.cue.Parent then
		return true
	end
	local pieces = Pointer.pieces()
	if not pieces then
		return false
	end
	local holder = Workspace.CurrentCamera
	self.cue = pieces:WaitForChild("Cue"):Clone()
	self.cue.Parent = holder
	self.guide = {
		line = pieces:WaitForChild("GuideLine"):Clone(),
		ghost = pieces:WaitForChild("GuideBall"):Clone(),
		after = pieces:WaitForChild("GuideLine"):Clone(),
	}
	for _, part in self.guide do
		part.Parent = holder
	end
	self:hideProps()
	return true
end

function PoolView:hideProps()
	if self.cue then
		self.cue:PivotTo(CFrame.new(0, -500, 0))
	end
	if self.guide then
		for _, part in self.guide do
			part.CFrame = CFrame.new(0, -500, 0)
		end
	end
end

function PoolView:restoreView()
	for part, before in self.hidden do
		if part.Parent then
			part.LocalTransparencyModifier = before
		end
	end
	table.clear(self.hidden)
end

function PoolView:clearView(height: number)
	local model = self.model :: Model
	local pivot = model:GetPivot()
	local bottom = P.BallHeight + P.ClearAbove
	local top = P.BallHeight + height
	local halfX, halfZ = P.FieldX + P.CameraMargin, P.FieldZ + P.CameraMargin
	local centre = pivot * CFrame.new(0, (bottom + top) / 2, 0)
	local box = Vector3.new(halfX * 2, top - bottom, halfZ * 2)
	local function consider(part: BasePart)
		if self.hidden[part] ~= nil or part:IsDescendantOf(model) or part.Transparency >= 1 then
			return
		end
		local size = part.Size
		if math.max(size.X, size.Y, size.Z) > P.ClearMaxSize then
			return
		end
		local cf = pivot:ToObjectSpace(part.CFrame)
		local h = size / 2
		local function reach(axis: string): number
			return math.abs(cf.XVector[axis]) * h.X
				+ math.abs(cf.YVector[axis]) * h.Y
				+ math.abs(cf.ZVector[axis]) * h.Z
		end
		local p = cf.Position
		if
			p.Y - reach("Y") >= bottom
			and p.Y - reach("Y") < top
			and math.abs(p.X) - reach("X") < halfX
			and math.abs(p.Z) - reach("Z") < halfZ
		then
			self.hidden[part] = part.LocalTransparencyModifier
			part.LocalTransparencyModifier = 1
		end
	end
	for _, part in Workspace:GetPartBoundsInBox(centre, box) do
		consider(part)
	end
	local place = pit()
	if place then
		for _, part in place:GetDescendants() do
			if part:IsA("BasePart") and not part.CanQuery then
				consider(part)
			end
		end
	end
end

function PoolView:setView(view)
	self.view = view
	Lighting:SetAttribute(FOCUS_ATTRIBUTE, if view then true else nil)
	local place = pit()
	local model = if view and place then place:FindFirstChild(view.model) else nil
	if model ~= self.model then
		self:restoreView()
		self.cleared = nil
	end
	self.model = model
	if not view or not view.active then
		self.pressing = false
		self.placed = nil
		self.sent = false
		self:hideProps()
		self.ctx.hud:setPower(nil)
		if self.cuePreview then
			self.cuePreview = nil
		end
	end
	if view and view.active then
		self.sent = false
	end
end

function PoolView:camera()
	local model = self.model
	if not model then
		return nil
	end
	local camera = Workspace.CurrentCamera
	local pivot = model:GetPivot()
	local half = math.tan(math.rad(P.CameraFov / 2))
	local size = camera.ViewportSize
	local top = self.ctx.hud:bottom()
	local free = math.max(size.Y - top - P.ScreenBottom, 1)
	local wide = math.max(size.X - P.ScreenSide * 2, 1)
	local perPixel = math.max(P.RailZ * 2 / free, P.RailX * 2 / wide)
	local halfView = perPixel * size.Y / 2
	local headroom = model:GetAttribute(HEADROOM_ATTRIBUTE)
	local height = if headroom then math.min(halfView / half, headroom) else halfView / half
	local fov = math.deg(math.atan(halfView / height)) * 2
	local lift = pivot.LookVector * perPixel * (top + free / 2 - size.Y / 2)
	if self.cleared ~= height then
		self.cleared = height
		self:clearView(height)
	end
	local centre = pivot.Position + pivot.UpVector * P.BallHeight
	return CFrame.fromMatrix(centre + lift + pivot.UpVector * height, pivot.RightVector, pivot.LookVector), fov
end

function PoolView:tableLocal(position: Vector2): Vector2?
	local model = self.model
	if not model then
		return nil
	end
	local pivot = model:GetPivot()
	local hit = Pointer.onPlane(position, (pivot * CFrame.new(0, P.BallHeight, 0)).Position, pivot.UpVector)
	if not hit then
		return nil
	end
	local here = pivot:PointToObjectSpace(hit)
	return Vector2.new(here.X, here.Z)
end

function PoolView:canAim(): boolean
	return self.view ~= nil and self.view.active and not self.sent and next(self.animating) == nil and self.model ~= nil
end

function PoolView:cueSpot(sim)
	if self.view.inHand then
		return self.placed or self.preview
	end
	local cue = sim.balls[0]
	return if cue.on then Vector2.new(cue.x, cue.z) else nil
end

function PoolView:unsteady(aim: Vector2): Vector2
	local sway = self.tipsy:sway()
	local angle = math.rad((sway.X + sway.Y) / 2 * P.AimSway)
	local cos, sin = math.cos(angle), math.sin(angle)
	return Vector2.new(aim.X * cos - aim.Y * sin, aim.X * sin + aim.Y * cos)
end

function PoolView:frame(dt: number)
	self.tipsy:step(dt)
	if not self:canAim() or not self:ensureProps() then
		return
	end
	local model = self.model :: Model
	local pivot = model:GetPivot()
	local sim = self:snapshot()
	local mouse = self.pointer and self:tableLocal(self.pointer)
	local parts = ballParts(model)
	if self.view.inHand and not self.placed and mouse then
		local x = math.clamp(mouse.X, -P.FieldX + R, P.FieldX - R)
		local z = math.clamp(mouse.Y, -P.FieldZ + R, P.FieldZ - R)
		if PoolSim.free(sim, x, z, 0) then
			self.preview = Vector2.new(x, z)
		end
		if self.preview and parts[0] then
			parts[0].CFrame = pivot
				* CFrame.new(self.preview.X, P.BallHeight, self.preview.Y)
				* parts[0].CFrame.Rotation
		end
		self:hideProps()
		return
	end
	local spot = self:cueSpot(sim)
	if not spot or not mouse then
		self:hideProps()
		return
	end
	if not self.pressing then
		local aim = mouse - spot
		if aim.Magnitude > 0.05 then
			self.aim = aim.Unit
		end
		self.power = 0
	else
		local pull = (mouse - self.pressAt).Magnitude
		self.power = math.clamp(pull / P.PullForFullPower, 0, 1)
	end
	local aim = self:unsteady(self.aim or Vector2.new(-1, 0))
	self.shotAim = aim
	self.ctx.hud:setPower(if self.pressing then self.power else nil)
	sim.balls[0].on = false
	local reach, hit = PoolSim.cast(sim, spot.X, spot.Y, aim.X, aim.Y)
	local up = P.BallHeight
	local from = pivot * Vector3.new(spot.X, up, spot.Y)
	local contact = Vector2.new(spot.X, spot.Y) + aim * reach
	local to = pivot * Vector3.new(contact.X, up, contact.Y)
	local guide = self.guide
	local length = (to - from).Magnitude
	guide.line.Size = Vector3.new(guide.line.Size.X, guide.line.Size.Y, math.max(length - R, 0.01))
	guide.line.CFrame = CFrame.lookAt(from:Lerp(to, 0.5), to)
	guide.ghost.CFrame = CFrame.new(to)
	if hit then
		local ball = sim.balls[hit]
		local out = (Vector2.new(ball.x, ball.z) - contact).Unit
		local a = pivot * Vector3.new(ball.x, up, ball.z)
		local b = pivot * Vector3.new(ball.x + out.X * P.GuideLength, up, ball.z + out.Y * P.GuideLength)
		guide.after.Size = Vector3.new(guide.after.Size.X, guide.after.Size.Y, P.GuideLength)
		guide.after.CFrame = CFrame.lookAt(a:Lerp(b, 0.5), b)
	else
		guide.after.CFrame = CFrame.new(0, -500, 0)
	end
	local back = P.CueGap + R + self.power * P.CuePullback
	local tip = pivot * Vector3.new(spot.X - aim.X * back, up, spot.Y - aim.Y * back)
	local axis = (
		pivot:VectorToWorldSpace(Vector3.new(aim.X, 0, aim.Y)) * math.cos(math.rad(P.CueTilt))
		- pivot.UpVector * math.sin(math.rad(P.CueTilt))
	).Unit
	local side = axis:Cross(pivot.UpVector).Unit
	self.cue:PivotTo(CFrame.fromMatrix(tip - axis * P.CueLength, side, axis))
end

function PoolView:input(kind: string, position: Vector2?)
	if position then
		self.pointer = position
	end
	if not self:canAim() then
		return
	end
	if kind == "Press" then
		if self.view.inHand and not self.placed then
			if self.preview then
				self.placed = self.preview
			end
			return
		end
		local here = self.pointer and self:tableLocal(self.pointer)
		if here then
			self.pressing = true
			self.pressAt = here
		end
	elseif kind == "Release" and self.pressing then
		self.pressing = false
		self.ctx.hud:setPower(nil)
		if self.power >= P.MinPower and self.shotAim then
			local spot = self.placed
			self.sent = true
			self:hideProps()
			self.ctx.send("Shoot", {
				dx = self.shotAim.X,
				dz = self.shotAim.Y,
				power = self.power,
				cx = spot and spot.X,
				cz = spot and spot.Y,
			})
		end
	elseif kind == "Pause" then
		self.pressing = false
		self.ctx.hud:setPower(nil)
	elseif kind == "Cancel" then
		if self.pressing then
			self.pressing = false
			self.ctx.hud:setPower(nil)
		elseif self.view.inHand then
			self.placed = nil
		end
	end
end

function PoolView:play(payload)
	if payload.kind ~= "PoolShot" then
		return
	end
	local place = pit()
	local model = place and place:FindFirstChild(payload.model)
	if not model then
		return
	end
	self:hideProps()
	local sim = PoolSim.new(PoolSim.unpack(payload.start))
	PoolSim.strike(sim, payload.vx, payload.vz)
	local token = {}
	self.animating[model] = token
	local parts = ballParts(model)
	local pivot = model:GetPivot()
	local function at(x: number, z: number): Vector3
		return pivot * Vector3.new(x, P.BallHeight, z)
	end
	local struck = Vector2.new(payload.vx, payload.vz).Magnitude
	GameSounds.play("PoolStrike", at(sim.balls[0].x, sim.balls[0].z), struck / SoundConfig.StrikeSpeed)
	sim.heard = function(kind: string, x: number, z: number, speed: number)
		GameSounds.play(`Pool{kind}`, at(x, z), speed / SoundConfig[`{kind}Speed`])
	end
	local done = 0
	local acc = 0
	local connection
	connection = RunService.RenderStepped:Connect(function(dt)
		if self.animating[model] ~= token then
			connection:Disconnect()
			return
		end
		acc += dt
		while acc >= P.Step and sim.moving and sim.time < P.MaxSeconds do
			PoolSim.step(sim, P.Step)
			acc -= P.Step
		end
		for k = 0, 15 do
			local ball = sim.balls[k]
			local part = parts[k]
			if part and ball.on then
				part.CFrame = pivot * CFrame.new(ball.x, P.BallHeight, ball.z) * ball.rot
			end
		end
		while done < #sim.pocketed do
			done += 1
			local event = sim.pocketed[done]
			local part = parts[event.ball]
			local pocket = P.Pockets[event.pocket]
			GameSounds.play("PoolPocket", at(pocket[1], pocket[2]))
			if part then
				local goal = pivot * CFrame.new(pocket[1], P.PocketHeight, pocket[2]) * sim.balls[event.ball].rot
				TweenService
					:Create(
						part,
						TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
						{ CFrame = goal }
					)
					:Play()
			end
		end
		if not sim.moving or sim.time >= P.MaxSeconds then
			self.animating[model] = nil
			connection:Disconnect()
		end
	end)
end

function PoolView:stop()
	self:setView(nil)
	if self.cue then
		self.cue:Destroy()
		self.cue = nil
	end
	if self.guide then
		for _, part in self.guide do
			part:Destroy()
		end
		self.guide = nil
	end
end

return PoolView
