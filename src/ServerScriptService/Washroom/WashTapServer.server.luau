local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.WashTaps)

local TAP_TAG = "WashTap"
local NUMBER_ATTRIBUTE = "Tap"
local ON_ATTRIBUTE = "On"

local shutOffs: { [Instance]: thread } = {}

local function canReach(player: Player, spot: BasePart, prompt: ProximityPrompt): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character.PrimaryPart
	if not humanoid or not root or humanoid.Health <= 0 then
		return false
	end
	return (root.Position - spot.Position).Magnitude <= prompt.MaxActivationDistance + Config.ReachSlack
end

local function setOn(tap: Instance, prompt: ProximityPrompt, isOn: boolean)
	local number = tap:GetAttribute(NUMBER_ATTRIBUTE)
	for _, other in CollectionService:GetTagged(TAP_TAG) do
		if other:GetAttribute(NUMBER_ATTRIBUTE) == number then
			other:SetAttribute(ON_ATTRIBUTE, isOn)
		end
	end
	prompt.ActionText = if isOn then Config.OffText else Config.OnText
end

local function bind(tap: Instance)
	local spot = tap:FindFirstChild("Spot") :: BasePart?
	local prompt = spot and spot:FindFirstChildOfClass("ProximityPrompt")
	if not spot or not prompt then
		return
	end
	prompt.ActionText = Config.OnText
	prompt.Triggered:Connect(function(player)
		if not canReach(player, spot, prompt) then
			return
		end
		local shutOff = shutOffs[tap]
		if shutOff then
			task.cancel(shutOff)
			shutOffs[tap] = nil
		end
		local isOn = not tap:GetAttribute(ON_ATTRIBUTE)
		setOn(tap, prompt, isOn)
		if isOn then
			shutOffs[tap] = task.delay(Config.RunSeconds, function()
				shutOffs[tap] = nil
				setOn(tap, prompt, false)
			end)
		end
	end)
end

for _, tap in CollectionService:GetTagged(TAP_TAG) do
	bind(tap)
end
