--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending"))
local barModules = ReplicatedStorage:WaitForChild("Bar")
local Drinks = require(barModules:WaitForChild("Drinks"))
local GlassShapes = require(barModules:WaitForChild("GlassShapes"))

local FILL_FOLLOW = 12
local SETTLED = 0.0005
local COLOR_SETTLED = 0.004
local EMPTY = 0.002
local RIM_EXTRAS = { Lime = 1, Orange = -1 }
local ICE_TURN = 2.4

local templates = ReplicatedStorage:WaitForChild("Barware")

type View = {
	model: Model,
	kind: string,
	slices: { BasePart },
	foam: { BasePart },
	extras: { [string]: { Model } },
	cap: BasePart?,
	layers: { Drinks.Layer },
	mixed: Color3?,
	sparkling: boolean,
	color: Color3?,
	fill: number,
	goal: number,
	surface: number,
	dirty: boolean,
	connections: { RBXScriptConnection },
}

local GlassView = {}
GlassView.__index = GlassView

local function place(view: View, part: PVInstance, offset: CFrame)
	part:PivotTo(view.model:GetPivot() * offset)
end

local function colorGap(a: Color3, b: Color3): number
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B)
end

function GlassView.new(model: Model)
	local kind = model:GetAttribute("Kind")
	local self = setmetatable(
		{
			model = model,
			kind = kind,
			slices = {},
			foam = {},
			extras = {},
			layers = {},
			sparkling = false,
			fill = 0,
			goal = 0,
			surface = GlassShapes[kind].Heights[1],
			dirty = true,
			connections = {},
		} :: any,
		GlassView
	)
	self:readContents()
	self.fill = self.goal
	self:watch("Layers", function()
		self:readContents()
	end)
	for extra in Config.Extras do
		self:watch(extra, function()
			self:readExtra(extra)
		end)
		self:readExtra(extra)
	end
	if Config.Glasses[kind].shaker then
		self:watch("Shaking", function()
			self:readCap()
		end)
		self:readCap()
	end
	return self
end

function GlassView.watch(self: any, attribute: string, changed: () -> ())
	table.insert(self.connections, self.model:GetAttributeChangedSignal(attribute):Connect(changed))
end

function GlassView.destroy(self: any)
	for _, connection in self.connections do
		connection:Disconnect()
	end
	for _, list in { self.slices, self.foam } do
		for _, part in list do
			part:Destroy()
		end
	end
	for _, list in self.extras do
		for _, piece in list do
			piece:Destroy()
		end
	end
	if self.cap then
		self.cap:Destroy()
	end
end

function GlassView.readContents(self: any)
	local layers = Drinks.decode(self.model:GetAttribute("Layers"))
	self.goal = math.min(1, Drinks.total(layers) / Config.Glasses[self.kind].capacity)
	if #layers > 0 then
		self.layers = layers
		self.mixed = Drinks.color(layers)
		self.sparkling = Drinks.isSparkling(layers)
	end
	self.dirty = true
end

function GlassView.readExtra(self: any, extra: string)
	local wanted = self.model:GetAttribute(extra) or 0
	local list = self.extras[extra] or {}
	self.extras[extra] = list
	while #list < wanted do
		local piece = templates.Extras[extra]:Clone()
		piece.Parent = self.model
		table.insert(list, piece)
	end
	while #list > wanted do
		local piece = table.remove(list) :: Model
		piece:Destroy()
	end
	self.dirty = true
end

function GlassView.readCap(self: any)
	if self.model:GetAttribute("Shaking") then
		if not self.cap then
			local cap = templates.Parts.ShakerCap:Clone()
			cap.Parent = self.model
			place(self, cap, CFrame.new(0, GlassShapes[self.kind].Rim.height, 0))
			self.cap = cap
		end
	elseif self.cap then
		self.cap:Destroy()
		self.cap = nil
	end
end

function GlassView.drawBand(self: any, parts: { BasePart }, index: number, bottom: number, top: number, color: Color3)
	local part = parts[index]
	if top - bottom <= EMPTY then
		if part then
			part.Transparency = 1
		end
		return
	end
	if not part then
		part = templates.Liquids[self.kind][tostring(index)]:Clone()
		part.Parent = self.model
		parts[index] = part
	end
	local template = templates.Liquids[self.kind][tostring(index)] :: BasePart
	local glowing = parts == self.slices and self.sparkling
	part.Transparency = 0
	part.Material = if glowing then Enum.Material.Neon else template.Material
	part.Color = if glowing then Drinks.glow(color) else color
	part.Size = Vector3.new(part.Size.X, top - bottom, part.Size.Z)
	part.CFrame = self.model:GetPivot() * CFrame.new(0, (bottom + top) / 2, 0)
