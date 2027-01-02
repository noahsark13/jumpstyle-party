local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Analytics = require(ServerScriptService.Profiles.Analytics)
local BarAreas = require(ReplicatedStorage.Bar.BarAreas)
local BottleAim = require(ReplicatedStorage.Bar.BottleAim)
local BottlePrice = require(ReplicatedStorage.Bar.BottlePrice)
local BottleService = require(ReplicatedStorage.Config.BottleService)
local Cash = require(ServerScriptService.Cash.Cash)
local ChampagneGlow = require(script.Parent.ChampagneGlow)
local Config = require(ReplicatedStorage.Config.Bartending)
local DrinkEffects = require(ReplicatedStorage.Bar.DrinkEffects)
local Drinking = require(ReplicatedStorage.Config.Drinking)
local Drinks = require(ReplicatedStorage.Bar.Drinks)
local Drunkenness = require(script.Parent.Drunkenness)
local GlassRules = require(ReplicatedStorage.Bar.GlassRules)
local GlassShapes = require(ReplicatedStorage.Bar.GlassShapes)
local Grants = require(ServerScriptService.Shop.Grants)
local Orders = require(script.Parent.Orders)
local Placement = require(ReplicatedStorage.Bar.Placement)
local Profiles = require(ServerScriptService.Profiles.Profiles)
local Purchases = require(ServerScriptService.Shop.Purchases)
local ShopConfig = require(ReplicatedStorage.Config.Shop)
local TableShare = require(ReplicatedStorage.Bar.TableShare)
local TableSpots = require(script.Parent.TableSpots)

local PREPARING, SERVED, TAKEN, OPEN = GlassRules.PREPARING, GlassRules.SERVED, GlassRules.TAKEN, GlassRules.OPEN
local AMOUNT_EPSILON = Config.EmptyOunces
local GRIP_TOLERANCE = 1.5
local SHAKER = "Shaker"
local Champagne = BottleService.Champagne

type Glass = {
	model: Model,
	kind: string,
	capacity: number,
	layers: { Drinks.Layer },
	extras: { [string]: number },
	shaken: boolean,
	drunk: number,
	ordered: boolean,
	owner: number,
	maker: number?,
	touched: number,
	placed: number?,
	syncedAt: number,
	tool: Tool?,
}
type TableBottle = {
	model: Model,
	left: number,
	pressure: number,
	emptiedAt: number?,
	tool: Tool?,
	glassKind: string?,
	owed: number?,
	set: { Instance }?,
	placedAt: Vector3?,
}
type Work = {
	kind: "Pour" | "Tap" | "Shake" | "Chug",
	source: Instance,
	glass: Glass?,
	ingredient: string?,
	goal: number?,
	elapsed: number,
}

local remotes = ReplicatedStorage.Remotes
local actionRemote = remotes.Bar_Action :: RemoteEvent
local noticeRemote = remotes.Bar_Notice :: RemoteEvent
local templates = ReplicatedStorage:WaitForChild("Barware")
local bar = Workspace:WaitForChild("Club"):WaitForChild("Bar")
local stations = bar:WaitForChild("Stations")
local staffArea = bar:WaitForChild("StaffArea") :: BasePart
local seats = Workspace.Club:WaitForChild("Seats")

local items = Instance.new("Folder")
items.Name = "BarItems"
items.Parent = Workspace

local stowed = Instance.new("Folder")
stowed.Name = "StowedDrinks"
stowed.Parent = ServerStorage

local glasses: { [Instance]: Glass } = {}
local tableBottles: { [Instance]: TableBottle } = {}
local tableUsed: { [number]: number } = {}
local lastBottle: { [Player]: number } = {}
local glassesWanted: { [Player]: number } = {}
local held: { [Player]: Model } = {}
local work: { [Player]: Work } = {}
local lastAction: { [Player]: number } = {}
local lastSip: { [Player]: number } = {}
local lastAim: { [Player]: number } = {}

local function notify(player: Player, notice: string)
	noticeRemote:FireClient(player, notice)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function isStaff(player: Player, root: BasePart): boolean
	return BarAreas.canServe(player, staffArea, root.Position)
end

local function inReach(root: BasePart, position: Vector3, reach: number): boolean
	return (root.Position - position).Magnitude <= reach + GRIP_TOLERANCE
end

local function homeOf(instance: Instance): Vector3
	local home = instance:GetAttribute("Home")
	if home then
		return home.Position
	end
	return (instance :: PVInstance):GetPivot().Position
end

local function stands(): { Attachment }
	local list = {}
	for _, station in stations:GetChildren() do
		for _, tap in station.Taps:GetChildren() do
			table.insert(list, tap.Hit.Stand)
		end
	end
	return list
end

local function sync(glass: Glass)
	glass.syncedAt = os.clock()
	glass.touched = os.clock()
	glass.model:SetAttribute("Layers", Drinks.encode(glass.layers))
	glass.model:SetAttribute("Fullest", math.max(glass.model:GetAttribute("Fullest") or 0, Drinks.total(glass.layers)))
	if glass.tool and Drinks.total(glass.layers) <= AMOUNT_EPSILON then
		glass.tool.Name = "Empty Glass"
	end
end

local function describe(glass: Glass)
	local name, perfect = Drinks.name(glass.kind, glass.layers, glass.extras, glass.shaken)
	glass.model:SetAttribute("Drink", name)
	glass.model:SetAttribute("Perfect", perfect)
end

local function dropTool(glass: Glass)
	local tool = glass.tool
	glass.tool = nil
	if tool then
		tool:Destroy()
	end
end

local function dropBottleTool(bottle: TableBottle)
	local tool = bottle.tool
	bottle.tool = nil
	bottle.model:SetAttribute("Carrier", nil)
	if tool then
		tool:Destroy()
	end
end

local function destroyGlass(glass: Glass)
	glasses[glass.model] = nil
	dropTool(glass)
	for player, model in held do
		if model == glass.model then
			held[player] = nil
		end
	end
	glass.model:Destroy()
end

local function stopWork(player: Player)
	local job = work[player]
	if not job then
		return
	end
	work[player] = nil
	if job.glass and glasses[job.glass.model] then
		sync(job.glass)
		describe(job.glass)
		job.glass.model:SetAttribute("Filling", nil)
	end
	local bottle = tableBottles[job.source]
	if bottle then
		bottle.model:SetAttribute("Left", bottle.left)
	end
	if job.kind == "Tap" then
		job.source:SetAttribute("Puller", 0)
	elseif job.kind == "Shake" then
		job.source:SetAttribute("Shaking", nil)
	elseif job.kind == "Chug" then
		job.source:SetAttribute("Chugging", nil)
		local glass = glasses[job.source]
		if glass then
			sync(glass)
		end
	end
	local target = job.source:FindFirstChild("Target")
	if target and target:IsA("ObjectValue") then
		target.Value = nil
	end
