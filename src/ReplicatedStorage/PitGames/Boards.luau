local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.PitGames)

local D = Config.Darts
local G = Config.Pong

local MOVED = 0.02

local Boards = {}

function Boards.releaseSeconds(body): number
	return body.WindupSeconds + body.SnapSeconds * body.LetGoShare
end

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

function Boards.dartRing(spread: number): number
	return D.RingMin + (D.RingMax - D.RingMin) * math.clamp(spread, 0, 1)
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

function Boards.rackSpots(side: number, rows: { number }): { Vector2 }
	local spots = {}
	local rowStep = G.CupSpacing * math.cos(math.rad(30))
	local back = G.FirstCupX - (#G.Rack - #rows) / 2 * rowStep
	for row, count in rows do
		for i = 0, count - 1 do
			table.insert(spots, Vector2.new(side * (back - (row - 1) * rowStep), (i - (count - 1) / 2) * G.CupSpacing))
		end
	end
	return spots
end

function Boards.cupSpots(side: number): { Vector2 }
	return Boards.rackSpots(side, G.Rack)
end

function Boards.rerack(side: number, standing: { [number]: Vector2 }): { [number]: Vector2 }?
	local indices = {}
	for index in standing do
		table.insert(indices, index)
	end
	local rows = G.Reracks[#indices]
	if not rows then
		return nil
	end
	local spots = Boards.rackSpots(side, rows)
	local function cost(cup: number, slot: number): number
		local offset = spots[slot] - standing[indices[cup]]
		return offset:Dot(offset)
	end
	local improved = true
	while improved do
		improved = false
		for a = 1, #indices - 1 do
			for b = a + 1, #indices do
				if cost(a, b) + cost(b, a) < cost(a, a) + cost(b, b) - 1e-6 then
					spots[a], spots[b] = spots[b], spots[a]
					improved = true
				end
			end
		end
	end
	local placed = {}
	local moved = false
	for cup, index in indices do
		placed[index] = spots[cup]
		moved = moved or (spots[cup] - standing[index]).Magnitude > MOVED
	end
	return if moved then placed else nil
end

return Boards
