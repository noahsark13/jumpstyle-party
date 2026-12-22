export type Point = { eye: Vector3, look: Vector3, outdoors: number, muffle: number, gate: number }

local SAMPLES_PER_SEGMENT = 24

local WalkPath = {}
WalkPath.__index = WalkPath

local function spline(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: number): Vector3
	local t2 = t * t
	local t3 = t2 * t
	return (b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * t2 + (b * 3 - a - c * 3 + d) * t3) / 2
end

local function sample(points: { Point }, index: number, t: number): Point
	local before = points[math.max(index - 1, 1)]
	local from = points[index]
	local to = points[index + 1]
	local after = points[math.min(index + 2, #points)]
	return {
		eye = spline(before.eye, from.eye, to.eye, after.eye, t),
		look = spline(before.look, from.look, to.look, after.look, t),
		outdoors = math.lerp(from.outdoors, to.outdoors, t),
		muffle = math.lerp(from.muffle, to.muffle, t),
		gate = math.lerp(from.gate, to.gate, t),
	}
end

function WalkPath.new(points: { Point })
	local marks = { { distance = 0, index = 1, t = 0 } }
	local distance = 0
	local previous = points[1].eye
	for index = 1, #points - 1 do
		for step = 1, SAMPLES_PER_SEGMENT do
			local t = step / SAMPLES_PER_SEGMENT
			local eye = sample(points, index, t).eye
			distance += (eye - previous).Magnitude
			previous = eye
			table.insert(marks, { distance = distance, index = index, t = t })
		end
	end
	return setmetatable({ points = points, marks = marks, length = distance }, WalkPath)
end

function WalkPath.at(self, distance: number): Point
	local marks = self.marks
	local low, high = 1, #marks
	while high - low > 1 do
		local middle = (low + high) // 2
		if marks[middle].distance <= distance then
			low = middle
		else
			high = middle
		end
	end
	local from, to = marks[low], marks[high]
	local span = to.distance - from.distance
	local along = if span > 0 then math.clamp((distance - from.distance) / span, 0, 1) else 1
	local startT = if from.index == to.index then from.t else 0
	return sample(self.points, to.index, math.lerp(startT, to.t, along))
end

return WalkPath