end

local function release(player: Player)
	stopWork(player)
	local model = held[player]
	held[player] = nil
	if not model then
		return
	end
	local glass = glasses[model]
	local bottle = tableBottles[model]
	if glass then
		destroyGlass(glass)
	elseif bottle and bottle.tool then
		model.Parent = stowed
	elseif model:GetAttribute("Extra") then
		model:Destroy()
	else
		model:SetAttribute("Holder", 0)
	end
end

local function hold(player: Player, model: Model)
	held[player] = model
	model:SetAttribute("Holder", player.UserId)
end

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function isCarried(model: Instance?): boolean
	if not model then
		return false
	end
	local glass = glasses[model]
	local bottle = tableBottles[model]
	return (glass ~= nil and glass.tool ~= nil) or (bottle ~= nil and bottle.tool ~= nil)
end

local function park(player: Player): boolean
	local model = held[player]
	if not model or not isCarried(model) then
		return false
	end
	stopWork(player)
	held[player] = nil
	local glass = glasses[model]
	if glass and Drinks.total(glass.layers) <= AMOUNT_EPSILON then
		destroyGlass(glass)
	else
		model.Parent = stowed
	end
	return true
end

local function stow(player: Player)
	local humanoid = if park(player) then humanoidOf(player) else nil
	if humanoid then
		humanoid:UnequipTools()
	end
end

local function toolOf(model: Instance): Tool?
	local glass = glasses[model]
	local bottle = tableBottles[model]
	return if glass then glass.tool elseif bottle then bottle.tool else nil
end

local function drawItem(player: Player, model: Model, tool: Tool)
	local root = rootOf(player)
	local current = held[player]
	if not root or toolOf(model) ~= tool or tool.Parent ~= player.Character or current == model then
		return
	end
	local currentGlass = current and glasses[current]
	if Drunkenness.isDown(player) or (currentGlass and not currentGlass.tool) then
		if currentGlass then
			notify(player, "HandsFull")
		end
		local humanoid = humanoidOf(player)
		if humanoid then
			humanoid:UnequipTools()
		end
		return
	elseif not park(player) then
		release(player)
	end
	local glass = glasses[model]
	if glass then
		glass.touched = os.clock()
	end
	model:SetAttribute("Home", root.CFrame * CFrame.new(Config.Poses.hold))
	hold(player, model)
	model.Parent = items
end

local function countCarried(player: Player): number
	local count = 0
	for _, glass in glasses do
		if glass.tool and glass.model:GetAttribute("Drinker") == player.UserId then
			count += 1
		end
	end
	return count
end

local function carry(player: Player, glass: Glass)
	local backpack = player:FindFirstChildOfClass("Backpack")
	local humanoid = humanoidOf(player)
	if not backpack or not humanoid then
		return
	end
	local tool = Instance.new("Tool")
	tool.Name = if Drinks.total(glass.layers) > AMOUNT_EPSILON then glass.model:GetAttribute("Drink") else "Empty Glass"
	tool.ToolTip = "Click to sip, hold to chug"
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool.ManualActivationOnly = true
	glass.tool = tool
	hold(player, glass.model)
	tool.Equipped:Connect(function()
		task.defer(drawItem, player, glass.model, tool)
	end)
	tool.Unequipped:Connect(function()
		if glass.tool == tool and held[player] == glass.model then
			park(player)
		end
	end)
	tool.Parent = backpack
	humanoid:EquipTool(tool)
end

local function carryBottle(player: Player, bottle: TableBottle, equip: boolean)
	local backpack = player:FindFirstChildOfClass("Backpack")
	local humanoid = humanoidOf(player)
	if not backpack or not humanoid then
		return
	end
	local model = bottle.model
	local tool = Instance.new("Tool")
	tool.Name = Config.Ingredients[model:GetAttribute("Ingredient")].name
	tool.ToolTip = if model:GetAttribute("Sealed") then BottleService.CarryTips.sealed else BottleService.CarryTips.open
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool.ManualActivationOnly = true
	bottle.tool = tool
	model:SetAttribute("Carrier", player.UserId)
	model:SetAttribute(TableShare.ATTRIBUTE, nil)
	tool.Equipped:Connect(function()
		task.defer(drawItem, player, model, tool)
	end)
	tool.Unequipped:Connect(function()
		if bottle.tool == tool and held[player] == model then
			park(player)
		end
	end)
	tool.Parent = backpack
	if equip then
		hold(player, model)
		humanoid:EquipTool(tool)
	else
		model.Parent = stowed
	end
end

local function untouched(model: Instance): boolean
	local glass = glasses[model]
	return glass ~= nil
		and model:GetAttribute("State") == OPEN
		and model:GetAttribute("Holder") == 0
		and not model:GetAttribute("Filling")
		and GlassRules.isEmpty(model)
end

local function tidySet(bottle: TableBottle)
	local set = bottle.set
	if not set then
		return
	end
	for index = #set, 1, -1 do
		if not untouched(set[index]) then
			table.remove(set, index)
		end
	end
end

local function packSet(bottle: TableBottle)
	tidySet(bottle)
	local set = bottle.set
	if not set then
		return
	end
	for _, model in set do
		local glass = glasses[model]
		if glass then
			destroyGlass(glass)
			bottle.owed = (bottle.owed or 0) + 1
		end
	end
	table.clear(set)
end

local function discardDrinks(player: Player)
	for _, glass in glasses do
		if glass.tool and glass.model:GetAttribute("Drinker") == player.UserId then
			destroyGlass(glass)
		end
	end
	for model, bottle in tableBottles do
		if bottle.tool and model:GetAttribute("Carrier") == player.UserId then
			if held[player] == model then
				held[player] = nil
			end
			stopWork(player)
			dropBottleTool(bottle)
			packSet(bottle)
			tableBottles[model] = nil
			model:Destroy()
		end
	end
end

local function countOwned(player: Player): number
	local count = 0
	for _, glass in glasses do
		if glass.owner == player.UserId and glass.model:GetAttribute("State") == PREPARING then
			count += 1
		end
	end
	return count
end

