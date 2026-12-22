local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.PitGames)
local PoolSim = require(ReplicatedStorage.PitGames.PoolSim)

local P = Config.Pool

local GROUP_NAMES = { solids = "Solids", stripes = "Stripes" }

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
	local note = `{order[1].DisplayName} breaks`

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
			status = note,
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

	while true do
		if station:short() then
			local winner = station.players[1]
			return if winner then `{winner.DisplayName} wins · opponent left` else "Game over", { winner }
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
				return `{other.DisplayName} wins · {shooter.DisplayName} ran out of time`, { other }
			end
			note = `{shooter.DisplayName} ran out of time · {other.DisplayName} has ball in hand`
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
		note = `{shooter.DisplayName} is shooting`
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
		local reason = nil
		if scratch then
			reason = "scratch"
		elseif first == nil then
			reason = "missed every ball"
		elseif mine and clearedBefore and first ~= 8 then
			reason = "had to hit the 8"
		elseif mine and not clearedBefore and PoolSim.kind(first) ~= mine then
			reason = `hit a {PoolSim.kind(first)} ball first`
		elseif not mine and first == 8 and not breaking then
			reason = "hit the 8 first"
		end

		if eight then
			if breaking then
				local eightBall = sim.balls[8]
				eightBall.on = true
				eightBall.pocket = nil
				eightBall.x, eightBall.z = PoolSim.freeSpot(sim, P.FootSpot[1], P.FootSpot[2], 8)
			else
				place(station, sim)
				if clearedBefore and not reason then
					return `{shooter.DisplayName} wins · sank the 8`, { shooter }
				end
				return `{other.DisplayName} wins · {shooter.DisplayName} sank the 8 {if reason
					then "on a foul"
					else "early"}`,
					{ other }
			end
		end

		if not mine and not breaking and not reason and firstPotted then
			group[index] = firstPotted
			group[3 - index] = if firstPotted == "solids" then "stripes" else "solids"
			mine = firstPotted
			ownPotted = true
		end

		if scratch then
			cue.on = true
			cue.pocket = nil
			cue.x, cue.z = PoolSim.freeSpot(sim, P.HeadSpot[1], P.HeadSpot[2], 0)
		end
		place(station, sim)

		local keep = not reason and (ownPotted or (breaking and anyPotted))
		breaking = false
		if reason then
			note = `Foul: {shooter.DisplayName} {reason} · {other.DisplayName} has ball in hand`
			turn = 3 - index
			inHand = true
		elseif keep then
			note = `{shooter.DisplayName} goes again`
			inHand = false
		else
			note = `{other.DisplayName} to shoot`
			turn = 3 - index
			inHand = false
		end
	end
end

return Pool
