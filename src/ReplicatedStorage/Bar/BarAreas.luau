--!strict
local CollectionService = game:GetService("CollectionService")

local SELF_SERVE_TAG = "SelfServeBar"
local BARTENDER_ATTRIBUTE = "Bartender"

type Reach = { counterReach: number, endReach: number, selfServeReach: number }

local BarAreas = {}

local function distanceTo(area: BasePart, position: Vector3): number
	local offset = area.CFrame:PointToObjectSpace(position)
	local half = area.Size / 2
	return Vector3.new(
		math.max(math.abs(offset.X) - half.X, 0),
		math.max(math.abs(offset.Y) - half.Y, 0),
		math.max(math.abs(offset.Z) - half.Z, 0)
	).Magnitude
end

local function selfServeDistance(position: Vector3): number
	local nearest = math.huge
	for _, area in CollectionService:GetTagged(SELF_SERVE_TAG) do
		if area:IsA("BasePart") and area:IsDescendantOf(workspace) then
			nearest = math.min(nearest, distanceTo(area, position))
		end
	end
	return nearest
end

function BarAreas.distance(staffArea: BasePart, position: Vector3): number
	return math.min(distanceTo(staffArea, position), selfServeDistance(position))
end

function BarAreas.isAtCounter(staffArea: BasePart, position: Vector3, reach: Reach): boolean
	if selfServeDistance(position) <= reach.selfServeReach then
		return true
	end
	local offset = staffArea.CFrame:PointToObjectSpace(position)
	local half = staffArea.Size / 2
	local alongX = half.X > half.Z
	local reachX = if alongX then reach.endReach else reach.counterReach
	local reachZ = if alongX then reach.counterReach else reach.endReach
	return math.abs(offset.X) <= half.X + reachX
		and math.abs(offset.Y) <= half.Y
		and math.abs(offset.Z) <= half.Z + reachZ
end

function BarAreas.isBehindBar(player: Player, staffArea: BasePart, position: Vector3): boolean
	return player:GetAttribute(BARTENDER_ATTRIBUTE) == true and distanceTo(staffArea, position) == 0
end

function BarAreas.canServe(player: Player, staffArea: BasePart, position: Vector3): boolean
	return BarAreas.isBehindBar(player, staffArea, position) or selfServeDistance(position) == 0
end

return BarAreas