local function reset(glass: Glass, owner: number, state: string)
	table.clear(glass.layers)
	for extra in glass.extras do
		glass.model:SetAttribute(extra, 0)
	end
	table.clear(glass.extras)
	glass.shaken = false
	glass.drunk = 0
	glass.ordered = false
	glass.owner = owner
	glass.maker = nil
	glass.model:SetAttribute("Fullest", nil)
	glass.model:SetAttribute("Shaken", nil)
	glass.model:SetAttribute("Bartender", nil)
	glass.model:SetAttribute("Drinker", nil)
	glass.model:SetAttribute("Ordered", nil)
	glass.model:SetAttribute(GlassRules.SELF_POURED, nil)
	glass.model:SetAttribute("Owner", owner)
	sync(glass)
	describe(glass)
	glass.model:SetAttribute("State", state)
end

local function markSelfPoured(player: Player, root: BasePart, glass: Glass)
	local own = glass.kind ~= SHAKER and not BarAreas.isBehindBar(player, staffArea, root.Position)
	glass.model:SetAttribute(GlassRules.SELF_POURED, if own then true else nil)
end

local function countMade(player: Player, glass: Glass)
	Profiles.add(player, "DrinksMade", 1)
	Analytics.step(player, "Bartending", "Made The Drink")
	if player:GetAttribute("Recipe") == glass.model:GetAttribute("Drink") then
		player:SetAttribute("Recipe", nil)
	end
end

local function reclaimIfFinished(player: Player, root: BasePart, glass: Glass?)
	if
		glass
		and glass.model:GetAttribute("Holder") == 0
		and isStaff(player, root)
		and inReach(root, homeOf(glass.model), Config.Reach)
		and GlassRules.isFinished(glass.model)
	then
		reset(glass, player.UserId, PREPARING)
		markSelfPoured(player, root, glass)
	end
end

local function makeGlass(player: Player, kind: string, at: CFrame): Glass
	local model = templates.Glasses[kind]:Clone()
	model.Name = kind
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	model:SetAttribute("Kind", kind)
	model:SetAttribute("Owner", player.UserId)
	model:SetAttribute("State", PREPARING)
	model:SetAttribute("Holder", 0)
	model:SetAttribute("Home", at)
	model:SetAttribute("Layers", "")
	model:SetAttribute("Drink", Config.Glasses[kind].name)
	model:PivotTo(at)
	local glass: Glass = {
		model = model,
		kind = kind,
		capacity = Config.Glasses[kind].capacity,
		layers = {},
		extras = {},
		shaken = false,
		drunk = 0,
		ordered = false,
		owner = player.UserId,
		touched = os.clock(),
		syncedAt = 0,
	}
	glasses[model] = glass
	return glass
end

local function takeStock(player: Player, root: BasePart, target: Instance): boolean
	local source = target:GetAttribute("Source")
	local extra = target:GetAttribute("Extra")
	if source then
		if countOwned(player) >= Config.MaxGlassesEach then
			notify(player, "TooMany")
			return true
		end
		local glass = makeGlass(player, source, (target :: Model):GetPivot())
		markSelfPoured(player, root, glass)
		hold(player, glass.model)
		glass.model.Parent = items
		Analytics.begin(player, "Bartending", source)
		return true
	elseif extra then
		local model = templates.Extras[extra]:Clone()
		local at = (target :: BasePart).CFrame
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		model:SetAttribute("Extra", extra)
		model:SetAttribute("Home", at)
		model:PivotTo(at)
		hold(player, model)
		model.Parent = items
		return true
	elseif target:GetAttribute("Ingredient") and target:GetAttribute("Holder") then
		if target:GetAttribute("Holder") ~= 0 then
			notify(player, "InUse")
			return true
		end
		hold(player, target :: Model)
		return true
	end
	return false
end

local function takeTableBottle(player: Player, root: BasePart, bottle: TableBottle)
	if not TableShare.canUse(player, bottle.model) then
		notify(player, TableShare.shareNotice(bottle.model))
	elseif bottle.model:GetAttribute("Holder") ~= 0 then
		notify(player, "InUse")
	elseif bottle.left <= AMOUNT_EPSILON then
		notify(player, "BottleEmpty")
	elseif not inReach(root, homeOf(bottle.model), Config.Reach) then
		return
	elseif bottle.model:GetAttribute("BuyerId") ~= player.UserId then
		stow(player)
		hold(player, bottle.model)
	else
		stow(player)
		carryBottle(player, bottle, true)
	end
end

local function take(player: Player, root: BasePart, target: unknown)
	if typeof(target) ~= "Instance" then
		return
	end
	local glass = glasses[target]
	local bottle = tableBottles[target]
	if not glass and not bottle and not target:IsDescendantOf(stations) then
		return
	end
	local current = held[player]
	if current then
		local currentGlass = glasses[current]
		if currentGlass and not currentGlass.tool then
			notify(player, "HandsFull")
			return
		elseif not isCarried(current) then
			release(player)
		end
	end
	if glass then
		if glass.model:GetAttribute("Holder") ~= 0 or glass.model:GetAttribute("Filling") then
			return
		elseif not GlassRules.canTake(player, glass.model, isStaff(player, root)) then
			local state = glass.model:GetAttribute("State")
			notify(
				player,
				if state == PREPARING
					then "NotYours"
					elseif state == OPEN then TableShare.shareNotice(glass.model)
					else "NotYourDrink"
			)
			return
		elseif glass.model:GetAttribute("State") == OPEN and GlassRules.isEmpty(glass.model) then
			notify(player, "PourFirst")
			return
		elseif not inReach(root, homeOf(target), Config.TakenReach) then
			return
		end
		reclaimIfFinished(player, root, glass)
		local own = GlassRules.isOwnDrink(player, glass.model)
		if glass.model:GetAttribute("State") == PREPARING and not own then
			stow(player)
			glass.touched = os.clock()
			hold(player, glass.model)
			return
		elseif countCarried(player) >= Config.MaxDrinksEach then
			notify(player, "TooManyDrinks")
			return
		end
		if own then
			describe(glass)
			countMade(player, glass)
		end
		if
			(own or glass.model:GetAttribute("State") == SERVED)
			and Orders.fill(player, glass.model:GetAttribute("Drink"))
		then
			glass.ordered = true
			glass.model:SetAttribute("Ordered", true)
			local maker = Players:GetPlayerByUserId(glass.owner)
			if maker and maker ~= player then
				notify(maker, "OrderFilled")
			end
		end
		if glass.maker then
			Cash.drinkTaken(glass.maker, player, Drinks.total(glass.layers))
			glass.maker = nil
		end
		stow(player)
		glass.model:SetAttribute("State", TAKEN)
		glass.model:SetAttribute("Drinker", player.UserId)
		glass.model:SetAttribute(TableShare.ATTRIBUTE, nil)
		glass.touched = os.clock()
		carry(player, glass)
	elseif bottle then
		takeTableBottle(player, root, bottle)
	elseif not isStaff(player, root) then
		notify(player, "StaffOnly")
	elseif inReach(root, homeOf(target), Config.Reach) then
		stow(player)
		takeStock(player, root, target)
	end
