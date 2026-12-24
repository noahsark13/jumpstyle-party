local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.Doors).Cubicle

local DOOR_TAG = "CubicleDoor"
local NUMBER_ATTRIBUTE = "Cubicle"
local OPEN_ATTRIBUTE = "Open"

local function setOpen(number: number, isOpen: boolean)
	for _, door in CollectionService:GetTagged(DOOR_TAG) do
		if door:GetAttribute(NUMBER_ATTRIBUTE) == number then
			door:SetAttribute(OPEN_ATTRIBUTE, isOpen)
		end
	end
end

local function canReach(player: Player, spot: BasePart, prompt: ProximityPrompt): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character.PrimaryPart
	if not humanoid or not root or humanoid.Health <= 0 then
		return false
	end
	return (root.Position - spot.Position).Magnitude <= prompt.MaxActivationDistance + Config.ReachSlack
end

local function bind(door: Instance)
	local spot = door:FindFirstChild("Spot")
	local prompt = spot and spot:FindFirstChildOfClass("ProximityPrompt")
	if not prompt then
		return
	end
	local number = door:GetAttribute(NUMBER_ATTRIBUTE)
	prompt.ActionText = Config.OpenText
	prompt.Triggered:Connect(function(player)
		if not prompt.Enabled or not canReach(player, spot, prompt) then
			return
		end
		local isOpen = not door:GetAttribute(OPEN_ATTRIBUTE)
		setOpen(number, isOpen)
		prompt.ActionText = if isOpen then Config.CloseText else Config.OpenText
		prompt.Enabled = false
		task.wait(Config.SwingSeconds)
		prompt.Enabled = true
	end)
end

for _, door in CollectionService:GetTagged(DOOR_TAG) do
	bind(door)
end
