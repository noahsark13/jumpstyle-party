local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.PitGames)

local D = Config.Darts
local G = Config.Pong

local Boards = {}

function Boards.dartHit(right: number, up: number)
	local rings = D.Rings
	local r = math.sqrt(right * right + up * up) / D.FaceRadius
	if r < rings.Bull then
		return { points = 50, label = "Bull", number = 25, multiple = 2 }
	elseif r < rings.OuterBull then
		return { points = 25, label = "25", number = 25, multiple = 1 }
	elseif r >= rings.DoubleOut then
		return { points = 0, label = "Miss", number = 0, multiple = 0 }
	end
	local angle = math.deg(math.atan2(up, right))
	local index = math.floor(((90 - angle + 9) % 360) / 18) + 1
	local number = D.Sectors[index]
	if r >= rings.DoubleIn then
		return { points = number * 2, label = `D{number}`, number = number, multiple = 2 }
	elseif r >= rings.TrebleIn and r < rings.TrebleOut then
		return { points = number * 3, label = `T{number}`, number = number, multiple = 3 }
	end
	return { points = number, label = tostring(number), number = number, multiple = 1 }
end

function Boards.dartScore(right: number, up: number): (number, string)
	local hit = Boards.dartHit(right, up)
	return hit.points, hit.label
end

function Boards.wireDistance(right: number, up: number): number
	local radius = math.sqrt(right * right + up * up)
	local best = math.huge
	for _, ring in D.Rings do
		best = math.min(best, math.abs(radius - ring * D.FaceRadius))
	end
	if radius >= D.Rings.OuterBull * D.FaceRadius and radius < D.Rings.DoubleOut * D.FaceRadius then
		local angle = (90 - math.deg(math.atan2(up, right)) + 9) % 18
		local off = math.min(angle, 18 - angle)
		best = math.min(best, math.rad(off) * radius)
	end
	return best
end

function Boards.dartLanding(right: number, up: number, speed: number, drift: number)
	local ratio = speed / D.FlickIdeal
	local high = 0
	if ratio > 1 + D.FlickTolerance then
		high = (ratio - 1 - D.FlickTolerance) * D.HeightPerFlick
	elseif ratio < 1 - D.FlickTolerance then
		high = (ratio - 1 + D.FlickTolerance) * D.HeightPerFlick * 2
	end
	local side = 0
	if math.abs(drift) > D.SideDeadZone then
		side = (drift - math.sign(drift) * D.SideDeadZone) * D.SidePerFlick
	end
	local note = nil
	if high > 0.04 then
		note = "Too hard"
	elseif high < -0.04 then
		note = "Too soft"
	elseif side > 0.04 then
		note = "Pulled right"
	elseif side < -0.04 then
		note = "Pulled left"
	end
	return right + side, up + high, note
end

local SEGMENTS = {}
for n = 20, 1, -1 do
	table.insert(SEGMENTS, { `T{n}`, n * 3 })
end
table.insert(SEGMENTS, { "Bull", 50 })
for n = 20, 1, -1 do
	table.insert(SEGMENTS, { tostring(n), n })
end
table.insert(SEGMENTS, { "25", 25 })
for n = 20, 1, -1 do
	table.insert(SEGMENTS, { `D{n}`, n * 2 })
end

function Boards.checkout(left: number, darts: number): string?
	if left <= 0 then
		return nil
	end
	for _, a in SEGMENTS do
		if a[2] == left then
			return a[1]
		end
	end
	if darts < 2 then
		return nil
	end
	for _, a in SEGMENTS do
		for _, b in SEGMENTS do
			if a[2] + b[2] == left then
				return `{a[1]} {b[1]}`
			end
		end
	end
	if darts < 3 then
		return nil
	end
	for _, a in SEGMENTS do
		for _, b in SEGMENTS do
			local rest = left - a[2] - b[2]
			if rest > 0 then
				for _, c in SEGMENTS do
					if c[2] == rest then
						return `{a[1]} {b[1]} {c[1]}`
					end
				end
			end
		end
	end
	return nil
end

function Boards.dartFace(model: Model): CFrame
	local c = D.BoardCenter
	return model:GetPivot() * CFrame.new(c[1], c[2], c[3])
end

function Boards.dartPoint(model: Model, right: number, up: number): Vector3
	return (Boards.dartFace(model) * CFrame.new(-right, up, 0)).Position
end

function Boards.pongLanding(side: number, aimX: number, aimZ: number, power: number): Vector2
	local origin = Vector2.new(side * G.ThrowX, 0)
	local toward = Vector2.new(aimX, aimZ) - origin
	local direction = if toward.Magnitude > 1e-3 then toward.Unit else Vector2.new(-side, 0)
	return origin + direction * (G.MinReach + math.clamp(power, 0, 1) * (G.MaxReach - G.MinReach))
end

function Boards.cupSpots(side: number): { Vector2 }
	local spots = {}
	local rowStep = G.CupSpacing * math.cos(math.rad(30))
	for row = 0, 3 do
		local count = 4 - row
		for i = 0, count - 1 do
			table.insert(spots, Vector2.new(side * (G.FirstCupX - row * rowStep), (i - (count - 1) / 2) * G.CupSpacing))
		end
	end
	return spots
end

return Boards