end

local function spreadSet(player: Player, bottle: TableBottle, id: number, at: Vector3)
	local kind = bottle.glassKind
	local spot = TableSpots.get(id)
	if not kind or not spot or (bottle.owed or 0) <= 0 then
		return
	end
	local set = bottle.set or {}
	bottle.set = set
	local radius = GlassShapes[kind].Rim.radius
	while (bottle.owed or 0) > 0 do
		local others = Placement.obstacles()
		table.insert(others, bottle.model)
		local place = TableSpots.pick(spot, at, radius, others)
		if not place or (place - at).Magnitude > BottleService.SetSpread then
			return
		end
		local glass = makeGlass(player, kind, CFrame.new(place))
		glass.owner = 0
		glass.model:SetAttribute("Owner", 0)
		glass.model:SetAttribute("State", OPEN)
		glass.model:SetAttribute("BuyerId", player.UserId)
		glass.model:SetAttribute(TableShare.ATTRIBUTE, id)
		glass.model.Parent = items
		table.insert(set, glass.model)
		bottle.owed -= 1
	end
end

local function setBottle(player: Player, bottle: TableBottle, at: CFrame)
	stopWork(player)
	held[player] = nil
	dropBottleTool(bottle)
	local id = TableShare.tableNear(at.Position, BottleService.OrderReach)
	bottle.model:SetAttribute("Home", at)
	bottle.model:SetAttribute("Holder", 0)
	if id then
		bottle.model:SetAttribute(TableShare.ATTRIBUTE, id)
		tableUsed[id] = os.clock()
		bottle.placedAt = at.Position
		spreadSet(player, bottle, id, at.Position)
	end
end

local function putDownBottle(player: Player, root: BasePart, bottle: TableBottle, position: Vector3): boolean
	local feet = Placement.feet(player.Character :: Model)
	local surface = feet and Placement.surfaceAt(position, feet)
	if not surface then
		return false
	elseif bottle.tool and not TableShare.tableNear(surface, BottleService.OrderReach) then
		notify(player, "SetAtTable")
		return false
	end
	if not Placement.isClear(surface, bottle.model, Placement.obstacles()) then
		notify(player, "NoRoom")
		return false
	end
	local facing = Vector3.new(root.Position.X, surface.Y, root.Position.Z)
	local at = if (facing - surface).Magnitude > 0.1 then CFrame.lookAt(surface, facing) else CFrame.new(surface)
	setBottle(player, bottle, at)
	return true
end

local function putAway(player: Player)
	local model = held[player]
	local bottle = model and tableBottles[model]
	local root = rootOf(player)
	if isCarried(model) then
		stow(player)
	elseif bottle and (not root or not inReach(root, homeOf(bottle.model), BottleService.ReturnReach)) then
		return
	else
		release(player)
	end
end

local function clearOldest(player: Player)
	local placed = {}
	for model, glass in glasses do
		if
			glass.placed
			and not glass.tool
			and model:GetAttribute("State") == TAKEN
			and model:GetAttribute("Drinker") == player.UserId
			and model:GetAttribute("Holder") == 0
		then
			table.insert(placed, glass)
		end
	end
	table.sort(placed, function(first, second)
		return first.placed < second.placed
	end)
	for index = 1, #placed - Config.MostPlacedEach do
		destroyGlass(placed[index])
	end
end

local function putDown(player: Player, root: BasePart, position: Vector3): boolean
	local model = held[player]
	if not model or not inReach(root, position, Config.Reach) then
		return false
	end
	local bottle = tableBottles[model]
	if bottle then
		return putDownBottle(player, root, bottle, position)
	end
	local glass = glasses[model]
	if not glass then
		return false
	end
	local feet = Placement.feet(player.Character :: Model)
	local surface = feet and Placement.surfaceAt(position, feet)
	if not surface then
		return false
	end
	local spot = Placement.snap(surface, stands())
	if not Placement.isClear(spot, glass.model, Placement.obstacles()) then
		notify(player, "NoRoom")
		return false
	end
	stopWork(player)
	local facing = Vector3.new(root.Position.X, spot.Y, root.Position.Z)
	local at = if (facing - spot).Magnitude > 0.1 then CFrame.lookAt(spot, facing) else CFrame.new(spot)
	if glass.kind == "Mug" then
		at *= CFrame.Angles(0, math.pi, 0)
	end
	held[player] = nil
	dropTool(glass)
	glass.touched = os.clock()
	glass.model:SetAttribute("Home", at)
	glass.model:SetAttribute("Holder", 0)
	glass.placed = glass.touched
	reclaimIfFinished(player, root, glass)
	clearOldest(player)
	return true
end

local function isWorkable(player: Player, root: BasePart, glass: Glass?, source: Instance?): boolean
	return glass ~= nil
		and glasses[glass.model] == glass
		and GlassRules.canPour(player, glass.model, source)
		and glass.model:GetAttribute("Holder") == 0
		and inReach(root, homeOf(glass.model), Config.Reach)
end

local function begin(player: Player, job: Work)
	stopWork(player)
	work[player] = job
	local target = job.source:FindFirstChild("Target")
	if target and target:IsA("ObjectValue") then
		target.Value = if job.glass then job.glass.model else nil
	end
end

local function pour(player: Player, root: BasePart, target: unknown)
	local source = held[player]
	local glass = if typeof(target) == "Instance" then glasses[target] else nil
	if source and (source:GetAttribute("Ingredient") or source:GetAttribute("Kind") == SHAKER) then
		reclaimIfFinished(player, root, glass)
	end
	if not source or not glass or source == glass.model or not isWorkable(player, root, glass, source) then
		return
	end
	local shaker = glasses[source]
	local ingredient = source:GetAttribute("Ingredient")
	if shaker then
		if shaker.kind ~= SHAKER then
			return
		elseif Drinks.total(shaker.layers) <= AMOUNT_EPSILON then
			notify(player, "Empty")
			return
		end
	elseif not ingredient then
		return
	end
	local goal = nil
	if ingredient and GlassRules.isMaker(player, glass.model) then
		local needed = Drinks.needed(DrinkEffects.recipe(player:GetAttribute("Recipe")), glass.layers, ingredient)
		if needed and needed <= AMOUNT_EPSILON then
			notify(player, "Enough")
			return
		elseif needed then
			goal = (Drinks.amounts(glass.layers)[ingredient] or 0) + needed
		end
	end
	if Drinks.total(glass.layers) >= glass.capacity - AMOUNT_EPSILON then
		notify(player, "Full")
		return
	end
	local bottle = tableBottles[source]
	if bottle then
		if source:GetAttribute("Sealed") then
			notify(player, "PopFirst")
			return
		elseif bottle.left <= AMOUNT_EPSILON then
			notify(player, "BottleEmpty")
			return
		elseif GlassRules.isFinished(glass.model) then
			local id = source:GetAttribute(TableShare.ATTRIBUTE)
				or TableShare.tableNear(homeOf(glass.model), BottleService.OrderReach)
			if id then
				reset(glass, 0, OPEN)
				glass.model:SetAttribute(TableShare.ATTRIBUTE, id)
			else
				glass.model:SetAttribute("Drinker", player.UserId)
			end
		end
	end
	begin(player, {
		kind = "Pour",
		source = source,
		glass = glass,
		ingredient = ingredient,
		goal = goal,
		elapsed = 0,
	})
