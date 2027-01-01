local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.TipJar)
local Grants = require(ServerScriptService.Shop.Grants)
local PassConfig = require(ReplicatedStorage.Config.Passes).TipJar
local Passes = require(ServerScriptService.Passes.Passes)
local Placement = require(ReplicatedStorage.Bar.Placement)
local PlacementConfig = require(ReplicatedStorage.Config.Bartending).Placement
local Profiles = require(ServerScriptService.Profiles.Profiles)
local TipNews = require(ServerScriptService.Profiles.TipNews)

local OWNED = require(ReplicatedStorage.Config.Profiles).Tips.JarAttribute
local LOAD_STEP = 0.5

type Jar = { tool: Tool?, model: Model?, away: boolean, total: number, actedAt: number }

local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TipJar_Action") :: RemoteEvent
local noticeRemote = ReplicatedStorage.Remotes:WaitForChild("Bar_Notice") :: RemoteEvent
local template = ReplicatedStorage:WaitForChild("PartyProps"):WaitForChild("TipJar") :: Model

local placed = Instance.new("Folder")
placed.Name = "TipJars"
placed.Parent = Workspace

local jars: { [Player]: Jar } = {}
local joining: { [Player]: boolean } = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then character.PrimaryPart else nil
end

local function describe(player: Player, model: Model, total: number)
	model:SetAttribute("Owner", player.UserId)
	model:SetAttribute("OwnerName", player.DisplayName)
	model:SetAttribute("Total", total)
end

local function makeTool(player: Player, jar: Jar): Tool
	local tool = Instance.new("Tool")
	tool.Name = PassConfig.Name
	tool.ToolTip = Config.ToolTip
	tool.CanBeDropped = false
	tool:SetAttribute("TipJar", true)
	local model = template:Clone()
	describe(player, model, jar.total)
	local handle = model.PrimaryPart :: BasePart
	handle.Name = "Handle"
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.Massless = true
			if part ~= handle then
				local weld = Instance.new("Weld")
				weld.Part0 = handle
				weld.Part1 = part
				weld.C0 = handle.CFrame:ToObjectSpace(part.CFrame)
				weld.Parent = part
			end
		end
	end
	tool.Grip = template:GetAttribute("Grip")
	handle.Parent = tool
	model.Parent = tool
	return tool
end

local function dropTool(jar: Jar)
	if jar.tool then
		jar.tool:Destroy()
		jar.tool = nil
	end
end

local function dropModel(jar: Jar)
	if jar.model then
		jar.model:Destroy()
		jar.model = nil
	end
end

local function publish(player: Player, jar: Jar)
	player:SetAttribute(OWNED, not jar.away)
end

local function pack(player: Player)
	local jar = jars[player]
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not jar or not backpack or jar.away or jar.model then
		return
	end
	local parent = jar.tool and jar.tool.Parent
	if parent == nil or (parent ~= backpack and parent ~= player.Character) then
		dropTool(jar)
		jar.tool = makeTool(player, jar)
		jar.tool.Parent = backpack
	end
end

local function hold(player: Player, jar: Jar)
	pack(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and jar.tool then
		humanoid:EquipTool(jar.tool)
	end
end

local function pickUp(player: Player, jar: Jar)
	dropModel(jar)
	hold(player, jar)
end

local function inReach(root: BasePart, position: Vector3): boolean
	return (root.Position - position).Magnitude <= Config.Prompt.Distance + Config.Prompt.ReachSlack
end

local function addPrompt(player: Player, jar: Jar, model: Model)
	local rules = Config.Prompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = rules.Name
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.ActionText = rules.TipText
	prompt.KeyboardKeyCode = rules.Key
	prompt.GamepadKeyCode = rules.Gamepad
	prompt.MaxActivationDistance = rules.Distance
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function(other: Player)
		local root = rootOf(other)
		if other == player and root and inReach(root, model:GetPivot().Position) then
			pickUp(player, jar)
		end
	end)
	prompt.Parent = model.PrimaryPart
