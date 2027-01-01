--!strict
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local TableLayout = {}

TableLayout.TAG = "GameTable"

function TableLayout.tables(): { BasePart }
	local list = {}
	for _, marker in CollectionService:GetTagged(TableLayout.TAG) do
		if marker:IsA("BasePart") and marker:IsDescendantOf(Workspace) then
			table.insert(list, marker)
		end
	end
	return list
end

function TableLayout.hasSeat(marker: Instance, seat: Instance): boolean
	local booth = string.match(seat.Name, "^(.*)_%d+$")
	local listed = marker:GetAttribute("Seats") :: string?
	if not listed then
		return booth == marker.Name
	end
	local names = string.split(listed, ",")
	return table.find(names, seat.Name) ~= nil or (booth ~= nil and table.find(names, booth) ~= nil)
end

return TableLayout
