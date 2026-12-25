local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.PitGames)

local P = Config.Pool
local R = P.BallRadius

local PoolSim = {}

function PoolSim.kind(ball: number): string
	if ball == 0 then
		return "cue"
	elseif ball == 8 then
		return "eight"
	elseif ball < 8 then
		return "solids"
	end
	return "stripes"
end

function PoolSim.new(spots)
	local balls = {}
	for k = 0, 15 do
		local spot = spots[k]
		balls[k] = {
			x = if spot then spot.x else 0,
			z = if spot then spot.z else 0,
			vx = 0,
			vz = 0,
			on = spot ~= nil,
			rot = if spot then spot.rot else CFrame.identity,
		}
	end
	return { balls = balls, time = 0, moving = false, firstHit = nil, pocketed = {}, rails = 0 }
end

function PoolSim.spots(sim)
	local spots = {}
	for k = 0, 15 do
		local ball = sim.balls[k]
		if ball.on then
			spots[k] = { x = ball.x, z = ball.z, rot = ball.rot }
		end
	end
	return spots
end

function PoolSim.pack(spots)
	local list = {}
	for k = 0, 15 do
		local spot = spots[k]
		list[k + 1] = if spot then { spot.x, spot.z, spot.rot } else false
	end
	return list
end

function PoolSim.unpack(list)
	local spots = {}
	for k = 0, 15 do
		local entry = list[k + 1]
		if entry then
			spots[k] = { x = entry[1], z = entry[2], rot = entry[3] }
		end
	end
	return spots
end

local function heard(sim, kind: string, ball, speed: number)
	if sim.heard then
		sim.heard(kind, ball.x, ball.z, speed)
	end
end

local function pocketAt(x: number, z: number): number?
	for index, pocket in P.Pockets do
		local dx, dz = x - pocket[1], z - pocket[2]
		if dx * dx + dz * dz < pocket[3] * pocket[3] then
			return index
		end
	end
	return nil
end

local function nearestPocket(x: number, z: number): number
	local best, bestDistance = 1, math.huge
	for index, pocket in P.Pockets do
		local dx, dz = x - pocket[1], z - pocket[2]
		local distance = dx * dx + dz * dz
		if distance < bestDistance then
			best, bestDistance = index, distance
		end
	end
	return best
end

function PoolSim.step(sim, dt: number)
	local balls = sim.balls
	local moving = false
	for k = 0, 15 do
		local ball = balls[k]
		if ball.on and (ball.vx ~= 0 or ball.vz ~= 0) then
			local speed = math.sqrt(ball.vx * ball.vx + ball.vz * ball.vz)
			local slow = P.Friction * dt
			if speed <= slow or speed < P.StopSpeed then
				ball.vx, ball.vz = 0, 0
			else
				local scale = (speed - slow) / speed
				ball.vx *= scale
				ball.vz *= scale
				ball.x += ball.vx * dt
				ball.z += ball.vz * dt
				local axis = Vector3.new(ball.vz, 0, -ball.vx).Unit
				ball.rot = CFrame.fromAxisAngle(axis, (speed - slow) * dt / R) * ball.rot
				moving = true
			end
		end
	end
	local edgeX, edgeZ = P.FieldX - R, P.FieldZ - R
	for k = 0, 15 do
		local ball = balls[k]
		if ball.on then
			if math.abs(ball.x) > edgeX and math.abs(ball.z) < P.FieldZ - P.CornerMouth then
				heard(sim, "Rail", ball, math.abs(ball.vx))
				ball.x = math.sign(ball.x) * 2 * edgeX - ball.x
				ball.vx = -ball.vx * P.RailBounce
				ball.vz *= P.RailGrip
				sim.rails += 1
			end
			local open = math.abs(ball.x) <= P.SideMouth or math.abs(ball.x) >= P.FieldX - P.CornerMouth
			if math.abs(ball.z) > edgeZ and not open then
				heard(sim, "Rail", ball, math.abs(ball.vz))
				ball.z = math.sign(ball.z) * 2 * edgeZ - ball.z
				ball.vz = -ball.vz * P.RailBounce
				ball.vx *= P.RailGrip
				sim.rails += 1
			end
			local pocket = pocketAt(ball.x, ball.z)
			if
				not pocket
				and (math.abs(ball.x) > P.FieldX + P.OutMargin or math.abs(ball.z) > P.FieldZ + P.OutMargin)
			then
				pocket = nearestPocket(ball.x, ball.z)
			end
			if pocket then
				ball.on = false
				ball.vx, ball.vz = 0, 0
				table.insert(sim.pocketed, { ball = k, pocket = pocket, time = sim.time })
			end
		end
	end
	for i = 0, 14 do
		local a = balls[i]
		if a.on then
			for j = i + 1, 15 do
				local b = balls[j]
				if b.on then
					local dx, dz = b.x - a.x, b.z - a.z
					local d2 = dx * dx + dz * dz
					if d2 < 4 * R * R and d2 > 1e-12 then
						local d = math.sqrt(d2)
						local nx, nz = dx / d, dz / d
						local closing = (a.vx - b.vx) * nx + (a.vz - b.vz) * nz
						if closing > 0 then
							heard(sim, "Ball", b, closing)
							local impulse = closing * (1 + P.BallBounce) / 2
							a.vx -= impulse * nx
							a.vz -= impulse * nz
							b.vx += impulse * nx
							b.vz += impulse * nz
							if i == 0 and sim.firstHit == nil then
								sim.firstHit = j
							end
							moving = true
						end
						local push = (2 * R - d) / 2
						a.x -= nx * push
						a.z -= nz * push
						b.x += nx * push
						b.z += nz * push
					end
				end
			end
		end
	end
	sim.time += dt
	sim.moving = moving