end

local function setDown(player: Player, jar: Jar, position: unknown)
	local root = rootOf(player)
	local tool = jar.tool
	if not root or not tool or tool.Parent ~= player.Character then
		return
	elseif typeof(position) ~= "Vector3" or position ~= position then
		return
	elseif (root.Position - position).Magnitude > Config.Reach + Config.Prompt.ReachSlack then
		noticeRemote:FireClient(player, "TooFar")
		return
	end
	local feet = Placement.feet(player.Character :: Model)
	local surface = feet and Placement.surfaceAt(position, feet)
	if not surface then
		noticeRemote:FireClient(player, "SetAtTable")
		return
	end
	surface = Placement.centered(surface, Config.Radius)
	if not Placement.isFree(surface, Config.Radius, Placement.obstacles()) then
		noticeRemote:FireClient(player, "NoRoom")
		return
	end
	local model = template:Clone()
	local toward = (root.Position - surface) * Vector3.new(1, 0, 1)
	local facing = if toward.Magnitude > 0.1 then toward.Unit else root.CFrame.LookVector
	local at = CFrame.lookAlong(surface, facing)
	describe(player, model, jar.total)
	model:SetAttribute("Home", at)
	model:SetAttribute("Radius", Config.Radius)
	model:PivotTo(at)
	model:AddTag(PlacementConfig.fixtureTag)
	jar.model = model
	dropTool(jar)
	addPrompt(player, jar, model)
	model.Parent = placed
end

local function setAway(player: Player, jar: Jar, away: boolean)
	local party = Profiles.partyOf(player)
	if party then
		party.away[OWNED] = if away then true else nil
	end
	jar.away = away
	if away then
		dropTool(jar)
		dropModel(jar)
	else
		hold(player, jar)
	end
	publish(player, jar)
end

local function give(player: Player, isNew: boolean?)
	if jars[player] or joining[player] then
		return
	end
	joining[player] = true
	while player.Parent and not Profiles.isLoaded(player) do
		task.wait(LOAD_STEP)
	end
	joining[player] = nil
	if not player.Parent then
		return
	end
	local party = Profiles.partyOf(player)
	if isNew and party then
		party.away[OWNED] = true
	end
	local jar: Jar = {
		tool = nil,
		model = nil,
		away = party ~= nil and party.away[OWNED] == true,
		total = 0,
		actedAt = -math.huge,
	}
	jars[player] = jar
	player.CharacterAdded:Connect(function()
		player:WaitForChild("Backpack")
		pack(player)
	end)
	pack(player)
	publish(player, jar)
end

TipNews.Tipped:Connect(function(userId: number, amount: number)
	for player, jar in jars do
		if player.UserId == userId then
			jar.total += amount
			for _, holder in { jar.model :: any, jar.tool and jar.tool:FindFirstChildOfClass("Model") } do
				holder:SetAttribute("Total", jar.total)
			end
		end
	end
end)

Passes.watch(PassConfig.PassId, give)
actionRemote.OnServerEvent:Connect(function(player: Player, action: unknown, position: unknown)
	local jar = jars[player]
	if not jar then
		if action == "Buy" then
			Passes.prompt(player, PassConfig.PassId, give)
		end
		return
	end
	local now = os.clock()
	if now - jar.actedAt < Config.ActionGap then
		return
	end
	jar.actedAt = now
	if action == "SetDown" then
		setDown(player, jar, position)
	elseif action == "Pack" then
		setAway(player, jar, not jar.away)
	end
end)
Grants.add("TipJar", PassConfig.Name, function(player: Player): (boolean, string?)
	if jars[player] then
		return false, `{player.DisplayName} already has that`
	end
	give(player, true)
	return true, nil
end)
Players.PlayerRemoving:Connect(function(player: Player)
	local jar = jars[player]
	jars[player] = nil
	joining[player] = nil
	if jar then
		dropModel(jar)
	end
end)
