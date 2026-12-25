local CollectionService = game:GetService("CollectionService")

local TaggedZones = {}
TaggedZones.__index = TaggedZones

function TaggedZones.new(tag: string)
	local self = setmetatable({ zones = {} }, TaggedZones)
	local function add(instance: Instance)
		if instance:IsA("BasePart") and not table.find(self.zones, instance) then
			table.insert(self.zones, instance)
		end
	end
	for _, instance in CollectionService:GetTagged(tag) do
		add(instance)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance)
		local index = table.find(self.zones, instance)
		if index then
			table.remove(self.zones, index)
		end
	end)
	return self
end

function TaggedZones:nearness(position: Vector3, fadeDistance: number): number
	local nearest = math.huge
	for _, zone in self.zones do
		local offset = zone.CFrame:PointToObjectSpace(position)
		local half = zone.Size / 2
		local outside = Vector3.new(
			math.max(math.abs(offset.X) - half.X, 0),
			math.max(math.abs(offset.Y) - half.Y, 0),
			math.max(math.abs(offset.Z) - half.Z, 0)
		)
		nearest = math.min(nearest, outside.Magnitude)
	end
	return 1 - math.clamp(nearest / fadeDistance, 0, 1)
end

return TaggedZones