end

function GlassView.drawLiquid(self: any)
	local shape = GlassShapes[self.kind]
	local count = #shape.Heights - 1
	if self.fill <= EMPTY or #self.layers == 0 then
		for _, slice in self.slices do
			slice.Transparency = 1
		end
		for _, slice in self.foam do
			slice.Transparency = 1
		end
		self.surface = shape.Heights[1]
		return
	end
	local surface = shape.Heights[1]
	for index = 1, count do
		local low, high = shape.Volumes[index], shape.Volumes[index + 1]
		if self.fill > low then
			local part = math.min(1, (self.fill - low) / (high - low))
			surface = shape.Heights[index] + (shape.Heights[index + 1] - shape.Heights[index]) * part
		end
	end
	self.surface = surface
	local foamFrom = surface
	if Drinks.isBeer(self.layers) then
		foamFrom -= math.min(Config.Foam.depth, (surface - shape.Heights[1]) * Config.Foam.share)
	end
	for index = 1, count do
		local low, high = shape.Heights[index], math.min(shape.Heights[index + 1], surface)
		self:drawBand(self.slices, index, low, math.min(high, foamFrom), self.color)
		self:drawBand(self.foam, index, math.max(low, foamFrom), high, Config.Foam.color)
	end
end

function GlassView.innerRadius(self: any): number
	local shape = GlassShapes[self.kind]
	local liquids = templates.Liquids[self.kind]
	local index = 1
	for level = 1, #shape.Heights - 1 do
		if self.surface > shape.Heights[level] then
			index = level
		end
	end
	return liquids[tostring(index)].Size.X / 2
end

function GlassView.drawExtras(self: any)
	local rim = GlassShapes[self.kind].Rim
	for extra, side in RIM_EXTRAS do
		for _, piece in self.extras[extra] do
			local offset = CFrame.new(side * rim.radius, rim.height - Config.Garnish.rimDrop, 0)
			place(self, piece, offset * CFrame.Angles(math.pi / 2, 0, 0))
		end
	end
	local radius = self:innerRadius()
	for index, piece in self.extras.Ice do
		local half = piece:GetExtentsSize().Y / 2
		local out = math.max(0, radius - half) * Config.Garnish.iceSpread * 2
		local angle = index * ICE_TURN
		local height = math.max(self.surface - Config.Garnish.iceSink, GlassShapes[self.kind].Heights[1] + half)
		local spread = math.min(out, radius)
		place(
			self,
			piece,
			CFrame.new(
				math.cos(angle) * spread,
				height + (index - 1) * Config.Garnish.iceSink,
				math.sin(angle) * spread
			) * CFrame.Angles(angle * 0.15, angle, 0.2)
		)
	end
	for _, piece in self.extras.Cherry do
		place(self, piece, CFrame.new(0, self.surface + Config.Garnish.rimDrop / 2, 0))
	end
end

function GlassView.step(self: any, dt: number): boolean
	local gap = self.goal - self.fill
	if math.abs(gap) > SETTLED then
		self.fill += gap * (1 - math.exp(-dt * FILL_FOLLOW))
		self.dirty = true
	elseif gap ~= 0 then
		self.fill = self.goal
		self.dirty = true
	end
	local mixed = self.mixed
	if mixed then
		if not self.color or self.fill <= EMPTY then
			self.color = mixed
		elseif self.color ~= mixed then
			local eased = self.color:Lerp(mixed, 1 - math.exp(-dt * FILL_FOLLOW))
			self.color = if colorGap(eased, mixed) < COLOR_SETTLED then mixed else eased
			self.dirty = true
		end
	end
	if not self.dirty then
		return false
	end
	self.dirty = false
	self:drawLiquid()
	self:drawExtras()
	return true
end

function GlassView.surfacePosition(self: any): Vector3
	return (self.model:GetPivot() * CFrame.new(0, self.surface, 0)).Position
end

return GlassView