end

function PoolSim.strike(sim, vx: number, vz: number)
	sim.balls[0].vx = vx
	sim.balls[0].vz = vz
	sim.moving = true
	sim.time = 0
	sim.firstHit = nil
	sim.rails = 0
	table.clear(sim.pocketed)
end

function PoolSim.run(sim)
	while sim.moving and sim.time < P.MaxSeconds do
		PoolSim.step(sim, P.Step)
	end
	for k = 0, 15 do
		sim.balls[k].vx, sim.balls[k].vz = 0, 0
	end
	return sim
end

function PoolSim.free(sim, x: number, z: number, ignore: number?): boolean
	if math.abs(x) > P.FieldX - R or math.abs(z) > P.FieldZ - R then
		return false
	end
	for k = 0, 15 do
		local ball = sim.balls[k]
		if k ~= ignore and ball.on then
			local dx, dz = ball.x - x, ball.z - z
			if dx * dx + dz * dz < (2 * R + 0.01) ^ 2 then
				return false
			end
		end
	end
	return true
end

function PoolSim.freeSpot(sim, x: number, z: number, ignore: number?): (number, number)
	for ring = 0, 30 do
		local radius = ring * R
		local count = math.max(1, ring * 6)
		for i = 0, count - 1 do
			local angle = i / count * math.pi * 2
			local px, pz = x + math.cos(angle) * radius, z + math.sin(angle) * radius
			if PoolSim.free(sim, px, pz, ignore) then
				return px, pz
			end
		end
	end
	return x, z
end

function PoolSim.cast(sim, x: number, z: number, dx: number, dz: number)
	local best, hit = math.huge, nil
	for k = 1, 15 do
		local ball = sim.balls[k]
		if ball.on then
			local ox, oz = ball.x - x, ball.z - z
			local along = ox * dx + oz * dz
			if along > 0 then
				local across2 = ox * ox + oz * oz - along * along
				local reach2 = 4 * R * R - across2
				if reach2 >= 0 then
					local t = along - math.sqrt(reach2)
					if t < best then
						best, hit = t, k
					end
				end
			end
		end
	end
	local edgeX, edgeZ = P.FieldX - R, P.FieldZ - R
	local wall = math.huge
	if dx > 1e-6 then
		wall = math.min(wall, (edgeX - x) / dx)
	elseif dx < -1e-6 then
		wall = math.min(wall, (-edgeX - x) / dx)
	end
	if dz > 1e-6 then
		wall = math.min(wall, (edgeZ - z) / dz)
	elseif dz < -1e-6 then
		wall = math.min(wall, (-edgeZ - z) / dz)
	end
	if wall < best then
		return math.max(wall, 0), nil
	end
	return math.max(best, 0), hit
end

return PoolSim
