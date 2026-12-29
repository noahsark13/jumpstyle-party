--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party"))

local Ribbon = require(script.Parent:WaitForChild("Ribbon"))

local Look = Config.Look
local BLACK = Color3.new()
local WHITE = Color3.new(1, 1, 1)
local ENDS = 2

type Flame = {
	pieces: { BasePart },
	marks: { Attachment },
	coat: Color3,
	stuff: Enum.Material,
	hot: number,
	seed: number,
	flame: Attachment?,
	ribbon: any,
}
export type Sparkler = { hands: { [string]: Model }, grip: BasePart, flames: { Flame } }

local Sparkler = {}

local props = ReplicatedStorage:WaitForChild("PartyProps")

local function readFlames(id: string, model: Model): { Flame }
	local grip = model.PrimaryPart :: BasePart
	local flames = {}
	for index, key in Config.Items[id].Flames do
		local pieces = {}
		local marks = { grip:FindFirstChild(`{key}0`) :: Attachment }
		while model:FindFirstChild(`{key}{#pieces + 1}`) do
			table.insert(pieces, model:FindFirstChild(`{key}{#pieces + 1}`) :: BasePart)
			table.insert(marks, grip:FindFirstChild(`{key}{#pieces}`) :: Attachment)
		end
		local flame: Flame = {
			pieces = pieces,
			marks = marks,
			coat = pieces[1].Color,
			stuff = pieces[1].Material,
			hot = 0,
			seed = index,
			flame = nil,
			ribbon = nil,
		}
		table.insert(flames, flame)
	end
	return flames
end

function Sparkler.new(id: string): Sparkler
	local model = props:WaitForChild(Config.Items[id].Model):Clone()
	return { hands = { Right = model }, grip = model.PrimaryPart :: BasePart, flames = readFlames(id, model) }
end

local function tint(sequence: ColorSequence, color: Color3): ColorSequence
	local keys = {}
	for _, key in sequence.Keypoints do
		local _, _, level = key.Value:ToHSV()
		local hot = color:Lerp(WHITE, Look.hotWhite * (1 - key.Time))
		table.insert(keys, ColorSequenceKeypoint.new(key.Time, BLACK:Lerp(hot, level)))
	end
	return ColorSequence.new(keys)
end

local function light(sparkler: Sparkler, flame: Flame, color: Color3?): Attachment
	local spark = props:WaitForChild("Flame"):Clone() :: Attachment
	if color then
		for _, piece in spark:GetChildren() do
			if piece:IsA("ParticleEmitter") and piece.LightEmission > 0 then
				piece.Color = tint(piece.Color, color)
			elseif piece:IsA("Light") then
				piece.Color = color
			end
		end
	end
	spark.Parent = sparkler.grip
	local fizz = spark:FindFirstChild("Fizz") :: Sound
	fizz:Play()
	flame.flame = spark
	flame.ribbon = Ribbon.new(sparkler.grip, "Ribbon", color)
	return spark
end

local function heat(flame: Flame, index: number, color: Color3?)
	if flame.hot == index then
		return
	end
	local last = flame.pieces[flame.hot]
	if last then
		last.Material = flame.stuff
		last.Color = flame.coat
	end
	local piece = flame.pieces[index]
	piece.Material = Enum.Material.Neon
	piece.Color = color or Look.ember
	flame.hot = index
end

local function along(seconds: number?): number
	if not seconds then
		return 0
	end
	local lap = Workspace:GetServerTimeNow() / seconds % ENDS
	return if lap > 1 then ENDS - lap else lap
end

function Sparkler.burn(sparkler: Sparkler, id: string)
	local info = Config.Items[id]
	for _, flame in sparkler.flames do
		local spark = flame.flame or light(sparkler, flame, info.Color)
		local reached = along(info.LapSeconds) * #flame.pieces
		local index = math.min(math.floor(reached) + 1, #flame.pieces)
		heat(flame, index, info.Color)
		spark.Position = flame.marks[index].Position:Lerp(flame.marks[index + 1].Position, reached - index + 1)
		Ribbon.move(flame.ribbon, spark.WorldPosition)
		local lamp = spark:FindFirstChild("Light") :: PointLight
		local full = lamp:GetAttribute("Full") :: number
		lamp.Brightness = full * (1 - Look.flicker * math.noise(os.clock() * Look.flickerRate, flame.seed))
	end
end

function Sparkler.show(id: string, view: ViewportFrame, place: CFrame)
	local info = Config.Items[id]
	local model = props:WaitForChild(info.Model):Clone()
	for _, flame in readFlames(id, model) do
		local index = if info.LapSeconds then #flame.pieces // 2 else 1
		heat(flame, index, info.Shine)
		local burst = props:WaitForChild("Burst"):Clone()
		for _, spike in burst:GetChildren() do
			spike.Color = info.Shine:Lerp(WHITE, spike:GetAttribute("White"))
		end
		burst:ScaleTo(info.Burst)
		burst:PivotTo(CFrame.new(flame.marks[index].Position))
		burst.Parent = model
	end
	model:PivotTo(place)
	model.Parent = view
end

return Sparkler
