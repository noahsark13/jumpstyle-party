local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party")).Ribbon

local WHITE = Color3.new(1, 1, 1)

type Layer = { trail: Trail, first: Attachment, last: Attachment, half: number }
export type Ribbon = { layers: { Layer }, at: Vector3?, along: Vector3, movedAt: number }

local Ribbon = {}

local props = ReplicatedStorage:WaitForChild("PartyProps")

function Ribbon.new(holder: BasePart, look: string, color: Color3?): Ribbon
	local layers = {}
	for _, piece in props:WaitForChild(look):Clone():GetChildren() do
		piece.Parent = holder
		if piece:IsA("Trail") then
			if color then
				local hot = color:Lerp(WHITE, piece:GetAttribute("White"))
				piece.Color = ColorSequence.new(hot, color)
			end
			table.insert(layers, {
				trail = piece,
				first = piece.Attachment0,
				last = piece.Attachment1,
				half = piece:GetAttribute("Half"),
			})
		end
	end
	return { layers = layers, at = nil, along = Vector3.zero, movedAt = os.clock() }
end

local function follow(ribbon: Ribbon, target: Vector3, along: Vector3): (Vector3, Vector3)
	local now = os.clock()
	local at = ribbon.at
	if not at or (target - at).Magnitude > Config.snap then
		at = target
		for _, layer in ribbon.layers do
			layer.trail:Clear()
		end
	else
		local alpha = 1 - math.exp(-(now - ribbon.movedAt) * Config.follow)
		at = at:Lerp(target, alpha)
		along = ribbon.along:Lerp(along, alpha)
	end
	ribbon.at = at
	ribbon.along = along
	ribbon.movedAt = now
	return at, along
end

function Ribbon.move(ribbon: Ribbon, target: Vector3)
	local at = follow(ribbon, target, Vector3.zero)
	for _, layer in ribbon.layers do
		layer.first.WorldPosition = at + Vector3.yAxis * layer.half
		layer.last.WorldPosition = at - Vector3.yAxis * layer.half
	end
end

function Ribbon.sweep(ribbon: Ribbon, tip: Vector3, base: Vector3)
	local at, along = follow(ribbon, base, tip - base)
	for _, layer in ribbon.layers do
		layer.first.WorldPosition = at + along
		layer.last.WorldPosition = at
	end
end

function Ribbon.destroy(ribbon: Ribbon)
	for _, layer in ribbon.layers do
		layer.trail:Destroy()
		layer.first:Destroy()
		layer.last:Destroy()
	end
end

return Ribbon
