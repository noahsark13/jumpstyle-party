--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending")).Placement
local Tables = require(ReplicatedStorage.Config:WaitForChild("BottleService")).Tables
local GlassShapes = require(script.Parent:WaitForChild("GlassShapes"))

local MAX_PASSES = 8
local SOLID_FOLDERS = { Colliders = true, Surfaces = true, Extras = true }
local STATIONS = "Stations"
local CENTERED = "CenterItems"
local STATION_TOPS = "Surfaces"
local STOCK = { "Glasses", "Bottles" }

local Placement = {}

local function ignored(): { Instance }
	local list: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	local items = Workspace:FindFirstChild("BarItems")
	if items then
		table.insert(list, items)
	end
	return list
end

local function isBlocked(part: BasePart): boolean
	local parent = part.Parent
	if part:FindFirstAncestor(STATIONS) and not (parent and parent.Name == STATION_TOPS) then
		return true
	end
	for _, name in Config.blockedNames do
		if string.find(part.Name, name, 1, true) then
			return true
		end
	end
	local model = part:FindFirstAncestorOfClass("Model")
	if model then
		for _, name in Config.blockedGroups do
			if string.find(model.Name, name, 1, true) then
				return true
			end
		end
	end
	return false
end

local function isGhost(part: BasePart): boolean
	if part.Transparency < 1 then
		return false
	end
	local parent = part.Parent
	return not (parent and SOLID_FOLDERS[parent.Name])
end

function Placement.cast(origin: Vector3, direction: Vector3): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip = ignored()
	for _ = 1, MAX_PASSES do
		params.FilterDescendantsInstances = skip
		local hit = Workspace:Raycast(origin, direction, params)
		if not hit then
			return nil
		end
		if not isGhost(hit.Instance) then
			return hit
		end
		table.insert(skip, hit.Instance)
	end
	return nil
end

function Placement.feet(character: Model): number?
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		return nil
	end
	return root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight
end

local function isTableTop(part: BasePart): boolean
	return table.find(Tables.parts, part.Name) ~= nil or part:GetAttribute(Tables.tagged) ~= nil
end

function Placement.isSurface(hit: RaycastResult, feet: number): boolean
	local height = hit.Position.Y - feet
	local lowest = if isTableTop(hit.Instance) then Config.tableAboveFeet else Config.minAboveFeet
	return hit.Normal.Y >= Config.minUp
		and height >= lowest
		and height <= Config.maxAboveFeet
		and not isBlocked(hit.Instance)
end

function Placement.surfaceAt(position: Vector3, feet: number): Vector3?
	local depth = Config.skinDepth
	local hit = Placement.cast(position + Vector3.yAxis * depth, -Vector3.yAxis * depth * 2)
	if hit and Placement.isSurface(hit, feet) then
		return hit.Position
	end
	return nil
end

function Placement.centered(position: Vector3, radius: number): Vector3
	local depth = Config.skinDepth
	local hit = Placement.cast(position + Vector3.yAxis * depth, -Vector3.yAxis * depth * 2)
	local part = hit and hit.Instance
	if not (part and part:IsA("BasePart") and part:GetAttribute(CENTERED)) then
		return position
	end
	local offset = part.CFrame:PointToObjectSpace(position)
	local reach = math.max(part.Size.X / 2 - radius, 0)
	return part.CFrame * Vector3.new(math.clamp(offset.X, -reach, reach), offset.Y, 0)
end

function Placement.snap(position: Vector3, stands: { Attachment }): (Vector3, Attachment?)
	local best, bestGap = nil, Config.snap
	for _, stand in stands do
		local offset = stand.WorldPosition - position
		local gap = Vector3.new(offset.X, 0, offset.Z).Magnitude
		if math.abs(offset.Y) < Config.snap and gap < bestGap then
			best, bestGap = stand, gap
		end
	end
	if best then
		return best.WorldPosition, best
	end
	return position, nil
end

function Placement.fixtures(): { Instance }
	return CollectionService:GetTagged(Config.fixtureTag)
end

function Placement.obstacles(): { Instance }
	local list = Placement.fixtures()
	local items = Workspace:FindFirstChild("BarItems")
	if items then
		table.move(items:GetChildren(), 1, #items:GetChildren(), #list + 1, list)
	end
	for _, station in Workspace.Club.Bar.Stations:GetChildren() do
		for _, name in STOCK do
			local stock = station:FindFirstChild(name)
			if stock then
				table.move(stock:GetChildren(), 1, #stock:GetChildren(), #list + 1, list)
			end
		end
	end
	return list
end

function Placement.isFree(position: Vector3, radius: number, others: { Instance }, ignore: Instance?): boolean
	for _, other in others do
		if other ~= ignore then
			local otherKind = other:GetAttribute("Kind") or other:GetAttribute("Source")
			local home = other:GetAttribute("Home")
			local holder = other:GetAttribute("Holder")
			local ownRadius = other:GetAttribute("Radius")
			if home and (holder == nil or holder == 0 or ownRadius) then
				local otherRadius = if otherKind
					then GlassShapes[otherKind].Rim.radius
					elseif ownRadius then ownRadius
					else Config.bottleRadius
				local offset = home.Position - position
				local gap = radius + otherRadius + Config.gap
				if math.abs(offset.Y) < 1 and Vector3.new(offset.X, 0, offset.Z).Magnitude < gap then
					return false
				end
			end
		end
	end
	return true
end

function Placement.radiusOf(item: Instance): number
	local kind = item:GetAttribute("Kind")
	if kind then
		return GlassShapes[kind].Rim.radius
	end
	return item:GetAttribute("Radius") or Config.bottleRadius
end

function Placement.isClear(position: Vector3, item: Instance, others: { Instance }): boolean
	return Placement.isFree(position, Placement.radiusOf(item), others, item)
end

return Placement
