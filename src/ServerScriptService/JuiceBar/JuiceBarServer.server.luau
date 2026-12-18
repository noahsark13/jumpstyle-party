--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.JuiceBar)
local Drinks = require(ReplicatedStorage.JuiceBar.Drinks)

local JUICE_BAR_TIMEOUT_SECONDS = 15

type StationState = {
	station: string?,
	glassPlaced: boolean,
	fruits: { string },
	juiceReps: number,
	minigameActive: boolean,
}

local templates = ReplicatedStorage:WaitForChild("JuiceBar")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local startMinigameRemote = remotes:WaitForChild("JB_StartMinigame") :: RemoteEvent
local minigameResultRemote = remotes:WaitForChild("JB_MinigameResult") :: RemoteEvent
local giveDrinkRemote = remotes:WaitForChild("JB_GiveDrink") :: RemoteEvent
local updateStationRemote = remotes:WaitForChild("JB_UpdateStation") :: RemoteEvent
local sipRemote = remotes:WaitForChild("JB_Sip") :: RemoteEvent

local playerState: { [number]: StationState } = {}

local function getState(player: Player): StationState
	local state = playerState[player.UserId]
	if not state then
		state = {
			station = nil,
			glassPlaced = false,
			fruits = {},
			juiceReps = 0,
			minigameActive = false,
		}
		playerState[player.UserId] = state
	end
	return state
end

local function resetState(player: Player)
	playerState[player.UserId] = nil
end

local function syncStation(player: Player)
	local state = getState(player)
	updateStationRemote:FireClient(player, state.station, {
		glassPlaced = state.glassPlaced,
		fruits = state.fruits,
		juiceReps = state.juiceReps,
		minigameActive = state.minigameActive,
	})
end

local function playerContainers(player: Player): { Instance }
	local containers: { Instance } = {}
	if player.Character then
		table.insert(containers, player.Character)
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		table.insert(containers, backpack)
	end
	return containers
end

local function findTool(player: Player, matches: (Tool) -> boolean): Tool?
	for _, container in playerContainers(player) do
		for _, child in container:GetChildren() do
			if child:IsA("Tool") and matches(child) then
				return child
			end
		end
	end
	return nil
end

local function destroyTools(player: Player, matches: (Tool) -> boolean)
	for _, container in playerContainers(player) do
		for _, child in container:GetChildren() do
			if child:IsA("Tool") and matches(child) then
				child:Destroy()
			end
		end
	end
end

local function isGlass(tool: Tool): boolean
	return tool.Name == "GlassTool"
end

local function isFruit(tool: Tool): boolean
	return string.sub(tool.Name, 1, 10) == "FruitTool_"
end

local function isDrink(tool: Tool): boolean
	return tool:GetAttribute("DrinkType") ~= nil
end

local function fruitTypeOf(instance: Instance): string
	local fruitType = instance:GetAttribute("FruitType")
	return if type(fruitType) == "string" then fruitType else Config.DefaultFruit
end

local function giveTemplate(player: Player, templateName: string)
	local template = templates:FindFirstChild(templateName)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if template and backpack then
		template:Clone().Parent = backpack
	end
end

local function giveDrink(player: Player, drink: { Name: string, Color: Color3, Type: string })
	local template = templates:FindFirstChild("DrinkTool")
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not template or not backpack then
		return
	end

	local tool = template:Clone() :: Tool
	tool:SetAttribute("DrinkName", drink.Name)
	tool:SetAttribute("DrinkColor", drink.Color)
	tool:SetAttribute("SipsLeft", Config.SipsPerDrink)
	tool:SetAttribute("DrinkType", drink.Type)
	tool.ToolTip = drink.Name

	local handle = tool:FindFirstChild("Handle") :: BasePart?
	if handle then
		handle.Color = drink.Color
		local fill = handle:FindFirstChild("LiquidFill") :: BasePart?
		if fill then
			fill.Color = drink.Color
		end
	end

	destroyTools(player, isDrink)
	tool.Parent = backpack
	giveDrinkRemote:FireClient(player, { Name = drink.Name, Color = drink.Color, Type = drink.Type })
end

