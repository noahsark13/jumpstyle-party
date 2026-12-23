local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))
local Pointer = require(script.Parent.Pointer)
local T = require(ReplicatedStorage.Config.PitGames).Pong.Tipsy

local STILL = 0.005
local TAU = math.pi * 2

local random = Random.new()

local Tipsy = {}
Tipsy.__index = Tipsy

function Tipsy.new()
	return setmetatable({
		share = 0,
		clock = random:NextNumber(0, 1000),
		phase = 0,
	}, Tipsy)
end

function Tipsy:step(dt: number, drunk: number)
	local goal = math.clamp((drunk - T.FreeCups) / (T.FullCups - T.FreeCups), 0, 1) ^ T.Curve
	self.share += (goal - self.share) * (1 - math.exp(-dt * T.Ease))
	if goal == 0 and self.share < STILL then
		self.share = 0
	end
	self.clock += dt
end

function Tipsy:aim(): Vector2
	local clock = self.clock * TAU
	return Vector2.new(math.sin(clock / T.SwaySeconds[1]), math.sin(clock / T.SwaySeconds[2])) * T.AimSway * self.share
end

function Tipsy:camera(): CFrame
	if GuiService.ReducedMotionEnabled or not PlayerSettings.get("CameraMovement") then
		return CFrame.identity
	end
	local clock = self.clock
	return CFrame.Angles(
		math.rad(Pointer.drift(clock, T.CameraSeconds, 51.7) * T.CameraTurn * self.share),
		math.rad(Pointer.drift(clock, T.CameraSeconds, 63.1) * T.CameraTurn * self.share),
		math.rad(Pointer.drift(clock, T.CameraSeconds, 77.5) * T.CameraRoll * self.share)
	)
end

function Tipsy:blur(): number
	local pulse = 0.5 + 0.5 * math.sin(self.clock / T.BlurSeconds * TAU)
	return T.Blur * (T.BlurLow + (1 - T.BlurLow) * pulse) * self.share
end

function Tipsy:startBar()
	self.phase = 0
end

function Tipsy:bar(dt: number, period: number)
	local rate = 1 + Pointer.drift(self.clock, T.BarSeconds, 91.3) * T.BarSwing * self.share
	self.phase += dt / period * rate
end

return Tipsy