end

local function addExtra(player: Player, root: BasePart, target: unknown)
	local source = held[player]
	local glass = if typeof(target) == "Instance" then glasses[target] else nil
	local extra = source and source:GetAttribute("Extra")
	if extra then
		reclaimIfFinished(player, root, glass)
	end
	if not extra or not glass or not isWorkable(player, root, glass) then
		return
	elseif not GlassRules.takesExtra(glass.kind, extra) then
		notify(player, "NoFruit")
		return
	end
	local count = glass.extras[extra] or 0
	if count >= Config.Extras[extra].max then
		return
	end
	glass.extras[extra] = count + 1
	glass.touched = os.clock()
	glass.model:SetAttribute(extra, count + 1)
	describe(glass)
end

local function glassUnder(tap: Instance, player: Player, root: BasePart): Glass?
	local stand = (tap :: any).Hit.Stand.WorldPosition
	for _, glass in glasses do
		if (homeOf(glass.model) - stand).Magnitude < Config.Placement.snap then
			reclaimIfFinished(player, root, glass)
			if isWorkable(player, root, glass) then
				return glass
			end
		end
	end
	return nil
end

local function pull(player: Player, root: BasePart, target: unknown)
	if typeof(target) ~= "Instance" or not target:IsDescendantOf(stations) or not target:GetAttribute("Puller") then
		return
	end
	if target:GetAttribute("Puller") ~= 0 then
		notify(player, "InUse")
		return
	elseif not isStaff(player, root) then
		notify(player, "StaffOnly")
		return
	end
	local stand = (target :: any).Hit.Stand.WorldPosition
	if not inReach(root, stand, Config.Reach) then
		return
	end
	local model = held[player]
	if model then
		local glass = glasses[model]
		if not glass then
			release(player)
		elseif glass.tool then
			stow(player)
		elseif not putDown(player, root, stand) then
			return
		end
	end
	begin(player, {
		kind = "Tap",
		source = target,
		glass = glassUnder(target, player, root),
		ingredient = target:GetAttribute("Ingredient"),
		elapsed = 0,
	})
	target:SetAttribute("Puller", player.UserId)
end

local function shake(player: Player)
	local model = held[player]
	local glass = model and glasses[model]
	local bottle = model and tableBottles[model]
	if bottle and model:GetAttribute("Sealed") then
		begin(player, { kind = "Shake", source = model, elapsed = 0 })
		model:SetAttribute("Shaking", true)
		return
	elseif not glass or glass.kind ~= SHAKER then
		return
	elseif Drinks.total(glass.layers) <= AMOUNT_EPSILON then
		notify(player, "Empty")
		return
	end
	begin(player, { kind = "Shake", source = glass.model, elapsed = 0 })
	glass.model:SetAttribute("Shaking", true)
end

local function pop(player: Player, root: BasePart, aim: unknown)
	local model = held[player]
	local bottle = model and tableBottles[model]
	if
		not bottle
		or not model:GetAttribute("Sealed")
		or typeof(aim) ~= "Vector3"
		or aim ~= aim
		or aim.Magnitude < 0.01
		or aim.Magnitude == math.huge
	then
		return
	end
	stopWork(player)
	local level = BottleAim.clamp(root.CFrame:VectorToObjectSpace(aim.Unit))
	local sprayed = bottle.left * Champagne.sprayMost * bottle.pressure
	bottle.left -= sprayed
	local top = model:FindFirstChild("Top")
	if top then
		top:Destroy()
	end
	model:SetAttribute("Sealed", nil)
	if bottle.tool then
		bottle.tool.ToolTip = BottleService.CarryTips.open
	end
	model:SetAttribute("Aim", level)
	model:SetAttribute("Spray", bottle.pressure)
	model:SetAttribute("PoppedAt", Workspace:GetServerTimeNow())
	Profiles.add(player, "Pops", 1)
	model:SetAttribute("Left", bottle.left)
	bottle.pressure = 0
	model:SetAttribute("Pressure", 0)
	if bottle.left <= AMOUNT_EPSILON then
		bottle.left = 0
		bottle.emptiedAt = os.clock()
	end
end

local function aimBottle(player: Player, root: BasePart, aim: unknown)
	local model = held[player]
	local now = os.clock()
	if
		not model
		or not tableBottles[model]
		or not (model:GetAttribute("Sealed") or model:GetAttribute("PoppedAt"))
		or typeof(aim) ~= "Vector3"
		or now - (lastAim[player] or 0) < Champagne.Poses.aimSendGap / 2
	then
		return
	end
	lastAim[player] = now
	model:SetAttribute("Aim", BottleAim.clamp(root.CFrame:VectorToObjectSpace(aim)))
end

local function serve(player: Player, root: BasePart, target: unknown)
	local glass = if typeof(target) == "Instance" then glasses[target] else nil
	if
		not glass
		or glass.kind == SHAKER
		or not GlassRules.isMaker(player, glass.model)
		or GlassRules.isSelfPoured(glass.model)
		or not isWorkable(player, root, glass)
	then
		return
	elseif Drinks.total(glass.layers) <= AMOUNT_EPSILON then
		notify(player, "Empty")
		return
	end
	stopWork(player)
	describe(glass)
	glass.touched = os.clock()
	glass.maker = if BarAreas.isBehindBar(player, staffArea, root.Position) then player.UserId else nil
	glass.model:SetAttribute("Bartender", player.DisplayName)
	glass.model:SetAttribute("State", SERVED)
	countMade(player, glass)
end

local function pickRecipe(player: Player, root: BasePart, name: unknown)
	if typeof(name) ~= "string" or not DrinkEffects.recipe(name) then
		return
	elseif player:GetAttribute("Recipe") == name then
		player:SetAttribute("Recipe", nil)
	elseif isStaff(player, root) then
		player:SetAttribute("Recipe", name)
	end
