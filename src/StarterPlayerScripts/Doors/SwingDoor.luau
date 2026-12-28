local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local SETTLED = 0.001

export type Swing = {
	OpenDistance: number,
	OpenDegrees: number,
	SwingSeconds: number,
}

local SwingDoor = {}

function SwingDoor.bind(door: Instance, swing: Swing, canOpen: ((Player) -> boolean)?)
	local center = door:WaitForChild("Blocker") :: BasePart
	local hinges = { { name = "LeafL", turn = 1 } }
	if not door:GetAttribute("SingleLeaf") then
		table.insert(hinges, { name = "LeafR", turn = -1 })
	end
	local leaves = {}
	for _, hinge in hinges do
		local model = door:WaitForChild(hinge.name) :: Model
		table.insert(leaves, { model = model, turn = hinge.turn, closed = model:GetPivot() })
	end

	local amount = 0
	local direction = 1

	local function nearestSide(): number?
		local nearest, side = swing.OpenDistance, nil
		for _, player in Players:GetPlayers() do
			local root = player.Character and player.Character.PrimaryPart
			if root and (canOpen == nil or canOpen(player)) then
				local offset = center.CFrame:PointToObjectSpace(root.Position)
				if offset.Magnitude < nearest then
					nearest = offset.Magnitude
					side = if offset.Z > 0 then -1 else 1
				end
			end
		end
		return side
	end

	RunService.Heartbeat:Connect(function(dt)
		local side = nearestSide()
		if side and amount < SETTLED then
			direction = side
		end
		local target = if side then 1 else 0
		if amount == target then
			return
		end
		amount += (target - amount) * (1 - math.exp(-dt / swing.SwingSeconds))
		if math.abs(target - amount) < SETTLED then
			amount = target
		end
		local angle = math.rad(swing.OpenDegrees) * amount * direction
		for _, leaf in leaves do
			leaf.model:PivotTo(leaf.closed * CFrame.Angles(0, angle * leaf.turn, 0))
		end
	end)
end

return SwingDoor
