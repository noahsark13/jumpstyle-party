--!strict
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lighting")).Floor.Lift

type Cell = { col: number, row: number, distance: number, side: number }
export type Lift = {
	parts: { BasePart },
	homes: { CFrame },
	cells: { Cell },
	targets: { CFrame },
	amount: number,
	resting: boolean,
}

local TAU = 2 * math.pi

local FloorLift = {}

local HOME_ATTRIBUTE = "LiftHome"

local function homeOf(part: BasePart): CFrame
	local known = part:GetAttribute(HOME_ATTRIBUTE)
	if typeof(known) == "CFrame" then
		return known
	end
	part:SetAttribute(HOME_ATTRIBUTE, part.CFrame)
	return part.CFrame
end

local patterns: { (Cell, number) -> number } = {
	function(cell, beats)
		return cell.side * math.cos(math.pi * beats)
	end,
	function(cell, beats)
		return math.cos(TAU * (beats / Config.WaveBeats - cell.distance / Config.WaveTiles))
	end,
	function(cell, beats)
		return math.cos(TAU * (beats / Config.WaveBeats - (cell.col + cell.row) / Config.WaveTiles))
	end,
	function(cell, beats)
		return math.cos(TAU * (beats / Config.WaveBeats + cell.row / Config.WaveTiles))
	end,
}

function FloorLift.bind(model: Instance): Lift
	local lift: Lift = { parts = {}, homes = {}, cells = {}, targets = {}, amount = 0, resting = true }
	local lowCol, highCol, lowRow, highRow = math.huge, -math.huge, math.huge, -math.huge
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		local col, row = part:GetAttribute("Col"), part:GetAttribute("Row")
		if type(col) ~= "number" or type(row) ~= "number" then
			continue
		end
		local home = homeOf(part)
		lowCol, highCol = math.min(lowCol, col), math.max(highCol, col)
		lowRow, highRow = math.min(lowRow, row), math.max(highRow, row)
		table.insert(lift.parts, part)
		table.insert(lift.homes, home)
		table.insert(lift.targets, home)
		table.insert(lift.cells, {
			col = col,
			row = row,
			distance = 0,
			side = if (col + row) % 2 == 0 then 1 else -1,
		})
	end
	local middle = Vector2.new((lowCol + highCol) / 2, (lowRow + highRow) / 2)
	for _, cell in lift.cells do
		cell.distance = (Vector2.new(cell.col, cell.row) - middle).Magnitude
	end
	return lift
end

function FloorLift.update(lift: Lift, beats: number, strength: number, dt: number)
	local goal = if GuiService.ReducedMotionEnabled then 0 else strength
	lift.amount += (goal - lift.amount) * (1 - math.exp(-dt / Config.EaseSeconds))
	local resting = lift.amount < Config.RestBelow
	if resting and lift.resting then
		return
	end
	lift.resting = resting

	local turn = math.floor(beats / Config.PatternBeats)
	local intoTurn = beats - turn * Config.PatternBeats
	local blend = math.clamp(intoTurn / Config.BlendBeats, 0, 1)
	local current = patterns[turn % #patterns + 1]
	local previous = patterns[(turn - 1) % #patterns + 1]
	local amount = if resting then 0 else lift.amount
	for index, cell in lift.cells do
		local level = current(cell, beats)
		if blend < 1 then
			level = previous(cell, beats) * (1 - blend) + level * blend
		end
		local studs = if level > 0 then level * Config.UpStuds else level * Config.DownStuds
		lift.targets[index] = lift.homes[index] + Vector3.new(0, studs * amount, 0)
	end
	Workspace:BulkMoveTo(lift.parts, lift.targets, Enum.BulkMoveMode.FireCFrameChanged)
end

return FloorLift
