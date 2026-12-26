--!strict
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("BottleService"))

local TableShare = {}

TableShare.ATTRIBUTE = "Table"

local function flatGap(from: Vector3, to: Vector3): number
	return Vector3.new(from.X - to.X, 0, from.Z - to.Z).Magnitude
end

local function standingNear(position: Vector3, reach: number): (number?, number)
	local best, nearest = nil, math.min(reach, Config.Standing.reach)
	for _, top in CollectionService:GetTagged(Config.Standing.tag) do
		local id = top:GetAttribute(TableShare.ATTRIBUTE)
		if id and top:IsA("BasePart") then
			local away = flatGap(top.Position, position)
			if away < nearest and math.abs(top.Position.Y - position.Y) < Config.TableHeightReach then
				best, nearest = id, away
			end
		end
	end
	return best :: number?, nearest
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

function TableShare.tableOf(player: Player): number?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	return seat and seat:GetAttribute(TableShare.ATTRIBUTE) :: number?
end

function TableShare.tableNear(position: Vector3, reach: number): number?
	local club = Workspace:FindFirstChild("Club")
	local seats = club and club:FindFirstChild("Seats")
	local best, gap = standingNear(position, reach)
	if not seats then
		return best
	end
	local nearest = if best then gap else reach
	for _, seat in seats:GetChildren() do
		local id = seat:GetAttribute(TableShare.ATTRIBUTE)
		if id and seat:IsA("BasePart") then
			local away = flatGap(seat.Position, position)
			if away < nearest and math.abs(seat.Position.Y - position.Y) < Config.TableHeightReach then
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
	local root = rootOf(player)
	if not root then
		return nil
	end
	return TableShare.tableNear(root.Position, Config.OrderReach)
end

function TableShare.canUse(player: Player, item: Instance): boolean
	local id = item:GetAttribute(TableShare.ATTRIBUTE)
	if not id then
		return false
	end
	if item:GetAttribute("BuyerId") == player.UserId or TableShare.tableOf(player) == id then
		return true
	end
	local root = rootOf(player)
	return root ~= nil and standingNear(root.Position, Config.Standing.reach) == id
end

function TableShare.shareNotice(item: Instance): string
	local id = item:GetAttribute(TableShare.ATTRIBUTE)
	for _, top in CollectionService:GetTagged(Config.Standing.tag) do
		if top:GetAttribute(TableShare.ATTRIBUTE) == id then
			return "StandToShare"
		end
	end
	return "SitToShare"
end

return TableShare
