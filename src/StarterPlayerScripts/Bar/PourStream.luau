--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending")).Stream

local SHORTEST = 0.01

export type Liquid = { color: Color3, clear: boolean?, sparkling: boolean? }
type Fall = { distance: number, speed: number }
type Stream = {
	part: BasePart,
	top: Attachment,
	bottom: Attachment,
	body: Beam,
	beams: { Beam },
	width: number,
	from: Vector3,
	to: Vector3,
	color: Color3?,
	head: Fall,
	tail: Fall,
	wanted: boolean,
	closing: boolean,
}

local PourStream = {}

local template = ReplicatedStorage:WaitForChild("Barware"):WaitForChild("Parts"):WaitForChild("Pour")
local effects = Instance.new("Folder")
effects.Name = "BarEffects"
effects.Parent = Workspace

local streams: { [any]: Stream } = {}

local function open(from: Vector3, to: Vector3, width: number): Stream
	local part = template:Clone()
	local top = part:FindFirstChild("Top") :: Attachment
	local bottom = part:FindFirstChild("Bottom") :: Attachment
	local body = part:FindFirstChild("Body") :: Beam
	local beams = {}
	for _, beam in part:GetChildren() do
		if beam:IsA("Beam") then
			table.insert(beams, beam)
		end
	end
	return {
		part = part,
		top = top,
		bottom = bottom,
		body = body,
		beams = beams,
		width = width,
		from = from,
		to = to,
		color = nil,
		head = { distance = 0, speed = Config.startSpeed },
		tail = { distance = 0, speed = Config.startSpeed },
		wanted = true,
		closing = false,
	}
end

local function close(owner: any)
	local stream = streams[owner]
	streams[owner] = nil
	if stream then
		stream.part:Destroy()
	end
end

local function drop(fall: Fall, length: number, dt: number)
	fall.speed += Config.gravity * dt
	fall.distance = math.min(length, fall.distance + fall.speed * dt)
end

local function draw(stream: Stream, path: Vector3)
	local eye = (Workspace.CurrentCamera :: Camera).CFrame.Position
	local away = stream.from - eye
	local shrink = math.max(Config.nearest, 1 - Config.inFront / away.Magnitude)
	local start = eye + away * shrink
	local along = path.Unit * shrink
	stream.part.CFrame = CFrame.new(start)
	stream.top.WorldPosition = start + along * stream.tail.distance
	stream.bottom.WorldPosition = start + along * stream.head.distance
	for _, beam in stream.beams do
		beam.Width0 = stream.width * shrink
		beam.Width1 = stream.width * shrink * Config.taper
	end
end

function PourStream.flow(owner: any, from: Vector3, to: Vector3, liquid: Liquid, width: number)
	if from.Y - to.Y < SHORTEST then
		return
	end
	local stream = streams[owner]
	if stream and stream.closing then
		close(owner)
		stream = nil
	end
	if not stream then
		stream = open(from, to, width)
		streams[owner] = stream
	end
	stream.wanted = true
	stream.from = from
	stream.to = to
	if stream.color ~= liquid.color then
		stream.color = liquid.color
		stream.body.Color = ColorSequence.new(liquid.color)
		stream.body.Transparency = NumberSequence.new(if liquid.clear then Config.clearness else 0)
		stream.body.LightEmission = if liquid.sparkling then Config.glow else 0
	end
end

function PourStream.step(dt: number)
	for owner, stream in streams do
		local path = stream.to - stream.from
		local length = path.Magnitude
		stream.closing = not stream.wanted
		stream.wanted = false
		drop(stream.head, length, dt)
		if stream.closing then
			drop(stream.tail, length, dt)
			if stream.tail.distance >= length then
				close(owner)
				continue
			end
		end
		draw(stream, path)
		if not stream.part.Parent then
			stream.part.Parent = effects
		end
	end
end

return PourStream
