--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("BottleService"))

local TableShare = {}

TableShare.ATTRIBUTE = "Table"

function TableShare.tableOf(player: Player): number?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	return seat and seat:GetAttribute(TableShare.ATTRIBUTE) :: number?
end

function TableShare.tableNear(position: Vector3, reach: number): number?
	local club = Workspace:FindFirstChild("Club")
	local seats = club and club:FindFirstChild("Seats")
	if not seats then
		return nil
	end
	local best, nearest = nil, reach
	for _, seat in seats:GetChildren() do
		local id = seat:GetAttribute(TableShare.ATTRIBUTE)
		if id and seat:IsA("BasePart") then
			local offset = seat.Position - position
			local away = Vector3.new(offset.X, 0, offset.Z).Magnitude
			if away < nearest and math.abs(offset.Y) < Config.TableHeightReach then
				best, nearest = id, away
			end
		end
	end
	return best :: number?
end

function TableShare.orderTableOf(player: Player): number?
	local seated = TableShare.tableOf(player)
	if seated then
		return seated
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return nil
	end
	return TableShare.tableNear(root.Position, Config.OrderReach)
end

function TableShare.canUse(player: Player, item: Instance): boolean
	local id = item:GetAttribute(TableShare.ATTRIBUTE)
	if not id then
		return false
	end
	return item:GetAttribute("BuyerId") == player.UserId or TableShare.tableOf(player) == id
end

return TableShare
