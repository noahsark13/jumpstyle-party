local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Intro"))

local player = Players.LocalPlayer

local GuestHider = {}

local hidden: { [Model]: Enum.HumanoidDisplayDistanceType } = {}

local function veil(character: Model, amount: number)
	for _, instance in character:GetDescendants() do
		if instance:IsA("BasePart") or instance:IsA("Decal") then
			instance.LocalTransparencyModifier = amount
		end
	end
end

local function show(character: Model, nameTag: Enum.HumanoidDisplayDistanceType)
	hidden[character] = nil
	veil(character, 0)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = nameTag
	end
end

function GuestHider.update()
	for _, guest in Players:GetPlayers() do
		local character = guest.Character
		local root = character and character.PrimaryPart
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if guest == player or not root or not humanoid then
			continue
		end
		if root.Position.Z < Config.Threshold.Z then
			if not hidden[character] then
				hidden[character] = humanoid.DisplayDistanceType
				humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			end
			veil(character, 1)
		elseif hidden[character] then
			show(character, hidden[character])
		end
	end
end

function GuestHider.stop()
	for character, nameTag in hidden do
		show(character, nameTag)
	end
end

return GuestHider
