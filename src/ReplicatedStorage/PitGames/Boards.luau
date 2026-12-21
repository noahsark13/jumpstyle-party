local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.PitGames)

local D = Config.Darts
local G = Config.Pong

local Boards = {}

function Boards.dartScore(right: number, up: number): (number, string)
	local rings = D.Rings
	local r = math.sqrt(right * right + up * up) / D.FaceRadius
	if r < rings.Bull then
		return 50, "Bull"
	elseif r < rings.OuterBull then
		return 25, "25"
	elseif r >= rings.DoubleOut then
		return 0, "Miss"
	end
	local angle = math.deg(math.atan2(up, right))
	local index = math.floor(((90 - angle + 9) % 360) / 18) + 1
	local number = D.Sectors[index]
	if r >= rings.DoubleIn then
		return number * 2, `D{number}`
	elseif r >= rings.TrebleIn and r < rings.TrebleOut then
		return number * 3, `T{number}`
	end
	return number, tostring(number)
end

function Boards.dartFace(model: Model): CFrame
	local c = D.BoardCenter
	return model:GetPivot() * CFrame.new(c[1], c[2], c[3])
end

function Boards.dartPoint(model: Model, right: number, up: number): Vector3
	return (Boards.dartFace(model) * CFrame.new(-right, up, 0)).Position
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
