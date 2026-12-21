local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LightingConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lighting"))
local LightingTypes = require(ReplicatedStorage:WaitForChild("Lighting"):WaitForChild("LightingTypes"))
local Config = LightingConfig.Atmosphere
local SmokeFog = Config.SmokeFog
local lightingEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_Lighting")

local INDOOR_ZONE_TAG = "IndoorZone"
local HAZE_TAG = "ClubHaze"
local APPLY_EPSILON = 0.002
local FOCUS_ATTRIBUTE = "GameFocus"

local grade = Lighting:WaitForChild("ClubGrade") :: ColorCorrectionEffect
local bloom = Lighting:WaitForChild("Bloom") :: BloomEffect

local controls = LightingTypes.defaultControls()

local zones: { BasePart } = {}
local hazeRates: { [ParticleEmitter]: number } = {}

local indoor = 0
local smoke = 0
local lit = 1
local focus = 0
local tint = SmokeFog.LitColor
local applied = { indoor = -1, smoke = -1, lit = -1, focus = -1, tint = Color3.new() }

lightingEvent.OnClientEvent:Connect(function(packet)
	if type(packet) ~= "table" or packet.kind ~= "state" then
		return
	end
	if packet.controls then
		controls = packet.controls
	end
end)

local function addZone(instance: Instance)
	if instance:IsA("BasePart") and not table.find(zones, instance) then
		table.insert(zones, instance)
	end
end

local function removeZone(instance: Instance)
	local index = table.find(zones, instance :: BasePart)
	if index then
		table.remove(zones, index)
	end
end

local function addHaze(instance: Instance)
	if instance:IsA("ParticleEmitter") and hazeRates[instance] == nil then
		hazeRates[instance] = instance.Rate
		applied.smoke = -1
	end
end

local function removeHaze(instance: Instance)
	hazeRates[instance :: ParticleEmitter] = nil
end

local function distanceOutside(position: Vector3): number
	local nearest = math.huge
	for _, zone in zones do
		local offset = zone.CFrame:PointToObjectSpace(position)
		local half = zone.Size / 2
		local outside = Vector3.new(
			math.max(math.abs(offset.X) - half.X, 0),
			math.max(math.abs(offset.Y) - half.Y, 0),
			math.max(math.abs(offset.Z) - half.Z, 0)
		)
		nearest = math.min(nearest, outside.Magnitude)
	end
	return nearest
end

local function paletteTint(): Color3
	local palette = LightingTypes.Palettes[controls.paletteIndex] or LightingTypes.Palettes[1]
	local r, g, b = 0, 0, 0
	for _, color in palette.colors do
		r += color.R
		g += color.G
		b += color.B
	end
	local scale = SmokeFog.PaletteLevel / #palette.colors
	return SmokeFog.LitColor:Lerp(Color3.new(r * scale, g * scale, b * scale), SmokeFog.PaletteTint)
end

local function anyGroupOn(): boolean
	for _, group in controls.groups do
		if group.on then
			return true
		end
	end
	return false
end

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function ease(current: number, target: number, deltaTime: number, seconds: number): number
	local eased = current + (target - current) * (1 - math.exp(-deltaTime / seconds))
	if math.abs(target - eased) < APPLY_EPSILON then
		return target
	end
	return eased
end

local function colorDistance(a: Color3, b: Color3): number
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B)
end

local function apply()
	applied.indoor = indoor
	applied.smoke = smoke
	applied.lit = lit
	applied.focus = focus
	applied.tint = tint

	local inside = Config.Indoor
	local outside = Config.Outdoor
	local fogged = smoke * indoor

	local clearDensity = mix(1 / outside.FogEnd, 1 / inside.FogEnd, indoor)
	Lighting.FogEnd = 1 / mix(clearDensity, 1 / SmokeFog.FogEnd, fogged)
	Lighting.FogColor = outside.FogColor:Lerp(inside.FogColor, indoor):Lerp(SmokeFog.DarkColor:Lerp(tint, lit), fogged)
	Lighting.ExposureCompensation = mix(outside.Exposure, inside.Exposure, indoor)

	grade.Brightness = mix(outside.GradeBrightness, inside.GradeBrightness, indoor)
	grade.Contrast = mix(outside.GradeContrast, inside.GradeContrast, indoor)
	grade.Saturation = mix(outside.GradeSaturation, inside.GradeSaturation, indoor)
	grade.TintColor = outside.GradeTint:Lerp(inside.GradeTint, indoor)
	local Focus = Config.Focus
	bloom.Intensity = mix(mix(outside.BloomIntensity, inside.BloomIntensity, indoor), Focus.BloomIntensity, focus)
	bloom.Threshold = mix(mix(outside.BloomThreshold, inside.BloomThreshold, indoor), Focus.BloomThreshold, focus)

	local rateScale = 1 + Config.Haze.SmokeRateBoost * smoke
	for emitter, rate in hazeRates do
		emitter.Rate = rate * rateScale
	end
end

for _, instance in CollectionService:GetTagged(INDOOR_ZONE_TAG) do
	addZone(instance)
end
CollectionService:GetInstanceAddedSignal(INDOOR_ZONE_TAG):Connect(addZone)
CollectionService:GetInstanceRemovedSignal(INDOOR_ZONE_TAG):Connect(removeZone)

for _, instance in CollectionService:GetTagged(HAZE_TAG) do
	addHaze(instance)
end
CollectionService:GetInstanceAddedSignal(HAZE_TAG):Connect(addHaze)
CollectionService:GetInstanceRemovedSignal(HAZE_TAG):Connect(removeHaze)

RunService.RenderStepped:Connect(function(deltaTime: number)
	local indoorTarget = 0
	if #zones > 0 then
		local distance = distanceOutside(Workspace.CurrentCamera.CFrame.Position)
		indoorTarget = 1 - math.clamp(distance / Config.FadeDistance, 0, 1)
	end
	indoor = ease(indoor, indoorTarget, deltaTime, Config.SmoothingSeconds)

	local level = LightingTypes.smokeLevel(controls, Workspace:GetServerTimeNow(), LightingConfig.Smoke)
	smoke = ease(smoke, level, deltaTime, SmokeFog.LevelSmoothingSeconds)

	lit = ease(lit, if anyGroupOn() then 1 else 0, deltaTime, Config.SmoothingSeconds)
	local focusTarget = if Lighting:GetAttribute(FOCUS_ATTRIBUTE) then 1 else 0
	focus = ease(focus, focusTarget, deltaTime, Config.Focus.Seconds)
	tint = tint:Lerp(paletteTint(), 1 - math.exp(-deltaTime / SmokeFog.ColorSmoothingSeconds))

	if
		math.abs(indoor - applied.indoor) >= APPLY_EPSILON
		or math.abs(smoke - applied.smoke) >= APPLY_EPSILON
		or math.abs(lit - applied.lit) >= APPLY_EPSILON
		or math.abs(focus - applied.focus) >= APPLY_EPSILON
		or (focus == focusTarget and focus ~= applied.focus)
		or colorDistance(tint, applied.tint) >= APPLY_EPSILON
		or (indoor == indoorTarget and indoor ~= applied.indoor)
		or (smoke == level and smoke ~= applied.smoke)
	then
		apply()
	end
end)
