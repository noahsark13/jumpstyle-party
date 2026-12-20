local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local BarAreas = require(ReplicatedStorage.Bar.BarAreas)
local Config = require(ReplicatedStorage.Config.Bartending)
local DrinkEffects = require(ReplicatedStorage.Bar.DrinkEffects)
local Drinking = require(ReplicatedStorage.Config.Drinking)
local Drinks = require(ReplicatedStorage.Bar.Drinks)
local Drunkenness = require(script.Parent.Drunkenness)
local GlassRules = require(ReplicatedStorage.Bar.GlassRules)
local Orders = require(script.Parent.Orders)
local Placement = require(ReplicatedStorage.Bar.Placement)

local PREPARING, SERVED, TAKEN = GlassRules.PREPARING, GlassRules.SERVED, GlassRules.TAKEN
local AMOUNT_EPSILON = Config.EmptyOunces
local GRIP_TOLERANCE = 1.5
local SHAKER = "Shaker"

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
	touched: number,
	syncedAt: number,
	tool: Tool?,
}
type Work = {
	kind: "Pour" | "Tap" | "Shake" | "Chug",
	source: Instance,
	glass: Glass?,
	ingredient: string?,
	elapsed: number,
}

local remotes = ReplicatedStorage.Remotes
local actionRemote = remotes.Bar_Action :: RemoteEvent
local noticeRemote = remotes.Bar_Notice :: RemoteEvent
local templates = ReplicatedStorage:WaitForChild("Barware")
local bar = Workspace:WaitForChild("Club"):WaitForChild("Bar")
local stations = bar:WaitForChild("Stations")
local staffArea = bar:WaitForChild("StaffArea") :: BasePart

local items = Instance.new("Folder")
items.Name = "BarItems"
items.Parent = Workspace

local stowed = Instance.new("Folder")
stowed.Name = "StowedDrinks"
stowed.Parent = ServerStorage

local glasses: { [Instance]: Glass } = {}
local held: { [Player]: Model } = {}
local work: { [Player]: Work } = {}
local lastAction: { [Player]: number } = {}
local lastSip: { [Player]: number } = {}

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

