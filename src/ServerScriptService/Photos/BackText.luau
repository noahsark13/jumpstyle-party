local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Config.Photos)
local PlayerText = require(ServerScriptService.Profiles.PlayerText)

local SPELLED_LENGTH = 2

export type Box = { any }

local BackText = {}

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function rounded(value: number): number
	return math.round(value * 1000) / 1000
end

local function bare(text: string): string
	return (string.gsub(text, "%s", ""))
end

local function joined(boxes: { Box }): string
	local order = table.clone(boxes)
	table.sort(order, function(first, second)
		if first[3] == second[3] then
			return first[2] < second[2]
		end
		return first[3] < second[3]
	end)
	local text = ""
	local lastLength = math.huge
	for _, box in order do
		local length = utf8.len(box[1]) or 0
		local spelled = length <= SPELLED_LENGTH and lastLength <= SPELLED_LENGTH
		text ..= (if spelled then "" else " ") .. box[1]
		lastLength = length
	end
	return string.gsub(text, "^%s+", "")
end

function BackText.read(player: Player, raw: any, limits: any?, strict: boolean?): ({ Box }?, string?)
	local Back = limits or Config.Back
	if type(raw) ~= "table" or #raw > Back.Most then
		return nil, nil
	end
	local boxes = {}
	for index = 1, #raw do
		local box = raw[index]
		if type(box) ~= "table" then
			return nil, nil
		end
		for part = 2, 6 do
			if not isNumber(box[part]) then
				return nil, nil
			end
		end
		if not Back.Inks[box[6]] then
			return nil, nil
		end
		local text, problem = PlayerText.clean(player, box[1], Back.Length)
		if not text then
			return nil, problem
		elseif strict and bare(text) ~= bare(box[1]) then
			return nil, Config.Text.blocked
		elseif text ~= "" then
			table.insert(boxes, {
				text,
				rounded(math.clamp(box[2], 0, 1)),
				rounded(math.clamp(box[3], 0, 1)),
				rounded(math.clamp(box[4], Back.Smallest, Back.Largest)),
				math.round(box[5]) % 360,
				box[6],
			})
		end
	end
	if #boxes > 1 then
		local whole = joined(boxes)
		local cleaned, problem = PlayerText.clean(player, whole, Back.Most * (Back.Length + 1))
		if not cleaned then
			return nil, problem
		elseif cleaned ~= whole then
			return nil, Config.Text.blocked
		end
	end
	return boxes, nil
end

return BackText
