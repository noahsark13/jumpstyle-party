local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("NeonSigns"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))
local StutterDips = require(script.Parent:WaitForChild("StutterDips"))
local Hum = Config.Hum
local Stutter = Config.Stutter

local SIGN_TAG = "NeonSign"
local BLACK = Color3.new()

type Letter = { part: BasePart, color: Color3 }
type Sign = {
	model: Model,
	letters: { Letter },
	lights: { [Light]: number },
	seed: number,
	resting: boolean,
	nextStutter: number,
	stutterEnds: number,
	stuttering: Letter?,
	dips: { StutterDips.Dip },
	connections: { RBXScriptConnection },
}

local signs: { [Instance]: Sign } = {}
local random = Random.new()

local function addPiece(sign: Sign, piece: Instance)
	if piece:IsA("BasePart") and piece.Material == Enum.Material.Neon then
		table.insert(sign.letters, { part = piece, color = piece.Color })
	elseif piece:IsA("Light") then
		sign.lights[piece] = piece.Brightness
	end
end

local function removePiece(sign: Sign, piece: Instance)
	if piece:IsA("Light") then
		sign.lights[piece] = nil
		return
	end
	for index, letter in sign.letters do
		if letter.part == piece then
			table.remove(sign.letters, index)
			break
		end
	end
	if sign.stuttering and sign.stuttering.part == piece then
		sign.stuttering = nil
	end
end

local function addSign(model: Instance)
	if signs[model] or not model:IsA("Model") or not model:IsDescendantOf(Workspace) then
		return
	end
	local sign: Sign = {
		model = model,
		letters = {},
		lights = {},
		seed = random:NextNumber(0, 1000),
		resting = true,
		nextStutter = os.clock() + random:NextNumber(0, Stutter.MostGapSeconds),
		stutterEnds = 0,
		stuttering = nil,
		dips = {},
		connections = {},
	}
	signs[model] = sign
	for _, piece in model:GetDescendants() do
		addPiece(sign, piece)
	end
	table.insert(
		sign.connections,
		model.DescendantAdded:Connect(function(piece)
			addPiece(sign, piece)
		end)
	)
	table.insert(
		sign.connections,
		model.DescendantRemoving:Connect(function(piece)
			removePiece(sign, piece)
		end)
	)
end

local function removeSign(model: Instance)
	local sign = signs[model]
	if not sign then
		return
	end
	signs[model] = nil
	for _, connection in sign.connections do
		connection:Disconnect()
	end
end

local function rest(sign: Sign)
	if sign.resting then
		return
	end
	sign.resting = true
	for _, letter in sign.letters do
		letter.part.Color = letter.color
	end
	for light, brightness in sign.lights do
		light.Brightness = brightness
	end
end

local function stepStutter(sign: Sign, now: number)
	if sign.stuttering then
		if now >= sign.stutterEnds then
			sign.stuttering = nil
			sign.nextStutter = now + random:NextNumber(Stutter.LeastGapSeconds, Stutter.MostGapSeconds)
		end
	elseif now >= sign.nextStutter and #sign.letters > 0 then
		sign.stuttering = sign.letters[random:NextInteger(1, #sign.letters)]
		sign.dips = StutterDips.new(Stutter, random, now)
		sign.stutterEnds = sign.dips[#sign.dips].at + Stutter.SettledSeconds
	end
end

local function waver(seed: number, now: number): number
	return math.clamp(math.noise(now * Hum.Speed, seed), -0.5, 0.5)
end

local function draw(sign: Sign, now: number, flashing: boolean)
	sign.resting = false
	if flashing then
		stepStutter(sign, now)
	else
		sign.stuttering = nil
	end

	local level = 1 + Hum.Depth * waver(sign.seed, now)
	for _, letter in sign.letters do
		local shown = if letter == sign.stuttering then level * StutterDips.level(sign.dips, now) else level
		letter.part.Color = BLACK:Lerp(letter.color, shown)
	end
	for light, brightness in sign.lights do
		light.Brightness = brightness * level
	end
end

CollectionService:GetInstanceAddedSignal(SIGN_TAG):Connect(addSign)
CollectionService:GetInstanceRemovedSignal(SIGN_TAG):Connect(removeSign)
for _, model in CollectionService:GetTagged(SIGN_TAG) do
	addSign(model)
end

RunService.PreRender:Connect(function()
	local now = os.clock()
	local flashing = PlayerSettings.get("FlashingLights")
	local eye = Workspace.CurrentCamera.CFrame.Position
	for _, sign in signs do
		if (sign.model:GetPivot().Position - eye).Magnitude <= Config.Reach then
			draw(sign, now, flashing)
		else
			rest(sign)
		end
	end
end)
