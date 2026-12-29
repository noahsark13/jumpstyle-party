--!strict
local Players = game:GetService("Players")

type Gate = { done: { [string]: boolean }, holds: number }

local LOADED = "DataLoaded"
local NEEDED = { "Profile", "Settings", "Album", "Cash", "Party", "Wear", "Title", "Cameras", "Goals" }

local LoadGate = {}

local gates: { [Player]: Gate } = {}

local function gateOf(player: Player): Gate?
	if not player.Parent then
		return nil
	end
	local gate = gates[player]
	if not gate then
		gate = { done = {}, holds = 0 }
		gates[player] = gate
	end
	return gate
end

local function check(player: Player, gate: Gate)
	if gate.holds > 0 then
		return
	end
	for _, part in NEEDED do
		if not gate.done[part] then
			return
		end
	end
	LoadGate.open(player)
end

function LoadGate.open(player: Player)
	if player.Parent and not player:GetAttribute(LOADED) then
		player:SetAttribute(LOADED, true)
	end
end

function LoadGate.done(player: Player, part: string)
	local gate = gateOf(player)
	if gate and not gate.done[part] then
		gate.done[part] = true
		check(player, gate)
	end
end

function LoadGate.hold(player: Player): () -> ()
	local gate = gateOf(player)
	if not gate then
		return function() end
	end
	gate.holds += 1
	return function()
		gate.holds -= 1
		check(player, gate)
	end
end

Players.PlayerRemoving:Connect(function(player: Player)
	gates[player] = nil
end)

return LoadGate
