local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Boards = require(ReplicatedStorage.PitGames.Boards)
local Config = require(ReplicatedStorage.Config.PitGames)

local D = Config.Darts

local Darts = {}

local random = Random.new()

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and math.abs(value) < 1e6
end

local function gauss(): number
	return math.sqrt(-2 * math.log(1 - random:NextNumber())) * math.cos(2 * math.pi * random:NextNumber())
end

function Darts.reset(station)
	station:play({ kind = "DartsClear" })
end

function Darts.run(station)
	local order = table.clone(station.players)
	local left = {}
	for _, player in order do
		left[player] = D.Start
	end
	local missed = {}
	local turn = 1
	local round = 1
	local thrown = {}
	local note = `{order[1].DisplayName} throws first`

	station.describe = function(viewer: Player)
		local thrower = order[turn]
		local lines = {}
		for index, player in order do
			if station:has(player) then
				local mark = if index == turn then "▶ " else ""
				table.insert(lines, `{mark}{player.DisplayName} · {left[player]}`)
			end
		end
		local mine = viewer == thrower
		local darts = {}
		for _, dart in thrown do
			table.insert(darts, dart.label)
		end
		return {
			lines = lines,
			status = note,
			detail = if #darts > 0 then table.concat(darts, "  ") else nil,
			active = mine,
			phase = if mine then "Throw" else "Watch",
			thrower = thrower.UserId,
			round = round,
			hint = if mine then "Aim at the board, hold to charge, let go in the bright band" else nil,
		}
	end

	local function check(_kind: string, data: unknown)
		if type(data) ~= "table" or not (finite(data.right) and finite(data.up) and finite(data.power)) then
			return nil
		end
		return {
			right = math.clamp(data.right, -D.AimLimit, D.AimLimit),
			up = math.clamp(data.up, -D.AimLimit, D.AimLimit),
			power = math.clamp(data.power, 0, 1),
		}
	end

	while true do
		local playing = {}
		for _, player in order do
			if station:has(player) then
				table.insert(playing, player)
			end
		end
		if #playing == 0 then
			return "Game over"
		end
		if not station:has(order[turn]) then
			turn = turn % #order + 1
			continue
		end
		local thrower = order[turn]
		local before = left[thrower]
		table.clear(thrown)
		local bust, won = false, false
		for dart = 1, D.DartsPerTurn do
			local _, aim = station:await(thrower, { "Throw" }, D.TurnSeconds, check)
			if not station:has(thrower) then
				break
			end
			if not aim then
				missed[thrower] = (missed[thrower] or 0) + 1
				note = `{thrower.DisplayName} ran out of time`
				break
			end
			missed[thrower] = 0
			local drop = (aim.power - D.SweetSpot) * D.DropPerPower
			local right = aim.right + gauss() * D.Scatter
			local up = aim.up + drop + gauss() * D.Scatter
			local points, label = Boards.dartScore(right, up)
			table.insert(thrown, { label = label })
			station:play({
				kind = "Dart",
				right = right,
				up = up,
				label = label,
				thrower = thrower.UserId,
				index = dart,
			})
			left[thrower] -= points
			if left[thrower] < 0 then
				bust = true
				left[thrower] = before
				note = `{thrower.DisplayName} bust · back to {before}`
			elseif left[thrower] == 0 then
				won = true
			else
				note = `{thrower.DisplayName}: {label} · {left[thrower]} left`
			end
			station:push()
			task.wait(D.FlightSeconds + 0.25)
			if bust or won then
				break
			end
		end
		if won then
			return `{thrower.DisplayName} wins · checked out on {thrown[#thrown].label}`
		end
		if (missed[thrower] or 0) >= D.MissedTurns then
			station:leave(thrower)
		end
		task.wait(D.ClearSeconds)
		station:play({ kind = "DartsClear" })
		local nextTurn = turn % #order + 1
		if nextTurn <= turn then
			round += 1
			if round > D.MaxRounds then
				local best, bestLeft = nil, math.huge
				for _, player in order do
					if station:has(player) and left[player] < bestLeft then
						best, bestLeft = player, left[player]
					end
				end
				return if best then `{best.DisplayName} wins · lowest after {D.MaxRounds} rounds` else "Game over"
			end
		end
		turn = nextTurn
		if not bust then
			note = `{order[turn].DisplayName} to throw`
		end
	end
end

return Darts
