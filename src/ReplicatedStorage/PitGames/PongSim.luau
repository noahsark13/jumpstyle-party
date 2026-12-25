local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.PitGames)

local G = Config.Pong

export type Cup = { index: number, spot: Vector2 }
export type Contact = { kind: string, at: number, position: Vector3, speed: number }
export type Result = {
	result: string,
	cup: number?,
	rim: boolean,
	bounces: number,
	path: { Vector3 },
	seconds: number,
	firstContact: Vector3?,
	contacts: { Contact },
}

local PongSim = {}

function PongSim.start(side: number): Vector3
	return Vector3.new(side * G.ThrowX, G.ThrowHeight, -side * G.HandSide)
end

function PongSim.launch(start: Vector3, landing: Vector2): Vector3
	local target = Vector3.new(landing.X, G.TableHeight + G.RimHeight + G.BallRadius, landing.Y)
	local apex = math.max(start.Y, target.Y) + G.ArcHeight
	local up = math.sqrt(2 * G.Gravity * (apex - start.Y))
	local rise = up / G.Gravity
	local fall = math.sqrt(2 * (apex - target.Y) / G.Gravity)
	local flat = Vector3.new(target.X - start.X, 0, target.Z - start.Z) / (rise + fall)
	return Vector3.new(flat.X, up, flat.Z)
end

function PongSim.arc(start: Vector3, velocity: Vector3, t: number): Vector3
	return start + velocity * t - Vector3.yAxis * (G.Gravity * t * t / 2)
end

function PongSim.airtime(start: Vector3, velocity: Vector3, landing: Vector2): number
	local flat = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local reach = Vector3.new(landing.X - start.X, 0, landing.Y - start.Z).Magnitude
	return if flat > 0 then reach / flat else 0
end

local function onTable(position: Vector3): boolean
	return math.abs(position.X) <= G.HalfLength and math.abs(position.Z) <= G.HalfWidth
end

function PongSim.run(start: Vector3, velocity: Vector3, cups: { Cup }): Result
	local step = G.SimStep
	local radius = G.BallRadius
	local top = G.TableHeight
	local rimY = top + G.RimHeight
	local rimR = G.RimRadius
	local gravity = Vector3.new(0, -G.Gravity, 0)
	local position, speed = start, velocity
	local path = { start }
	local result: Result = {
		result = "miss",
		cup = nil,
		rim = false,
		bounces = 0,
		path = path,
		seconds = 0,
		firstContact = nil,
		contacts = {},
	}
	local function touch(kind: string, n: number, at: Vector3, force: number)
		table.insert(result.contacts, { kind = kind, at = n * step, position = at, speed = force })
	end
	local rolling = false
	local caught: Cup? = nil
	local steps = math.floor(G.SimSeconds / step)
	local sampleEvery = math.max(1, math.floor(1 / (step * G.SampleRate)))
	for n = 1, steps do
		local before = position
		speed += gravity * step
		position += speed * step
		local ended = false
		for _, cup in cups do
			if caught and caught ~= cup then
				continue
			end
			local flat = Vector2.new(position.X - cup.spot.X, position.Z - cup.spot.Y)
			local distance = flat.Magnitude
			if position.Y < rimY and before.Y >= rimY and distance < rimR - radius * G.SinkMargin then
				result.result = "cup"
				result.cup = cup.index
				ended = true
				break
			end
			if not caught and distance < rimR + radius * 2 then
				local outward = if distance > 1e-4 then flat / distance else Vector2.new(1, 0)
				local lip = Vector3.new(cup.spot.X + outward.X * rimR, rimY, cup.spot.Y + outward.Y * rimR)
				local gap = position - lip
				if
					gap.Magnitude < radius
					and speed.Y < 0
					and position.Y > rimY - radius
					and distance < rimR + radius * G.CatchShare
				then
					local airtime = 2 * G.RattleHop / G.Gravity
					caught = cup
					touch("Rim", n, lip, speed.Magnitude)
					speed = Vector3.new(-flat.X / airtime, G.RattleHop, -flat.Y / airtime)
					position = Vector3.new(position.X, math.max(position.Y, rimY), position.Z)
					result.rim = true
					result.firstContact = result.firstContact or lip
				elseif gap.Magnitude < radius then
					local normal = if gap.Magnitude > 1e-5 then gap.Unit else Vector3.yAxis
					local into = speed:Dot(normal)
					if into < 0 then
						touch("Rim", n, lip, -into)
						speed -= normal * into * (1 + G.RimBounce)
					end
					position = lip + normal * radius
					result.rim = true
					result.firstContact = result.firstContact or lip
				elseif position.Y < rimY and position.Y > top and distance >= rimR and distance < rimR + radius then
					local normal = Vector3.new(outward.X, 0, outward.Y)
					local into = speed:Dot(normal)
					if into < 0 then
						touch("Side", n, position, -into)
						speed -= normal * into * (1 + G.WallBounce)
					end
					position = Vector3.new(
						cup.spot.X + outward.X * (rimR + radius),
						position.Y,
						cup.spot.Y + outward.Y * (rimR + radius)
					)
				end
			end
		end
		if ended then
			table.insert(path, position)
			result.seconds = n * step
			return result
		end
		if onTable(position) and position.Y < top + radius and before.Y >= top + radius - 0.05 then
			result.firstContact = result.firstContact or Vector3.new(position.X, top, position.Z)
			position = Vector3.new(position.X, top + radius, position.Z)
			if speed.Y < 0 then
				if -speed.Y > G.RestSpeed then
					result.bounces += 1
					touch("Table", n, position, -speed.Y)
					speed = Vector3.new(speed.X * G.TableGrip, -speed.Y * G.TableBounce, speed.Z * G.TableGrip)
				else
					rolling = true
					speed = Vector3.new(speed.X, 0, speed.Z)
				end
			end
		end
		if rolling and onTable(position) then
			local flat = Vector3.new(speed.X, 0, speed.Z)
			local slow = math.max(flat.Magnitude - G.RollFriction * step, 0)
			speed = if flat.Magnitude > 1e-4 then flat.Unit * slow else Vector3.zero
			position = Vector3.new(position.X, top + radius, position.Z)
			if slow < G.StopSpeed then
				ended = true
			end
		end
		if position.Y < top - G.DropBelow then
			touch("Floor", n, position, -speed.Y)
			ended = true
		end
		if n % sampleEvery == 0 or ended then
			table.insert(path, position)
		end
		if ended then
			result.seconds = n * step
			return result
		end
	end
	result.seconds = steps * step
	return result
end

function PongSim.at(result: Result, t: number): Vector3
	local path = result.path
	local count = #path
	if count == 1 or result.seconds <= 0 then
		return path[1]
	end
	local f = math.clamp(t / result.seconds, 0, 1) * (count - 1)
	local i = math.floor(f)
	if i >= count - 1 then
		return path[count]
	end
	return path[i + 1]:Lerp(path[i + 2], f - i)
end

return PongSim
