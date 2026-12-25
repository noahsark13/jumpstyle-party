local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.PitGames)
local PoolSim = require(ReplicatedStorage.PitGames.PoolSim)

local P = Config.Pool

local GROUP_NAMES = { solids = "Solids", stripes = "Stripes" }

local HIT_NAMES = { solids = "a solid", stripes = "a stripe", eight = "the 8" }

local GROUP_BALLS = { solids = "Sink the 1 to 7", stripes = "Sink the 9 to 15" }

local STREAKS = { "Nice shot!", "Double!", "Triple!" }

local Pool = {}

local function ballsOf(station)
	local folder = station.model:FindFirstChild("Balls")
	local balls = {}
	for k = 0, 15 do
		balls[k] = folder and folder:FindFirstChild(`Ball_{k}`)
	end
	return balls
end

local function place(station, sim)
	local pivot = station.model:GetPivot()
	local balls = ballsOf(station)
	local filled = {}
	for k = 0, 15 do
		local part = balls[k]
		local ball = sim.balls[k]
		if part then
			if ball.on then
				part.CFrame = pivot * CFrame.new(ball.x, P.BallHeight, ball.z) * ball.rot
			else
				local index = ball.pocket or 1
				local pocket = P.Pockets[index]
				local count = filled[index] or 0
				filled[index] = count + 1
				local angle = count * math.pi * 2 / 3
				local spread = if count == 0 then 0 else P.PocketSpread
				part.CFrame = pivot
					* CFrame.new(
						pocket[1] + math.cos(angle) * spread,
						P.PocketHeight + math.floor(count / 3) * P.PocketStack,
						pocket[2] + math.sin(angle) * spread
					)
					* ball.rot
			end
		end
	end
end

function Pool.reset(station)
	if not station.home then
		local pivot = station.model:GetPivot()
		local home = {}
		for k, part in ballsOf(station) do
			local here = pivot:ToObjectSpace(part.CFrame)
			home[k] = { x = here.X, z = here.Z, rot = here.Rotation }
		end
		station.home = home
	end
	station.sim = PoolSim.new(station.home)
	place(station, station.sim)
end

local function remaining(sim, group: string): number
	local count = 0
	for k = 1, 15 do
		if sim.balls[k].on and PoolSim.kind(k) == group then
			count += 1
		end
	end
	return count
end

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and math.abs(value) < 1e6
end

