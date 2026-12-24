local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("FailingTubes"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))

local TUBE_TAG = "FailingTube"
local NAME_ATTRIBUTE = "Tube"

type Circuit = {
	glass: { [BasePart]: Color3 },
	lights: { [Light]: number },
	nextBurst: number,
	burstEnds: number,
	nextJump: number,
	wasDim: boolean,
	shown: number,
}

local circuits: { [string]: Circuit } = {}
local random = Random.new()

local function circuitOf(name: string): Circuit
	local circuit = circuits[name]
	if not circuit then
		circuit = {
			glass = {},
			lights = {},
			nextBurst = os.clock() + random:NextNumber(0, Config.MostGapSeconds),
			burstEnds = 0,
			nextJump = 0,
			wasDim = false,
			shown = 1,
		}
		circuits[name] = circuit
	end
	return circuit
end

local function add(part: Instance)
	if not part:IsA("BasePart") or not part:IsDescendantOf(Workspace) then
		return
	end
	local circuit = circuitOf(part:GetAttribute(NAME_ATTRIBUTE))
	if part.Material == Enum.Material.Neon then
		circuit.glass[part] = circuit.glass[part] or part.Color
	end
	local light = part:FindFirstChildWhichIsA("Light")
	if light then
		circuit.lights[light] = circuit.lights[light] or light.Brightness
	end
end

local function remove(part: Instance)
	local circuit = circuits[part:GetAttribute(NAME_ATTRIBUTE)]
	if not circuit then
		return
	end
	circuit.glass[part :: BasePart] = nil
	for light in circuit.lights do
		if light.Parent == nil or light.Parent == part then
			circuit.lights[light] = nil
		end
	end
end

local function show(circuit: Circuit, level: number)
	if circuit.shown == level then
		return
	end
	circuit.shown = level
	for part, color in circuit.glass do
		part.Color =
			Color3.new(math.min(color.R * level, 1), math.min(color.G * level, 1), math.min(color.B * level, 1))
	end
	for light, brightness in circuit.lights do
		light.Brightness = brightness * level
	end
end

local function jump(circuit: Circuit, now: number)
	local burst = Config.Burst
	local hold = random:NextNumber(burst.LeastHoldSeconds, burst.MostHoldSeconds)
	local level
	if not circuit.wasDim then
		level = random:NextNumber(Config.Dim.Least, Config.Dim.Most)
		circuit.wasDim = true
	else
		level = if random:NextNumber() < Config.Bright.Chance
			then random:NextNumber(Config.Bright.Least, Config.Bright.Most)
			else 1
		circuit.wasDim = false
	end
	circuit.nextJump = now + hold
	show(circuit, level)
end

local function step(circuit: Circuit, now: number)
	if now >= circuit.nextBurst then
		local burst = Config.Burst
		circuit.burstEnds = now + random:NextNumber(burst.LeastSeconds, burst.MostSeconds)
		circuit.nextBurst = circuit.burstEnds + random:NextNumber(Config.LeastGapSeconds, Config.MostGapSeconds)
		circuit.nextJump = now
		circuit.wasDim = false
	end
	if now >= circuit.burstEnds then
		show(circuit, 1)
	elseif now >= circuit.nextJump then
		jump(circuit, now)
	end
end

local function isNear(circuit: Circuit, eye: Vector3): boolean
	for part in circuit.glass do
		if (part.Position - eye).Magnitude <= Config.Reach then
			return true
		end
	end
	return false
end

CollectionService:GetInstanceAddedSignal(TUBE_TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(TUBE_TAG):Connect(remove)
for _, part in CollectionService:GetTagged(TUBE_TAG) do
	add(part)
end

RunService.PreRender:Connect(function()
	local now = os.clock()
	local flashing = PlayerSettings.get("FlashingLights")
	local eye = Workspace.CurrentCamera.CFrame.Position
	for _, circuit in circuits do
		if flashing and isNear(circuit, eye) then
			step(circuit, now)
		else
			show(circuit, 1)
		end
	end
end)
