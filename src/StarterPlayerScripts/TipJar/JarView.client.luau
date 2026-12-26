local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("TipJar"))

local STAGE = "Stage"
local ROBUX = "\u{E002}"

local player = Players.LocalPlayer
local placed = Workspace:WaitForChild("TipJars")

local function draw(jar: Model)
	local total = jar:GetAttribute("Total") or 0
	for _, part in jar:GetChildren() do
		local stage = part:GetAttribute(STAGE)
		if stage and part:IsA("BasePart") then
			part.LocalTransparencyModifier = if total >= Config.Stages[stage] then 0 else 1
		end
	end
	local face = jar:WaitForChild("Tag"):WaitForChild("Face")
	face.Title.Text = Config.TagTitle
	face.Owner.Text = jar:GetAttribute("OwnerName") or ""
	face.Total.Visible = total > 0
	face.Total.Text = string.format(Config.TotalText, `{ROBUX}{total}`)
end

local function watch(jar: Instance)
	if not jar:IsA("Model") or not jar:GetAttribute("Owner") then
		return
	end
	jar:GetAttributeChangedSignal("Total"):Connect(function()
		draw(jar)
	end)
	draw(jar)
end

local function watchPlaced(jar: Instance)
	watch(jar)
	local name = jar:WaitForChild("NameTag")
	name.Title.Text = string.format(Config.NameText, jar:GetAttribute("OwnerName") or "")
	name.Enabled = true
	if jar:GetAttribute("Owner") == player.UserId then
		local handle = (jar :: Model).PrimaryPart
		local prompt = handle and handle:WaitForChild(Config.Prompt.Name)
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.ActionText = Config.Prompt.PickUpText
		end
	end
end

local function watchCharacter(character: Model)
	character.ChildAdded:Connect(function(tool)
		if tool:IsA("Tool") and tool:GetAttribute("TipJar") then
			watch(tool:WaitForChild("TipJar"))
		end
	end)
end

local function watchPlayer(other: Player)
	other.CharacterAdded:Connect(watchCharacter)
	if other.Character then
		watchCharacter(other.Character)
	end
end

placed.ChildAdded:Connect(watchPlaced)
for _, jar in placed:GetChildren() do
	task.spawn(watchPlaced, jar)
end
Players.PlayerAdded:Connect(watchPlayer)
for _, other in Players:GetPlayers() do
	watchPlayer(other)
end