function Pool.run(station)
	local sim = station.sim
	local order = { station.players[1], station.players[2] }
	local group = {}
	local missed = {}
	local turn = 1
	local inHand = false
	local breaking = true

	station.describe = function(viewer: Player)
		local shooter = order[turn]
		local cards = {}
		for index, player in order do
			local g = group[index]
			local count = if g then remaining(sim, g) else nil
			local seat = if order[1] == order[2] then ` ({index})` else ""
			table.insert(cards, {
				ids = { player.UserId },
				name = `{player.DisplayName}{seat}`,
				sub = if not g then "Open table" elseif count == 0 then "On the 8" else GROUP_NAMES[g],
				score = count and tostring(count),
				pips = count and { count, 7 },
				active = index == turn,
			})
		end
		local mine = viewer == shooter and station.waitFor ~= nil
		return {
			cards = cards,
			active = mine,
			phase = if mine then "Shoot" else "Watch",
			inHand = mine and inHand,
			breaking = breaking,
			hint = if mine
				then (if inHand
					then "Move the cue ball, click to set it, then drag back and let go"
					else "Aim with the mouse, hold and drag back for power, let go to shoot")
				else nil,
		}
	end

	local function check(_kind: string, data: unknown)
		if type(data) ~= "table" then
			return nil
		end
		local dx, dz, power = data.dx, data.dz, data.power
		if not (finite(dx) and finite(dz) and finite(power)) then
			return nil
		end
		local length = math.sqrt(dx * dx + dz * dz)
		if length < 0.5 or length > 2 then
			return nil
		end
		local clean = { dx = dx / length, dz = dz / length, power = math.clamp(power, P.MinPower, 1) }
		if inHand then
			if not (finite(data.cx) and finite(data.cz)) or not PoolSim.free(sim, data.cx, data.cz, 0) then
				return nil
			end
			clean.cx, clean.cz = data.cx, data.cz
		end
		return clean
	end

	local function foul(player: Player, mine: string, theirs: string)
		station:call(function(viewer)
			return { title = "Foul!", sub = if viewer == player then mine else theirs, tone = "Bad" }
		end)
	end

	local function handOver(player: Player, free: boolean)
		if free then
			station:callTurn(player, "Place the white ball anywhere", "They can place the white ball anywhere")
		else
			station:callTurn(player)
		end
	end

	station:call(function(viewer)
		if viewer == order[1] then
			return { title = "You break!", sub = "Hit the rack as hard as you like", tone = "Turn" }
		end
		return { title = `{order[1].DisplayName} breaks!`, tone = "Plain" }
	end)

	while true do
		if station:short() then
			return "Your opponent left", { station.players[1] }
		end
		local index = turn
		local shooter = order[index]
		local other = order[3 - index]
		station:push()
		local _, shot = station:await(shooter, { "Shoot" }, P.TurnSeconds, check)
		if not station:has(shooter) then
			continue
		end
		if not shot then
			missed[index] = (missed[index] or 0) + 1
			if missed[index] >= P.MissedTurns then
				return `{shooter.DisplayName} ran out of time`, { other }
			end
			station:call(function()
				return { title = "Time's up!", tone = "Bad" }
			end)
			handOver(other, true)
			turn = 3 - index
			inHand = true
			breaking = false
			continue
		end
		missed[index] = 0
		local cue = sim.balls[0]
		if inHand then
			cue.x, cue.z, cue.on = shot.cx, shot.cz, true
		end
		local start = PoolSim.pack(PoolSim.spots(sim))
		local speed = shot.power * P.MaxSpeed
		PoolSim.strike(sim, shot.dx * speed, shot.dz * speed)
		station:play({ kind = "PoolShot", start = start, vx = shot.dx * speed, vz = shot.dz * speed })
		PoolSim.run(sim)
		for _, event in sim.pocketed do
			sim.balls[event.ball].pocket = event.pocket
		end
		station.waitFor = nil
		station:push()
		task.wait(sim.time + P.SettleSeconds)

		local mine = group[index]
		local clearedBefore = false
		if mine then
			clearedBefore = remaining(sim, mine) == 0
			for _, event in sim.pocketed do
				if PoolSim.kind(event.ball) == mine then
					clearedBefore = false
				end
			end
		end
		local scratch, eight, ownPotted, anyPotted, firstPotted = false, false, false, false, nil
		for _, event in sim.pocketed do
			local kind = PoolSim.kind(event.ball)
			if kind == "cue" then
				scratch = true
			elseif kind == "eight" then
				eight = true
			else
				anyPotted = true
				firstPotted = firstPotted or kind
				if kind == mine then
					ownPotted = true
				end
			end
		end
		local first = sim.firstHit
		local name = shooter.DisplayName
		local reason, theirs = nil, nil
		if scratch then
			reason, theirs = "You sank the white ball", `{name} sank the white ball`
		elseif first == nil then
			reason, theirs = "You didn't hit a ball", `{name} didn't hit a ball`
		elseif mine and clearedBefore and first ~= 8 then
			reason, theirs = "You have to hit the 8 first", `{name} had to hit the 8 first`
		elseif mine and not clearedBefore and PoolSim.kind(first) ~= mine then
			local hit = HIT_NAMES[PoolSim.kind(first)]
			reason, theirs = `You're {mine}, but you hit {hit} first`, `{name} is {mine}, but hit {hit} first`
		elseif not mine and first == 8 and not breaking then
			reason, theirs = "You can't hit the 8 first", `{name} hit the 8 first`
		end

		if eight then
			if breaking then
				local eightBall = sim.balls[8]
				eightBall.on = true
				eightBall.pocket = nil
				eightBall.x, eightBall.z = PoolSim.freeSpot(sim, P.FootSpot[1], P.FootSpot[2], 8)
				station:call(function()
					return { title = "8 on the break!", sub = "It goes back on the table", tone = "Good" }
				end)
			else
				place(station, sim)
				if clearedBefore and not reason then
					return `{name} sank the 8`, { shooter }
				end
				return `{name} sank the 8 {if reason then "on a foul" else "too early"}`, { other }
			end
		end

		if not mine and not breaking and not reason and firstPotted then
			group[index] = firstPotted
			group[3 - index] = if firstPotted == "solids" then "stripes" else "solids"
			mine = firstPotted
			ownPotted = true
			station:call(function(viewer)
				local yours = if viewer == shooter then group[index] else group[3 - index]
				return { title = `You're {yours}!`, sub = GROUP_BALLS[yours], tone = "Good" }
			end)
		end

		if scratch then
			cue.on = true
			cue.pocket = nil
			cue.x, cue.z = PoolSim.freeSpot(sim, P.HeadSpot[1], P.HeadSpot[2], 0)
		end
		place(station, sim)

		local keep = not reason and (ownPotted or (breaking and anyPotted))
		local wasBreak = breaking
		breaking = false
		if reason then
			foul(shooter, reason, theirs)
			handOver(other, true)
			turn = 3 - index
			inHand = true
		elseif keep then
			local onEight = mine ~= nil and not clearedBefore and remaining(sim, mine) == 0
			local sunk = 0
			for _, event in sim.pocketed do
				if event.ball ~= 0 and event.ball ~= 8 and (not mine or PoolSim.kind(event.ball) == mine) then
					sunk += 1
				end
			end
			if onEight then
				station:call(function(viewer)
					return {
						title = "On the 8!",
						sub = if viewer == shooter then "Sink the 8 to win" else `{name} needs the 8 to win`,
						tone = "Good",
					}
				end)
			elseif sunk > 0 then
				station:call(function(viewer)
					return {
						title = if wasBreak then "Great break!" else STREAKS[math.min(sunk, #STREAKS)],
						sub = if viewer == shooter then "Go again" else `{name} goes again`,
						tone = "Good",
					}
				end)
			end
			inHand = false
		else
			handOver(other, false)
			turn = 3 - index
			inHand = false
		end
	end
end

return Pool