local function placeGlass(player: Player, station: string)
	local glass = findTool(player, isGlass)
	if not glass then
		return
	end
	glass:Destroy()
	local state = getState(player)
	state.station = station
	state.glassPlaced = true
	state.fruits = {}
	state.juiceReps = 0
	syncStation(player)
end

local function takeFruit(player: Player, station: string, maxFruits: number): string?
	local state = getState(player)
	if not state.glassPlaced or state.station ~= station or state.minigameActive then
		return nil
	end
	if #state.fruits >= maxFruits then
		return nil
	end
	local fruit = findTool(player, isFruit)
	if not fruit then
		return nil
	end
	local fruitType = fruitTypeOf(fruit)
	table.insert(state.fruits, fruitType)
	fruit:Destroy()
	syncStation(player)
	return fruitType
end

local function connectPrompt(parent: Instance?, handler: (Player) -> ())
	local prompt = parent and parent:FindFirstChild("ProximityPrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Triggered:Connect(handler)
	end
end

startMinigameRemote.OnServerEvent:Connect(function(player: Player, station: unknown)
	if station ~= "Blender" then
		return
	end
	local state = getState(player)
	if not state.glassPlaced or state.station ~= "Blender" or #state.fruits == 0 or state.minigameActive then
		return
	end
	state.minigameActive = true
	startMinigameRemote:FireClient(player, "Blender")
end)

minigameResultRemote.OnServerEvent:Connect(function(player: Player, station: unknown, success: unknown)
	if type(success) ~= "boolean" then
		return
	end
	local state = getState(player)
	if not state.minigameActive or state.station ~= station then
		return
	end
	state.minigameActive = false

	if not success then
		if station == "Juicer" and #state.fruits > 0 then
			table.remove(state.fruits)
		end
		syncStation(player)
		return
	end

	if station == "Juicer" then
		state.juiceReps += 1
		if state.juiceReps < Config.JuicerLoadsRequired then
			syncStation(player)
			return
		end
	end

	local drink = Drinks.build(state.fruits, station == "Juicer")
	resetState(player)
	syncStation(player)
	giveDrink(player, drink)
end)

sipRemote.OnServerEvent:Connect(function(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local drink = character:FindFirstChildWhichIsA("Tool")
	if not drink or not isDrink(drink) then
		return
	end
	local sips = drink:GetAttribute("SipsLeft")
	if type(sips) ~= "number" or sips <= 0 then
		return
	end
	sips -= 1
	drink:SetAttribute("SipsLeft", sips)
	if sips <= 0 then
		task.wait(Config.EmptyDrinkRemoveDelaySeconds)
		drink:Destroy()
	end
end)

Players.PlayerRemoving:Connect(resetState)

local juiceBar = workspace:WaitForChild("JuiceBar", JUICE_BAR_TIMEOUT_SECONDS)
if not juiceBar then
	warn("[JuiceBar] Workspace.JuiceBar not found; stations are not wired.")
	return
end

connectPrompt(juiceBar:FindFirstChild("GlassPickupPart"), function(player)
	if not findTool(player, isGlass) then
		giveTemplate(player, "GlassTool")
	end
end)

connectPrompt(juiceBar:FindFirstChild("JuicerGlassZone"), function(player)
	placeGlass(player, "Juicer")
end)

connectPrompt(juiceBar:FindFirstChild("BlenderGlassZone"), function(player)
	placeGlass(player, "Blender")
end)

connectPrompt(juiceBar:FindFirstChild("JuicerHopper"), function(player)
	if takeFruit(player, "Juicer", Config.JuicerLoadsRequired) then
		getState(player).minigameActive = true
		startMinigameRemote:FireClient(player, "Juicer")
	end
end)

connectPrompt(juiceBar:FindFirstChild("BlenderHopper"), function(player)
	takeFruit(player, "Blender", Config.BlenderMaxFruits)
end)

for _, crate in juiceBar:GetChildren() do
	if string.sub(crate.Name, 1, 11) == "FruitCrate_" then
		local box = crate:FindFirstChild("CrateBox")
		if box then
			local fruitType = fruitTypeOf(box)
			connectPrompt(box, function(player)
				destroyTools(player, isFruit)
				giveTemplate(player, "FruitTool_" .. fruitType)
			end)
		end
	end
end
