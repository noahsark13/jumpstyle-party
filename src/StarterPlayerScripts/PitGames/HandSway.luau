local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Pointer = require(script.Parent.Pointer)
local S = require(ReplicatedStorage.Config.PitGames).Darts.Sway

local TAU = math.pi * 2

local random = Random.new()

local HandSway = {}
HandSway.__index = HandSway

function HandSway.new()
	return setmetatable({
		clock = random:NextNumber(0, 1000),
		breath = random:NextNumber(0, TAU),
		focus = 0,
		strain = 0,
		rush = 0,
		pace = 0,
		goal = Vector2.zero,
		slip = Vector2.zero,
		untilFix = 0,
		arm = Vector2.zero,
		speed = Vector2.zero,
	}, HandSway)
end

function HandSway:correct()
	local miss = random:NextNumber(S.Overshoot[1], S.Overshoot[2])
	local angle = random:NextNumber(0, TAU)
	self.goal = self.goal * miss
	self.slip = Vector2.new(math.cos(angle), math.sin(angle) - S.Sag)
		* random:NextNumber(S.SlipSpeed[1], S.SlipSpeed[2])
	self.untilFix = random:NextNumber(S.FixGap[1], S.FixGap[2])
end

function HandSway:step(delta: number, holding: boolean, moved: number)
	local dt = math.min(delta, S.LongestStep)
	self.pace += (moved / delta - self.pace) * (1 - math.exp(-delta / S.PaceSeconds))
	local quick = math.clamp((self.pace - S.RushFrom) / (S.RushFull - S.RushFrom), 0, 1)
	local most = S.RushMicro + (1 - S.RushMicro) * quick
	local settled = self.rush * math.exp(-dt / S.RushSettle)
	self.rush = math.max(settled, math.min(settled + moved, most))
	self.clock += dt
	if holding then
		self.focus += (1 - self.focus) * (1 - math.exp(-dt / S.FocusSeconds))
		self.strain = math.min(self.strain + dt / S.StrainSeconds, 1)
	else
		local left = math.exp(-dt / S.RecoverSeconds)
		self.focus *= left
		self.strain *= left
	end
	self.breath += dt / S.BreathSeconds * TAU
	self.untilFix -= dt
	if self.untilFix <= 0 then
		self:correct()
	end
	self.goal += self.slip * dt
	local pull = (self.goal - self.arm) * S.Stiffness - self.speed * S.Damping
	self.speed += pull * dt
	self.arm += self.speed * dt
end

function HandSway:offset(): Vector2
	local clock = self.clock
	local swell = math.sin(self.breath)
	local breath = Vector2.new(swell * S.BreathSide, swell) * S.Breath
	local flutter = 0.5 + 0.5 * Pointer.drift(clock, S.FlutterSeconds, 5.5)
	local shake = S.Tremor * (0.35 + 0.65 * flutter)
	local tremor = Vector2.new(Pointer.drift(clock, S.TremorSeconds, 17.3), Pointer.drift(clock, S.TremorSeconds, 58.1))
		* shake
	return ((self.arm + breath) * S.Full + tremor) * self.strain ^ S.StrainCurve
end

function HandSway:spread(): number
	return math.clamp(1 - self.focus + self.rush, 0, 1)
end

return HandSway
