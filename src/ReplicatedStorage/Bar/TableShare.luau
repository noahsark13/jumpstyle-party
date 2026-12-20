--!strict
local TableShare = {}

TableShare.ATTRIBUTE = "Table"

function TableShare.tableOf(player: Player): number?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	return seat and seat:GetAttribute(TableShare.ATTRIBUTE) :: number?
end

function TableShare.canUse(player: Player, item: Instance): boolean
	local id = item:GetAttribute(TableShare.ATTRIBUTE)
	if not id then
		return false
	end
	return item:GetAttribute("BuyerId") == player.UserId or TableShare.tableOf(player) == id
end

return TableShare
