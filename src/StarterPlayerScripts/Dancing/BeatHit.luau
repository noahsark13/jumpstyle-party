local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BeatClock = require(script.Parent.BeatClock)
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Dances")).BeatHit

local JOINTS = {
	{ part = "UpperTorso", joint = "Waist", angle = math.rad(Config.WaistDegrees) },
	{ part = "Head", joint = "Neck", angle = math.rad(Config.NeckDegrees) },
}

type Dancer = { markedAt: number, weight: number }

local BeatHit = {}

local dancers: { [Model]: Dancer } = {}
local animated = false

function BeatHit.mark(character: Model)
	local dancer = dancers[character]
	if dancer then
		dancer.markedAt = os.clock()
	else
		dancers[character] = { markedAt = os.clock(), weight = 0 }
	end
end

local function strength(beat: number): number
	local along = beat % 1
	local rise = 1 - Config.Attack
	if along > rise then
		return math.sin((along - rise) / Config.Attack * math.pi / 2)
	end
	return (1 - along / rise) ^ 2
end

local function bend(character: Model, amount: number)
	for _, info in JOINTS do
		local part = character:FindFirstChild(info.part)
		local joint: any = part and part:FindFirstChild(info.joint)
		if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
			joint.Transform *= CFrame.Angles(-info.angle * amount, 0, 0)
		end
	end
end

RunService.PreAnimation:Connect(function()
	animated = true
end)

RunService.PreSimulation:Connect(function(dt)
	if not animated then
		return
	end
	animated = false
	local bpm, beat = BeatClock.read()
	local hit = if bpm then strength(beat) else 0
	local step = dt / Config.FadeSeconds
	local now = os.clock()
	for character, dancer in dancers do
		local dancing = character.Parent ~= nil and now - dancer.markedAt < Config.HoldSeconds
		dancer.weight = math.clamp(dancer.weight + (if dancing then step else -step), 0, 1)
		if dancer.weight == 0 and not dancing then
			dancers[character] = nil
		elseif hit > 0 then
			bend(character, hit * dancer.weight)
		end
	end
end)

return BeatHit
