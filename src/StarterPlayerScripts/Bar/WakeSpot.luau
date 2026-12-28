--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DrunkBody")).Wake

local FLAT = Vector3.new(1, 0, 1)
local TAU = math.pi * 2

local WakeSpot = {}

local function characters(): { Instance }
	local list: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

local function makeProbe(): Part
	local probe = Instance.new("Part")
	probe.Name = "WakeProbe"
	probe.Size = Config.room
	probe.Transparency = 1
	probe.Anchored = true
	probe.CanCollide = false
	probe.CanQuery = false
	probe.CanTouch = false
	probe.Parent = Workspace
	return probe
end

function WakeSpot.find(from: Vector3, facing: Vector3, height: number, safe: CFrame?): CFrame
	local rays = RaycastParams.new()
	rays.FilterDescendantsInstances = characters()
	rays.RespectCanCollide = true
	local overlaps = OverlapParams.new()
	overlaps.FilterDescendantsInstances = rays.FilterDescendantsInstances
	overlaps.RespectCanCollide = true
	overlaps.MaxParts = 1
	local probe = makeProbe()
	local start = from + Vector3.yAxis * Config.lift

	local function floorAt(offset: Vector3): Vector3?
		if offset.Magnitude > 0 and Workspace:Raycast(start, offset, rays) then
			return nil
		end
		local hit = Workspace:Raycast(start + offset, -Vector3.yAxis * Config.floorReach, rays)
		return hit and hit.Position
	end

	local function isClear(floor: Vector3): boolean
		local middle = floor + Vector3.yAxis * (Config.room.Y / 2 + Config.step)
		probe.CFrame = CFrame.lookAlong(middle, facing)
		return #Workspace:GetPartsInPart(probe, overlaps) == 0
	end

	local function search(): CFrame?
		local under = floorAt(Vector3.zero)
		local highest = if under then under.Y + Config.mostRise else math.huge
		local lowest = if under then under.Y - Config.mostDrop else -math.huge
		local best: Vector3? = nil
		local bestCost = math.huge
		for ring = 0, Config.rings do
			for turn = 1, if ring == 0 then 1 else Config.turns do
				local way = CFrame.Angles(0, turn / Config.turns * TAU, 0):VectorToWorldSpace(facing)
				local floor = floorAt(way * ring * Config.spacing)
				if floor and floor.Y <= highest and floor.Y >= lowest then
					local cost = ring * Config.spacing + (floor.Y - from.Y) * Config.heightCost
					if cost < bestCost and isClear(floor) then
						best, bestCost = floor, cost
					end
				end
			end
		end
		return best and CFrame.lookAlong(best + Vector3.yAxis * height, facing)
	end

	local found = search()
	probe:Destroy()
	if found then
		return found
	elseif safe and ((safe.Position - from) * FLAT).Magnitude <= Config.safeReach then
		return safe
	end
	local floor = floorAt(Vector3.zero)
	return CFrame.lookAlong((floor or from) + Vector3.yAxis * height, facing)
end

return WakeSpot
