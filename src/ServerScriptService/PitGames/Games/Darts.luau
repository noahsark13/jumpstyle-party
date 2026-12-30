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
	station:arm(nil, false)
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
	local opened = false

	local function announce(player: Player)
		local goal = if clock
			then `Hit {if step[player] > 20 then "the bull" else step[player]}`
			else `{left[player]} left`
		if opened then
			station:callTurn(player, goal, goal)
			return
		end
		opened = true
		station:call(function(viewer)
			local mine = viewer == player
			return {
				title = if mine then "You start!" else `{player.DisplayName} starts!`,
				sub = goal,
				tone = if mine then "Turn" else "Plain",
			}
		end)
	end

	local function callDart(thrower: Player, hit, sub: string, tone: string, title: string?)
		local kind = if hit.points == 50
			then "Bullseye!"
			elseif hit.multiple == 3 then `Triple {hit.number}!`
			elseif hit.multiple == 2 then `Double {hit.number}!`
			elseif hit.multiple == 0 then "Miss!"
			else tostring(hit.points)
		station:call(function(viewer)
			return {
				title = title or kind,
				sub = sub,
				tone = tone,
				hold = D.CallSeconds,
				quick = true,
				delay = if viewer == thrower then nil else Boards.releaseSeconds(D.Body),
			}
		end)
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
		local mine = viewer == thrower and station.waitFor ~= nil
		local labels = {}
		for _, dart in thrown do
			table.insert(labels, dart.label)
		end
		local cards = {}
		for index, player in order do
			if station:has(player) then
				local up = index == turn
				table.insert(cards, {
					ids = { player.UserId },
					name = player.DisplayName,
					sub = if up and #labels > 0
						then table.concat(labels, "  ")
						elseif clock then "Next number"
						else "Left",
					score = if clock then clockTarget(step[player]) else tostring(left[player]),
					pips = if up then { D.DartsPerTurn - #thrown, D.DartsPerTurn } else nil,
					active = up,
				})
			end
		end
		local finish = if clock then nil else Boards.checkout(left[thrower], D.DartsPerTurn - #thrown)
		return {
			title = D.ModeNames[mode],
			sub = `Round {round}`,
			cards = cards,
			detail = if finish and mine then `Finish: {finish}` else nil,
			active = mine,
			phase = if mine then "Throw" else "Watch",
			thrower = thrower.UserId,
			round = round,
			dart = #thrown + 1,
		}
	end

	local function check(_kind: string, data: unknown)
		if type(data) ~= "table" or not (finite(data.right) and finite(data.up) and finite(data.spread)) then
			return nil
		end
		return {
			right = math.clamp(data.right, -D.AimLimit, D.AimLimit),
			up = math.clamp(data.up, -D.AimLimit, D.AimLimit),
			spread = math.clamp(data.spread, 0, 1),
		}
	end

	local function throwOnce(thrower: Player, dart: number, aim)
		local angle = random:NextNumber(0, math.pi * 2)
		local off = Boards.dartRing(aim.spread) * math.sqrt(random:NextNumber())
		local right = aim.right + math.cos(angle) * off
		local up = aim.up + math.sin(angle) * off
		local hit = Boards.dartHit(right, up)
		table.insert(thrown, { label = hit.label })
		station:play({
			kind = "Dart",
			right = right,
			up = up,
			label = hit.label,
			thrower = thrower.UserId,
			index = dart,
		})
		return hit
	end

	slate()
	while true do
		local playing, last = 0, nil
		for _, player in order do
			if station:has(player) then
				playing += 1
				last = player
			end
		end
		if playing == 0 then
			return "Game over"
		elseif playing == 1 and #order > 1 and station.fell then
			return station:goneReason("Game over"), { last }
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
		station:arm(thrower, true)
		announce(thrower)
		local bust, won = false, false
		for dart = 1, D.DartsPerTurn do
			local _, aim = station:await(thrower, { "Throw" }, D.TurnSeconds, check)
			if not station:has(thrower) then
				break
			end
			if not aim then
				missed[thrower] = (missed[thrower] or 0) + 1
				station:call(function()
					return { title = "Time's up!", tone = "Bad" }
				end)
				break
			end
			missed[thrower] = 0
			local hit = throwOnce(thrower, dart, aim)
			station:arm(thrower, dart < D.DartsPerTurn)
			task.wait(D.FlightSeconds)
			local special = hit.multiple > 1
			if clock then
				local target = step[thrower]
				local need = if target > 20 then 25 else target
				if hit.number == need then
					step[thrower] = if target > 20 then 22 else math.min(target + hit.multiple, 21)
					if step[thrower] > 21 then
						won = true
					else
						callDart(thrower, hit, `Now hit {clockTarget(step[thrower])}`, "Good", "Got it!")
					end
				else
					callDart(thrower, hit, `Still on {clockTarget(target)}`, "Plain")
				end
			else
				left[thrower] -= hit.points
				turnTotal += hit.points
				if left[thrower] < 0 then
					bust = true
					left[thrower] = before
					callDart(thrower, hit, `Too many! Back to {before}`, "Bad", "Bust!")
				elseif left[thrower] == 0 then
					won = true
				else
					callDart(thrower, hit, `{left[thrower]} left`, if special then "Good" else "Plain")
				end
			end
			slate()
			station:push()
			task.wait(D.SettleSeconds)
			if bust or won then
				break
			end
		end
		station:arm(thrower, false)
		if won then
			slate()
			return if clock then "All the way round the clock" else `Finished on {thrown[#thrown].label}`, { thrower }
		end
		if not clock and not bust and turnTotal >= D.BigTurn then
			task.wait(D.LastCallSeconds)
			station:call(function()
				return {
					title = `{turnTotal}!`,
					sub = if turnTotal == 180 then "The perfect turn" else "Big turn",
					tone = "Good",
				}
			end)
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
				return `Best after {rounds} rounds`, { best }
			end
		end
		turn = nextTurn
	end
end

return Darts