local function obstacles(): { Instance }
	local list = items:GetChildren()
	for _, station in stations:GetChildren() do
		for _, name in { "Glasses", "Bottles" } do
			table.move(station[name]:GetChildren(), 1, #station[name]:GetChildren(), #list + 1, list)
		end
	end
	return list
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
	if glass.tool and Drinks.total(glass.layers) <= AMOUNT_EPSILON then
		glass.tool.Name = "Empty glass"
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
	if glass then
		destroyGlass(glass)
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

local function park(player: Player): boolean
	local model = held[player]
	local glass = model and glasses[model]
	if not glass or not glass.tool then
		return false
	end
	stopWork(player)
	held[player] = nil
	if Drinks.total(glass.layers) <= AMOUNT_EPSILON then
		destroyGlass(glass)
	else
		glass.model.Parent = stowed
	end
	return true
end

local function stow(player: Player)
	local humanoid = if park(player) then humanoidOf(player) else nil
	if humanoid then
		humanoid:UnequipTools()
	end
end

local function putAway(player: Player)
	local model = held[player]
	local glass = model and glasses[model]
	if glass and glass.tool then
		stow(player)
	else
		release(player)
	end
end

local function drawDrink(player: Player, glass: Glass)
	local root = rootOf(player)
	local current = held[player]
	local tool = glass.tool
	if not root or not tool or tool.Parent ~= player.Character or current == glass.model then
		return
	end
	local currentGlass = current and glasses[current]
	if Drunkenness.isOut(player) or (currentGlass and not currentGlass.tool) then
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
	glass.touched = os.clock()
	glass.model:SetAttribute("Home", root.CFrame * CFrame.new(Config.Poses.hold))
	hold(player, glass.model)
	glass.model.Parent = items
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
	tool.Name = if Drinks.total(glass.layers) > AMOUNT_EPSILON then glass.model:GetAttribute("Drink") else "Empty glass"
	tool.ToolTip = "Click to sip, hold to chug"
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool.ManualActivationOnly = true
	glass.tool = tool
	hold(player, glass.model)
	tool.Equipped:Connect(function()
		task.defer(drawDrink, player, glass)
	end)
	tool.Unequipped:Connect(function()
		if glass.tool == tool and held[player] == glass.model then
			park(player)
		end
	end)
	tool.Parent = backpack
	humanoid:EquipTool(tool)
end

local function discardDrinks(player: Player)
	for _, glass in glasses do
		if glass.tool and glass.model:GetAttribute("Drinker") == player.UserId then
			destroyGlass(glass)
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

local function reclaim(player: Player, glass: Glass)
	table.clear(glass.layers)
	for extra in glass.extras do
		glass.model:SetAttribute(extra, 0)
	end
	table.clear(glass.extras)
	glass.shaken = false
	glass.drunk = 0
	glass.ordered = false
	glass.owner = player.UserId
	glass.model:SetAttribute("Shaken", nil)
	glass.model:SetAttribute("Bartender", nil)
	glass.model:SetAttribute("Drinker", nil)
	glass.model:SetAttribute("Ordered", nil)
	glass.model:SetAttribute("Owner", player.UserId)
	sync(glass)
	describe(glass)
	glass.model:SetAttribute("State", PREPARING)
end

local function reclaimIfFinished(player: Player, root: BasePart, glass: Glass?)
	if
		glass
		and glass.model:GetAttribute("Holder") == 0
		and isStaff(player, root)
		and inReach(root, homeOf(glass.model), Config.Reach)
		and GlassRules.isFinished(glass.model)
	then
		reclaim(player, glass)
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

local function takeStock(player: Player, target: Instance): boolean
	local source = target:GetAttribute("Source")
	local extra = target:GetAttribute("Extra")
	if source then
		if countOwned(player) >= Config.MaxGlassesEach then
			notify(player, "TooMany")
			return true
		end
		local glass = makeGlass(player, source, (target :: Model):GetPivot())
		hold(player, glass.model)
		glass.model.Parent = items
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

local function take(player: Player, root: BasePart, target: unknown)
	if typeof(target) ~= "Instance" then
		return
	end
	local glass = glasses[target]
	if not glass and not target:IsDescendantOf(stations) then
		return
	end
	local current = held[player]
	if current then
		local currentGlass = glasses[current]
		if currentGlass and not currentGlass.tool then
			notify(player, "HandsFull")
			return
		elseif not currentGlass then
			release(player)
		end
	end
	if glass then
		if glass.model:GetAttribute("Holder") ~= 0 or glass.model:GetAttribute("Filling") then
			return
		elseif not GlassRules.canTake(player, glass.model, isStaff(player, root)) then
			notify(player, if glass.model:GetAttribute("State") == PREPARING then "NotYours" else "NotYourDrink")
			return
		elseif not inReach(root, homeOf(target), Config.TakenReach) then
			return
		end
		reclaimIfFinished(player, root, glass)
		if glass.model:GetAttribute("State") == PREPARING then
			stow(player)
			glass.touched = os.clock()
			hold(player, glass.model)
			return
		elseif countCarried(player) >= Config.MaxDrinksEach then
			notify(player, "TooManyDrinks")
			return
		end
		if glass.model:GetAttribute("State") == SERVED and Orders.fill(player, glass.model:GetAttribute("Drink")) then
			glass.ordered = true
			glass.model:SetAttribute("Ordered", true)
			local maker = Players:GetPlayerByUserId(glass.owner)
			if maker then
				notify(maker, "OrderFilled")
			end
		end
		stow(player)
		glass.model:SetAttribute("State", TAKEN)
		glass.model:SetAttribute("Drinker", player.UserId)
		glass.touched = os.clock()
		carry(player, glass)
	elseif not isStaff(player, root) then
		notify(player, "StaffOnly")
	elseif inReach(root, homeOf(target), Config.Reach) then
		stow(player)
		takeStock(player, target)
	end
end

local function putDown(player: Player, root: BasePart, position: Vector3): boolean
	local model = held[player]
	local glass = model and glasses[model]
	if not glass or not inReach(root, position, Config.Reach) then
		return false
	end
	local feet = Placement.feet(player.Character :: Model)
	local surface = feet and Placement.surfaceAt(position, feet)
	if not surface then
		return false
	end
	local spot = Placement.snap(surface, stands())
	if not Placement.isClear(spot, glass.kind, obstacles(), glass.model) then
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
	reclaimIfFinished(player, root, glass)
	return true
end

local function isWorkable(player: Player, root: BasePart, glass: Glass?): boolean
	return glass ~= nil
		and glasses[glass.model] == glass
		and GlassRules.isMaker(player, glass.model)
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
	if not source or not glass or source == glass.model or not isWorkable(player, root, glass) then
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
	if Drinks.total(glass.layers) >= glass.capacity - AMOUNT_EPSILON then
		notify(player, "Full")
		return
	end
	begin(player, { kind = "Pour", source = source, glass = glass, ingredient = ingredient, elapsed = 0 })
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
	if not glass or glass.kind ~= SHAKER then
		return
	elseif Drinks.total(glass.layers) <= AMOUNT_EPSILON then
		notify(player, "Empty")
		return
	end
	begin(player, { kind = "Shake", source = glass.model, elapsed = 0 })
	glass.model:SetAttribute("Shaking", true)
end

local function serve(player: Player, root: BasePart, target: unknown)
	local glass = if typeof(target) == "Instance" then glasses[target] else nil
	if not glass or glass.kind == SHAKER or not isWorkable(player, root, glass) then
		return
	elseif Drinks.total(glass.layers) <= AMOUNT_EPSILON then
		notify(player, "Empty")
		return
	end
	stopWork(player)
	describe(glass)
	glass.touched = os.clock()
	glass.model:SetAttribute("Bartender", player.DisplayName)
	glass.model:SetAttribute("State", SERVED)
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
	if Drinks.total(glass.layers) < glass.capacity * 0.02 then
		table.clear(glass.layers)
	end
	Drunkenness.drink(player, taken)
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
	if not DrinkEffects.atBar(staffArea, root.Position) then
		notify(player, "TooFarToOrder")
	elseif Orders.place(player, name) then
		notify(player, "Ordered")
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
	Serve = serve,
	Sip = sip,
	Chug = chug,
	Order = order,
	PutAway = putAway,
	Wash = release,
	Stop = stopWork,
}

