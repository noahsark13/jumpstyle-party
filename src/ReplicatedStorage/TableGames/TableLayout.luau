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

return TableLayout
