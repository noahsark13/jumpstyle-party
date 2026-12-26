--!strict
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BottleService = require(ReplicatedStorage.Config.BottleService)
local Placement = require(ReplicatedStorage.Bar.Placement)
local TableShare = require(ReplicatedStorage.Bar.TableShare)

local Config = BottleService.Tables
local EDGE_CELLS = 4

type Cell = { position: Vector3, edge: number }
export type Table = { id: number, cells: { Cell }, center: Vector3 }

local TableSpots = {}

local tables: { Table } = {}
local tableByCell: { [string]: Table } = {}

local function snap(value: number): number
	return math.round(value / Config.cell)
end

local function probe(x: number, z: number, top: number, depth: number): RaycastResult?
	local origin = Vector3.new(x * Config.cell, top, z * Config.cell)
	local hit = Placement.cast(origin, -Vector3.yAxis * depth)
	local named = hit and (table.find(Config.parts, hit.Instance.Name) or hit.Instance:GetAttribute(Config.tagged))
	return if hit and named and hit.Normal.Y > 0.95 then hit else nil
end

local function offsets(reach: number): { Vector3 }
	local list = {}
	for x = -reach, reach do
		for z = -reach, reach do
			local offset = Vector3.new(x, 0, z)
			if offset.Magnitude <= reach and offset.Magnitude > 0 then
				table.insert(list, offset)
			end
		end
	end
	table.sort(list, function(a, b)
		return a.Magnitude < b.Magnitude
	end)
	return list
end

local edgeOffsets = offsets(EDGE_CELLS)
local searchOffsets = offsets(math.round(Config.searchRadius / Config.searchStep))

local function fill(startX: number, startZ: number, height: number): Table
	local found: { [string]: Vector3 } = {}
	local queue = { Vector3.new(startX, 0, startZ) }
	local seen: { [string]: boolean } = { [`{startX}/{startZ}`] = true }
	local spots: { Vector3 } = {}
	local index = 1
	while queue[index] and #spots < Config.maxCells do
		local at = queue[index]
		index += 1
		local hit = probe(at.X, at.Z, height + Config.headroom, Config.headroom + Config.below)
		if hit and math.abs(hit.Position.Y - height) <= Config.level then
			found[`{at.X}/{at.Z}`] = hit.Position
			table.insert(spots, at)
			for _, step in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
				local beside = at + step
				local key = `{beside.X}/{beside.Z}`
				if not seen[key] then
					seen[key] = true
					table.insert(queue, beside)
				end
			end
		end
	end
	local result: Table = { id = #tables + 1, cells = {}, center = Vector3.zero }
	local sum = Vector3.zero
	for _, at in spots do
		local edge = EDGE_CELLS * Config.cell
		for _, offset in edgeOffsets do
			if not found[`{at.X + offset.X}/{at.Z + offset.Z}`] then
				edge = (offset.Magnitude - 0.5) * Config.cell
				break
			end
		end
		local position = found[`{at.X}/{at.Z}`]
		sum += position
		table.insert(result.cells, { position = position, edge = edge })
		tableByCell[`{at.X}/{at.Z}/{math.round(height)}`] = result
	end
	result.center = sum / math.max(1, #spots)
	return result
end

local function tableFor(seat: Seat): Table?
	local origin = seat.Position
	local feet = origin.Y - Config.seatAboveFeet
	for _, offset in searchOffsets do
		local at = origin + offset * Config.searchStep
		if seat.CFrame:PointToObjectSpace(at).Z <= Config.behindSeat then
			local x, z = snap(at.X), snap(at.Z)
			local hit = probe(x, z, origin.Y + Config.highest, Config.highest - Config.lowest)
			if hit and Placement.isSurface(hit, feet) then
				local height = hit.Position.Y
				local known = tableByCell[`{x}/{z}/{math.round(height)}`]
				if known then
					return known
				end
				local new = fill(x, z, height)
				table.insert(tables, new)
				return new
			end
		end
	end
	return nil
end

local function assignStanding()
	for _, top in CollectionService:GetTagged(BottleService.Standing.tag) do
		if top:IsA("BasePart") then
			local x, z = snap(top.Position.X), snap(top.Position.Z)
			local hit = probe(x, z, top.Position.Y + Config.headroom, Config.headroom + Config.below)
			if hit then
				local height = hit.Position.Y
				local spot = tableByCell[`{x}/{z}/{math.round(height)}`]
				if not spot then
					spot = fill(x, z, height)
					table.insert(tables, spot)
				end
				top:SetAttribute(TableShare.ATTRIBUTE, spot.id)
			end
			task.wait()
		end
	end
end

function TableSpots.assign(seats: { Instance })
	local groups: { [string]: { Seat } } = {}
	for _, seat in seats do
		if seat:IsA("Seat") then
			local group = string.match(seat.Name, "^(.*)_%d+$") or seat.Name
			groups[group] = groups[group] or {}
			table.insert(groups[group], seat)
		end
	end
	for _, group in groups do
		local placed: { [Seat]: Table } = {}
		for _, seat in group do
			placed[seat] = tableFor(seat) :: Table
		end
		for _, seat in group do
			local nearest, gap = placed[seat], math.huge
			if not nearest then
				for other, found in placed do
					local distance = (other.Position - seat.Position).Magnitude
					if distance < gap then
						nearest, gap = found, distance
					end
				end
			end
			if nearest then
				seat:SetAttribute(TableShare.ATTRIBUTE, nearest.id)
			end
		end
		task.wait()
	end
	assignStanding()
end

function TableSpots.get(id: number): Table?
	return tables[id]
end

function TableSpots.pick(spot: Table, near: Vector3, radius: number, others: { Instance }): Vector3?
	local best, gap = nil, math.huge
	for _, cell in spot.cells do
		local distance = (cell.position - near).Magnitude
		if distance < gap and cell.edge >= radius and Placement.isFree(cell.position, radius, others) then
			best, gap = cell.position, distance
		end
	end
	return best
end

return TableSpots