actionRemote.OnServerEvent:Connect(function(player: Player, action: unknown, argument: unknown)
	local handler = if typeof(action) == "string" then handlers[action] else nil
	if not handler or Drunkenness.isOut(player) then
		return
	end
	local root = rootOf(player)
	if not root then
		return
	end
	if action ~= "Stop" then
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
		Drinks.add(glass.layers, ingredient, math.min(room, Config.Ingredients[ingredient].rate * dt))
	end
	glass.model:SetAttribute("Filling", if shaker then SHAKER else job.ingredient)
	if os.clock() - glass.syncedAt >= Config.PourSyncGap then
		sync(glass)
	end
	if room <= AMOUNT_EPSILON then
		stopWork(player)
	end
end

local function keepShaking(job: Work): boolean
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
		return keepShaking(job)
	elseif job.kind == "Chug" then
		return keepChugging(player, job, dt)
	elseif not job.glass then
		return inReach(root, (job.source :: any).Hit.Position, Config.Reach)
	elseif isWorkable(player, root, job.glass) then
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

local function sweep()
	local now = os.clock()
	for player, model in held do
		local root = rootOf(player)
		if not root or (not glasses[model] and not isStaff(player, root)) then
			release(player)
		end
	end
	for _, glass in glasses do
		if glass.model:GetAttribute("Holder") == 0 then
			local state = glass.model:GetAttribute("State")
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

Drunkenness.start(putAway)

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
	for _, glass in glasses do
		if glass.owner == player.UserId and glass.model:GetAttribute("State") == PREPARING then
			destroyGlass(glass)
		end
	end
end)

for _, station in stations:GetChildren() do
	for _, source in station.Glasses:GetChildren() do
		source:SetAttribute("Home", source:GetPivot())
	end
end

while true do
	task.wait(Config.Cleanup.every)
	sweep()
	Orders.expire()
end