end

local function swallow(player: Player, glass: Glass, ounces: number)
	local model = glass.model
	local result = DrinkEffects.of(
		glass.kind,
		model:GetAttribute("Drink"),
		model:GetAttribute("Perfect") == true,
		glass.ordered,
		glass.layers
	)
	local taken = Drinks.drain(glass.layers, ounces)
	glass.drunk += Drinks.total(taken)
	if #taken > 0 and Drinks.total(glass.layers) < glass.capacity * 0.02 then
		table.clear(glass.layers)
		local drink = model:GetAttribute("Drink")
		Profiles.finishDrink(player, if drink ~= Config.CustomName then drink else nil)
	end
	Drunkenness.drink(player, taken)
	ChampagneGlow.drink(player, taken)
	if result then
		local share = math.min(1, glass.drunk / result.ounces)
		if share >= Drinking.Timing.least then
			Drunkenness.give(player, result.effect, result.seconds * share)
		end
	end
end

local function sip(player: Player)
	local model = held[player]
	local glass = model and glasses[model]
	if not glass or glass.model:GetAttribute("State") ~= TAKEN then
		return
	end
	local now = os.clock()
	if now - (lastSip[player] or 0) < Config.SipGap or Drinks.total(glass.layers) <= AMOUNT_EPSILON then
		return
	end
	lastSip[player] = now
	glass.model:SetAttribute("Sips", (glass.model:GetAttribute("Sips") or 0) + 1)
	task.delay(Config.Poses.sipSeconds / 2, function()
		if glasses[glass.model] then
			swallow(player, glass, Config.Glasses[glass.kind].sip)
			sync(glass)
		end
	end)
end

local function chug(player: Player)
	local model = held[player]
	local glass = model and glasses[model]
	if not glass or glass.model:GetAttribute("State") ~= TAKEN or Drinks.total(glass.layers) <= AMOUNT_EPSILON then
		return
	end
	begin(player, { kind = "Chug", source = glass.model, elapsed = 0 })
	glass.model:SetAttribute("Chugging", true)
end

local function order(player: Player, root: BasePart, name: unknown)
	local cancelling = name ~= nil and player:GetAttribute("Order") == name
	if not DrinkEffects.onBarStool(player) and not (cancelling and DrinkEffects.atBar(staffArea, root.Position)) then
		notify(player, "TakeStool")
	elseif Orders.place(player, name) then
		notify(player, "Ordered")
	end
end

local function bottlesAt(id: number): { TableBottle }
	local list = {}
	for _, bottle in tableBottles do
		if bottle.model:GetAttribute(TableShare.ATTRIBUTE) == id then
			table.insert(list, bottle)
		end
	end
	return list
end

local function removeBottle(bottle: TableBottle)
	for player, model in held do
		if model == bottle.model then
			release(player)
		end
	end
	dropBottleTool(bottle)
	packSet(bottle)
	tableBottles[bottle.model] = nil
	bottle.model:Destroy()
end

local function makeBottle(player: Player, id: number?, ingredient: string, at: Vector3): TableBottle
	local sparkling = Champagne.Bottles[ingredient]
	local model = if sparkling
		then templates.TableBottles[sparkling.model]:Clone()
		else stations:GetChildren()[1].Bottles[ingredient]:Clone()
	local info = Config.Ingredients[ingredient]
	local size = model:GetExtentsSize()
	local left = if sparkling
		then sparkling.ounces
		elseif info.strength then BottleService.SpiritOunces
		else BottleService.MixerOunces
	local toward = (homeOf(player.Character :: any) - at) * Vector3.new(1, 0, 1)
	local home = if toward.Magnitude > 1e-3 then CFrame.lookAt(at, at + toward) else CFrame.new(at)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	model.Target.Value = nil
	model:SetAttribute("Holder", 0)
	model:SetAttribute("Home", home)
	model:SetAttribute("Radius", math.min(size.X, size.Z) / 2)
	model:SetAttribute("Left", left)
	model:SetAttribute("Size", left)
	model:SetAttribute("Buyer", player.DisplayName)
	model:SetAttribute("BuyerId", player.UserId)
	model:SetAttribute("ArrivedAt", Workspace:GetServerTimeNow())
	model:SetAttribute(TableShare.ATTRIBUTE, id)
	model:SetAttribute("Ingredient", ingredient)
	if sparkling then
		model:SetAttribute("Sealed", true)
		model:SetAttribute("Pressure", 0)
		model:SetAttribute("Sparkler", sparkling.sparkler == true)
	end
	model:PivotTo(home)
	return { model = model, left = left, pressure = 0 }
end

