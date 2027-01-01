local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Hotbar"))
local Party = require(ReplicatedStorage.Config:WaitForChild("Party"))
local PhotoLooks = require(ReplicatedStorage.Config:WaitForChild("PhotoLooks"))

local CAMERA = "Camera"
local TIP_JAR = "TipJar"
local PAIR = "(%d+)=([%w/]+)"

export type Layout = { [string]: number }

local HotbarLayout = {}

local function isKnown(key: string): boolean
	if key == CAMERA or key == TIP_JAR or Party.Items[key] then
		return true
	end
	local look, copy = string.match(key, `^{CAMERA}/(%w+)/(%d%d?)$`)
	return look ~= nil and copy ~= nil and PhotoLooks.Looks[look] ~= nil
end

function HotbarLayout.keyOf(tool: Tool, isTaken: (key: string) -> boolean): string?
	local item = tool:GetAttribute("PartyItem")
	if item then
		return item
	elseif tool:GetAttribute("TipJar") then
		return TIP_JAR
	elseif tool:GetAttribute("PhotoItem") ~= CAMERA then
		return nil
	end
	local look = tool:GetAttribute("Look")
	if not look then
		return CAMERA
	end
	local copy = 1
	while isTaken(`{CAMERA}/{look}/{copy}`) do
		copy += 1
	end
	return `{CAMERA}/{look}/{copy}`
end

function HotbarLayout.read(text: string): Layout
	local layout: Layout = {}
	local taken = {}
	for slotText, key in string.gmatch(text, PAIR) do
		local slot = tonumber(slotText) :: number
		if slot >= 1 and slot <= Config.LastSlot and not taken[slot] and not layout[key] and isKnown(key) then
			layout[key] = slot
			taken[slot] = true
		end
	end
	return layout
end

function HotbarLayout.write(layout: Layout): string
	local pairsList = {}
	for key, slot in layout do
		table.insert(pairsList, { key = key, slot = slot })
	end
	table.sort(pairsList, function(first, second)
		return first.slot < second.slot
	end)
	local parts = {}
	for _, pair in pairsList do
		table.insert(parts, `{pair.slot}={pair.key}`)
	end
	return table.concat(parts, ";")
end

return HotbarLayout
