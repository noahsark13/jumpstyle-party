local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Boards = require(ReplicatedStorage.PitGames.Boards)
local Config = require(ReplicatedStorage.Config.PitGames)

local D = Config.Darts

local Darts = {}

Darts.modes = D.Modes

function Darts.modeName(mode: string): string
	return D.ModeNames[mode]
end

local random = Random.new()

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and math.abs(value) < 1e6
end

local function gauss(): number
	return math.sqrt(-2 * math.log(1 - random:NextNumber())) * math.cos(2 * math.pi * random:NextNumber())
end

local function writeSlate(station, names: string?, scores: string?)
	local screen = station.model:FindFirstChild("SlateScreen")
	local gui = screen and screen:FindFirstChildOfClass("SurfaceGui")
	local nameLabel = gui and gui:FindFirstChild("Text")
	local scoreLabel = gui and gui:FindFirstChild("Score")
	if gui and nameLabel and scoreLabel then
		gui.Enabled = names ~= nil
		nameLabel.Text = names or ""
		scoreLabel.Text = scores or ""
	end
end

function Darts.reset(station)
	station:play({ kind = "DartsClear" })
	writeSlate(station, nil, nil)
end

local function clockTarget(step: number): string
	return if step > 20 then "Bull" else tostring(step)
end

function Darts.run(station)
	local mode = station.mode
	local clock = mode == "Clock"
	local order = table.clone(station.players)
	local left, step = {}, {}
	for _, player in order do
		left[player] = if clock then 0 else D.Starts[mode]
		step[player] = 1
	end
	local missed = {}
	local turn = 1
	local round = 1
	local rounds = if clock then D.ClockRounds else D.MaxRounds
	local thrown = {}
	local note = `{order[1].DisplayName} throws first`

	local function scoreText(player: Player): string
		return if clock then `next {clockTarget(step[player])}` else tostring(left[player])
	end

	local function slate()
		local names = { if clock then "Clock" else mode }
		local scores = { `R{round}` }
		for index, player in order do
			if station:has(player) and table.find(order, player) == index then
				local mark = if index == turn then "›" else ""
				table.insert(names, `{mark}{player.DisplayName}`)
				table.insert(scores, if clock then clockTarget(step[player]) else tostring(left[player]))
			end
		end
		writeSlate(station, table.concat(names, "\n"), table.concat(scores, "\n"))
	end

	station.describe = function(viewer: Player)
		local thrower = order[turn]
		local lines = {}
		for index, player in order do
			if station:has(player) then
				local mark = if index == turn then "▶ " else ""
				table.insert(lines, `{mark}{player.DisplayName} · {scoreText(player)}`)
			end
		end
		local mine = viewer == thrower and station.waitFor ~= nil
		local labels = {}
		for _, dart in thrown do
			table.insert(labels, dart.label)
		end
		local finish = if clock then nil else Boards.checkout(left[thrower], D.DartsPerTurn - #thrown)
		local detail = table.concat(labels, "  ")
		if finish and mine then
			detail = `{detail}{if detail ~= "" then "   ·   " else ""}Finish: {finish}`
		end
		return {
			title = `Darts · {D.ModeNames[mode]}`,
			lines = lines,
			status = note,
			detail = if detail ~= "" then detail else nil,
			active = mine,
			phase = if mine then "Throw" else "Watch",
			thrower = thrower.UserId,
			round = round,
			dart = #thrown + 1,
			hint = if mine
				then "Hold on the board, then pull back and flick the mouse up to throw · steady the crosshair first"
				else nil,
		}
	end

	local function check(_kind: string, data: unknown)
		if
			type(data) ~= "table"
			or not (finite(data.right) and finite(data.up) and finite(data.speed) and finite(data.drift))
		then
			return nil
		end
		return {
			right = math.clamp(data.right, -D.AimLimit, D.AimLimit),
			up = math.clamp(data.up, -D.AimLimit, D.AimLimit),
			speed = math.clamp(data.speed, 0, 50),
			drift = math.clamp(data.drift, -5, 5),
		}
	end

	local function throwOnce(thrower: Player, dart: number, aim)
		local right, up, feel = Boards.dartLanding(aim.right, aim.up, aim.speed, aim.drift)
		right += gauss() * D.Scatter
		up += gauss() * D.Scatter
		local hit = Boards.dartHit(right, up)
		local bounce = false
		if hit.points > 0 then
			local blocked = Boards.wireDistance(right, up) < D.BounceWire
			for _, other in thrown do
				if other.right and math.sqrt((other.right - right) ^ 2 + (other.up - up) ^ 2) < D.DartGap then
					blocked = true
				end
			end
			bounce = blocked and random:NextNumber() < D.BounceChance
		end
		if bounce then
			hit = { points = 0, label = "Bounce-out", number = 0, multiple = 0 }
		end
		table.insert(thrown, { label = hit.label, right = if bounce then nil else right, up = up })
		station:play({
			kind = "Dart",
			right = right,
			up = up,
			label = hit.label,
			feel = feel,
			bounce = bounce,
			thrower = thrower.UserId,
			index = dart,
		})
		return hit
	end

	slate()
	while true do
		local playing = 0
		for _, player in order do
			if station:has(player) then
				playing += 1
			end
		end
		if playing == 0 then
			return "Game over"
		end
		if not station:has(order[turn]) then
			turn = turn % #order + 1
			continue
		end
		local thrower = order[turn]
		local before = left[thrower]
		local turnTotal = 0
		table.clear(thrown)
		slate()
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
			local hit = throwOnce(thrower, dart, aim)
			if clock then
				local target = step[thrower]
				local need = if target > 20 then 25 else target
				if hit.number == need then
					step[thrower] = if target > 20 then 22 else math.min(target + hit.multiple, 21)
					if step[thrower] > 21 then
						won = true
					end
					note = `{thrower.DisplayName}: {hit.label} · on to {clockTarget(math.min(step[thrower], 21))}`
				else
					note = `{thrower.DisplayName}: {hit.label}`
				end
			else
				left[thrower] -= hit.points
				turnTotal += hit.points
				if left[thrower] < 0 then
					bust = true
					left[thrower] = before
					note = `{thrower.DisplayName} bust · back to {before}`
				elseif left[thrower] == 0 then
					won = true
				else
					note = `{thrower.DisplayName}: {hit.label} · {left[thrower]} left`
				end
			end
			slate()
			station:push()
			task.wait(D.FlightSeconds + 0.25)
			if bust or won then
				break
			end
		end
		if won then
			slate()
			local how = if clock then "round the clock" else `checked out on {thrown[#thrown].label}`
			return `{thrower.DisplayName} wins · {how}`
		end
		if not clock and not bust and turnTotal >= D.BigTurn then
			station:play({
				kind = "DartsCallout",
				text = if turnTotal == 180 then "ONE HUNDRED AND EIGHTY!" else tostring(turnTotal),
			})
		end
		if (missed[thrower] or 0) >= D.MissedTurns then
			station:leave(thrower)
		end
		task.wait(D.ClearSeconds)
		station:play({ kind = "DartsClear" })
		local nextTurn = turn % #order + 1
		if nextTurn <= turn then
			round += 1
			if round > rounds then
				local best, bestScore = nil, math.huge
				for _, player in order do
					local score = if clock then -step[player] else left[player]
					if station:has(player) and score < bestScore then
						best, bestScore = player, score
					end
				end
				return if best then `{best.DisplayName} wins · best after {rounds} rounds` else "Game over"
			end
		end
		turn = nextTurn
		if not bust then
			note = `{order[turn].DisplayName} to throw`
		end
	end
end

return Darts