local function bringGlasses(player: Player, spot: TableSpots.Table, kind: string, count: number)
	local guests = {}
	for _, seat in seats:GetChildren() do
		if seat:GetAttribute(TableShare.ATTRIBUTE) == spot.id and seat.Occupant then
			table.insert(guests, seat)
		end
	end
	local wanted = count
	for _, glass in glasses do
		local model = glass.model
		if
			glass.kind == kind
			and model:GetAttribute("State") == OPEN
			and model:GetAttribute(TableShare.ATTRIBUTE) == spot.id
			and GlassRules.isEmpty(model)
		then
			wanted -= 1
		end
	end
	local root = rootOf(player)
	for index = 1, wanted do
		local guest = guests[(index - 1) % math.max(#guests, 1) + 1]
		local near = if guest then guest.Position elseif root then root.Position else spot.center
		local at = TableSpots.pick(spot, near, GlassShapes[kind].Rim.radius, Placement.obstacles())
		if not at then
			return
		end
		local glass = makeGlass(player, kind, CFrame.new(at))
		glass.owner = 0
		glass.model:SetAttribute("Owner", 0)
		glass.model:SetAttribute("State", OPEN)
		glass.model:SetAttribute("BuyerId", player.UserId)
		glass.model:SetAttribute(TableShare.ATTRIBUTE, spot.id)
		glass.model.Parent = items
	end
end

local function glassesAsked(asked: unknown): number
	local pick = BottleService.GlassPick
	return if type(asked) == "number" and asked == asked
		then math.clamp(math.floor(asked), pick.least, pick.most)
		else pick.start
end

local function menuItem(id: unknown)
	for _, item in BottleService.Menu do
		if item.id == id then
			return item
		end
	end
	return nil
end

local function carryOrder(player: Player, root: BasePart, choice, count: number)
	for index, ingredient in choice.bottles do
		local bottle = makeBottle(player, nil, ingredient, root.Position)
		if index == 1 then
			bottle.glassKind = choice.glass
			bottle.owed = count
		end
		tableBottles[bottle.model] = bottle
		carryBottle(player, bottle, false)
	end
	Profiles.add(player, "Bottles", #choice.bottles)
	notify(player, "BottleCarried")
end

local function layOut(player: Player, spot, choice): { TableBottle }?
	if #bottlesAt(spot.id) + #choice.bottles > BottleService.MaxBottlesPerTable then
		return nil
	end
	local others = Placement.obstacles()
	local new = {}
	for _, ingredient in choice.bottles do
		local bottle = makeBottle(player, spot.id, ingredient, spot.center)
		local at = TableSpots.pick(spot, spot.center, bottle.model:GetAttribute("Radius"), others)
		table.insert(new, bottle)
		if not at then
			for _, unplaced in new do
				unplaced.model:Destroy()
			end
			return nil
		end
		local home = bottle.model:GetAttribute("Home").Rotation + at
		bottle.model:SetAttribute("Home", home)
		bottle.model:PivotTo(home)
		table.insert(others, bottle.model)
	end
	return new
end

local function sendOrder(player: Player, spot, choice, count: number, new: { TableBottle })
	for _, bottle in new do
		tableBottles[bottle.model] = bottle
		bottle.model.Parent = items
	end
	tableUsed[spot.id] = os.clock()
	bringGlasses(player, spot, choice.glass, count)
	Profiles.add(player, "Bottles", #choice.bottles)
	notify(player, "BottleSent")
end

local function spotFor(player: Player)
	local tableId = TableShare.orderTableOf(player)
	return tableId and TableSpots.get(tableId)
end

local function orderBottle(player: Player, root: BasePart, request: unknown)
	local now = os.clock()
	if type(request) ~= "table" then
		return
	end
	local choice = menuItem((request :: any).id)
	local count = glassesAsked((request :: any).glasses)
	if not choice or now - (lastBottle[player] or 0) < BottleService.OrderGap then
		return
	end
	lastBottle[player] = now
	local spot = spotFor(player)
	if (request :: any).robux == true then
		if ShopConfig.Products[choice.id] then
			glassesWanted[player] = count
			Purchases.prompt(player, choice.id)
		end
		return
	end
	local price = BottlePrice.of(player, choice.price)
	if not Cash.canAfford(player, price) then
		notify(player, "CantAfford")
		return
	end
	if not spot then
		Cash.spend(player, price, choice.id)
		carryOrder(player, root, choice, count)
		return
	end
	local new = layOut(player, spot, choice)
	if not new then
		notify(player, "TableFull")
		return
	end
	Cash.spend(player, price, choice.id)
	sendOrder(player, spot, choice, count, new)
end

for _, choice in BottleService.Menu do
	if ShopConfig.Products[choice.id] then
		Purchases.onBought(choice.id, function(player)
			local root = rootOf(player)
			if not root or Drunkenness.isDown(player) then
				return false
			end
			local count = glassesWanted[player] or BottleService.GlassPick.start
			local spot = spotFor(player)
			local new = if spot then layOut(player, spot, choice) else nil
			if new then
				sendOrder(player, spot, choice, count, new)
			else
				carryOrder(player, root, choice, count)
			end
			return true
		end)
	end
end

for _, choice in BottleService.Menu do
	local name = choice.name or Config.Ingredients[choice.bottles[1]].name
	Grants.add(choice.id, name, function(player: Player): (boolean, string?)
		local root = rootOf(player)
		if not root then
			return false, `{player.DisplayName} has no character right now`
		end
		carryOrder(player, root, choice, BottleService.GlassPick.start)
		return true, nil
	end)
end

local function clearTable(player: Player)
	local id = TableShare.orderTableOf(player)
	if not id then
		return
	end
	local cleared = false
	for _, bottle in bottlesAt(id) do
		if bottle.model:GetAttribute("BuyerId") == player.UserId then
			removeBottle(bottle)
			cleared = true
		end
	end
	for _, glass in glasses do
		local model = glass.model
		if
			model:GetAttribute("State") == OPEN
			and model:GetAttribute(TableShare.ATTRIBUTE) == id
			and model:GetAttribute("BuyerId") == player.UserId
			and GlassRules.isEmpty(model)
			and not model:GetAttribute("Filling")
		then
			destroyGlass(glass)
			cleared = true
		end
	end
	if cleared then
		notify(player, "TableCleared")
	end
end

local handlers: { [string]: (Player, BasePart, unknown) -> () } = {
	Take = take,
	Set = function(player, root, position)
		if typeof(position) == "Vector3" and position.Magnitude < math.huge and position == position then
			putDown(player, root, position)
		end
	end,
	Pour = pour,
	Add = addExtra,
	Pull = pull,
	Shake = shake,
	Pop = pop,
	Aim = aimBottle,
	Serve = serve,
	Recipe = pickRecipe,
	Sip = sip,
	Chug = chug,
	Order = order,
	OrderBottle = orderBottle,
	ClearTable = clearTable,
	PutAway = putAway,
	Wash = release,
	Stop = stopWork,
}

actionRemote.OnServerEvent:Connect(function(player: Player, action: unknown, argument: unknown)
	local handler = if typeof(action) == "string" then handlers[action] else nil
	if not handler or Drunkenness.isDown(player) then
		return
	end
	local root = rootOf(player)
	if not root then
		return
	end
	if action ~= "Stop" and action ~= "Aim" then
		local now = os.clock()
		if now - (lastAction[player] or 0) < Config.ActionGapGuard then
			return
		end
		lastAction[player] = now
	end
	handler(player, root, argument)
end)

local function fill(player: Player, job: Work, glass: Glass, dt: number)
	local room = glass.capacity - Drinks.total(glass.layers)
	local shaker = if job.kind == "Pour" then glasses[job.source] else nil
	if shaker then
		local amount = math.min(room, Config.ShakerPourRate * dt, Drinks.total(shaker.layers))
		Drinks.blend(glass.layers, Drinks.drain(shaker.layers, amount))
		if shaker.shaken then
			glass.shaken = true
			glass.model:SetAttribute("Shaken", true)
		end
		if Drinks.total(shaker.layers) <= AMOUNT_EPSILON then
			table.clear(shaker.layers)
			shaker.shaken = false
			shaker.model:SetAttribute("Shaken", nil)
			describe(shaker)
		end
		if os.clock() - shaker.syncedAt >= Config.PourSyncGap or #shaker.layers == 0 then
			sync(shaker)
		end
		if #shaker.layers == 0 then
			stopWork(player)
			return
		end
	else
		local ingredient = job.ingredient :: string
		if job.goal then
			room = math.min(room, job.goal - (Drinks.amounts(glass.layers)[ingredient] or 0))
		end
		local amount = math.min(room, Config.Ingredients[ingredient].rate * dt)
		local bottle = tableBottles[job.source]
		if bottle then
			amount = math.min(amount, bottle.left)
			bottle.left -= amount
		end
		Drinks.add(glass.layers, ingredient, amount)
		Analytics.step(player, "Bartending", "Poured")
		if bottle and bottle.left <= AMOUNT_EPSILON then
			bottle.left = 0
			bottle.emptiedAt = os.clock()
			stopWork(player)
			notify(player, "BottleEmpty")
			return
		end
	end
	glass.model:SetAttribute("Filling", if shaker then SHAKER else job.ingredient)
	if os.clock() - glass.syncedAt >= Config.PourSyncGap then
		sync(glass)
	end
	if room <= AMOUNT_EPSILON then
		stopWork(player)
	end
end

local function keepShaking(player: Player, job: Work, dt: number): boolean
	local bottle = tableBottles[job.source]
	if bottle then
		if held[player] ~= bottle.model or not bottle.model:GetAttribute("Sealed") then
			return false
		end
		local before = bottle.pressure
		bottle.pressure = math.min(1, before + dt / Champagne.shakeSeconds)
		if bottle.pressure // Champagne.pressureStep ~= before // Champagne.pressureStep then
			bottle.model:SetAttribute("Pressure", bottle.pressure)
		end
		return true
	end
	local glass = glasses[job.source]
	if glass and not glass.shaken and job.elapsed >= Config.ShakeSeconds then
		glass.shaken = true
		glass.model:SetAttribute("Shaken", true)
	end
	return glass ~= nil
end

local function keepChugging(player: Player, job: Work, dt: number): boolean
	local glass = glasses[job.source]
	if not glass or held[player] ~= glass.model then
		return false
	end
	if job.elapsed >= Drinking.Chug.raiseSeconds then
		swallow(player, glass, Config.Glasses[glass.kind].chug * dt)
		if os.clock() - glass.syncedAt >= Config.PourSyncGap then
			sync(glass)
		end
	end
	return #glass.layers > 0
end

local function keepWorking(player: Player, root: BasePart, job: Work, dt: number): boolean
	if job.kind == "Shake" then
		return keepShaking(player, job, dt)
	elseif job.kind == "Chug" then
		return keepChugging(player, job, dt)
	elseif not job.glass then
		return inReach(root, (job.source :: any).Hit.Position, Config.Reach)
	elseif isWorkable(player, root, job.glass, job.source) then
		fill(player, job, job.glass, dt)
		return true
	end
	return false
end

RunService.Heartbeat:Connect(function(dt)
	for player, job in work do
		job.elapsed += dt
		local root = rootOf(player)
		if not (root and keepWorking(player, root, job, dt)) then
			stopWork(player)
		end
	end
end)

local function canKeepHolding(player: Player, root: BasePart, model: Model): boolean
	if glasses[model] then
		return true
	elseif tableBottles[model] then
		return isCarried(model) or TableShare.canUse(player, model)
	end
	return isStaff(player, root)
end

local function isAbandoned(model: Instance, now: number): boolean
	local id = model:GetAttribute(TableShare.ATTRIBUTE)
	if not id then
		return false
	end
	local buyer = Players:GetPlayerByUserId(model:GetAttribute("BuyerId"))
	return now - tableUsed[id] > if buyer then BottleService.IdleSeconds else BottleService.BuyerGoneSeconds
end

local function sweepTables(now: number)
	for _, player in Players:GetPlayers() do
		local id = TableShare.orderTableOf(player)
		if id then
			tableUsed[id] = now
		end
	end
	for _, bottle in tableBottles do
		if
			isAbandoned(bottle.model, now)
			or (bottle.emptiedAt and now - bottle.emptiedAt > BottleService.EmptySeconds)
		then
			removeBottle(bottle)
		end
	end
end

local function sweep()
	local now = os.clock()
	for player, model in held do
		local root = rootOf(player)
		if not root or not canKeepHolding(player, root, model) then
			release(player)
		end
	end
	sweepTables(now)
	for _, glass in glasses do
		local state = glass.model:GetAttribute("State")
		if state == OPEN then
			if not glass.model:GetAttribute(TableShare.ATTRIBUTE) or isAbandoned(glass.model, now) then
				destroyGlass(glass)
			end
		elseif glass.model:GetAttribute("Holder") == 0 then
			local limit = if state == PREPARING
				then Config.Cleanup.preparing
				elseif state == SERVED then Config.Cleanup.served
				elseif Drinks.total(glass.layers) <= 0 then Config.Cleanup.empty
				else Config.Cleanup.taken
			if now - glass.touched > limit then
				destroyGlass(glass)
			end
		end
	end
end

Drunkenness.start(function(player)
	Profiles.add(player, "Blackouts", 1)
	putAway(player)
end)

local function watchCharacter(player: Player)
	player.CharacterRemoving:Connect(function()
		release(player)
		discardDrinks(player)
	end)
end

Players.PlayerAdded:Connect(watchCharacter)
for _, player in Players:GetPlayers() do
	watchCharacter(player)
end

Players.PlayerRemoving:Connect(function(player)
	release(player)
	discardDrinks(player)
	lastAction[player] = nil
	lastSip[player] = nil
	lastAim[player] = nil
	lastBottle[player] = nil
	glassesWanted[player] = nil
	for _, glass in glasses do
		local model = glass.model
		local mine = model:GetAttribute("Drinker") == player.UserId
		local holder = model:GetAttribute("Holder")
		local preparing = glass.owner == player.UserId and model:GetAttribute("State") == PREPARING
		if preparing or (mine and (holder == 0 or holder == player.UserId or holder == nil)) then
			destroyGlass(glass)
		end
	end
end)

for _, station in stations:GetChildren() do
	for _, source in station.Glasses:GetChildren() do
		source:SetAttribute("Home", source:GetPivot())
	end
end

task.spawn(TableSpots.assign, seats:GetChildren())

task.spawn(function()
	while true do
		task.wait(BottleService.SetCheckSeconds)
		for _, bottle in tableBottles do
			local carrier = bottle.tool and bottle.model:GetAttribute("Carrier")
			if carrier and bottle.placedAt and bottle.set and #bottle.set > 0 then
				local owner = Players:GetPlayerByUserId(carrier)
				local root = owner and rootOf(owner)
				if not root or not inReach(root, bottle.placedAt, BottleService.ReturnReach) then
					packSet(bottle)
				end
			end
		end
	end
end)

while true do
	task.wait(Config.Cleanup.every)
	sweep()
	Orders.expire()
end
