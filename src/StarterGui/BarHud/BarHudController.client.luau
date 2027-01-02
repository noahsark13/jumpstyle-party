local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BottleService = require(ReplicatedStorage.Config:WaitForChild("BottleService"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending"))
local Drinking = require(ReplicatedStorage.Config:WaitForChild("Drinking"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local barModules = ReplicatedStorage:WaitForChild("Bar")
local BarAreas = require(barModules:WaitForChild("BarAreas"))
local DrinkEffects = require(barModules:WaitForChild("DrinkEffects"))
local Drinks = require(barModules:WaitForChild("Drinks"))
local GlassRules = require(barModules:WaitForChild("GlassRules"))
local GlassShapes = require(barModules:WaitForChild("GlassShapes"))
local Placement = require(barModules:WaitForChild("Placement"))
local RecipeCard =
	require(Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Bar"):WaitForChild("RecipeCard"))
local RecipeGuide = require(script.Parent:WaitForChild("RecipeGuide"))
local TableShare = require(barModules:WaitForChild("TableShare"))

local PREPARING, SERVED, TAKEN, OPEN = GlassRules.PREPARING, GlassRules.SERVED, GlassRules.TAKEN, GlassRules.OPEN
local SHAKER = "Shaker"
local RAY_LENGTH = 80
local ACTIVE_RANGE = 60
local METER_LIFT = 0.25
local TIP_OFFSET = Vector2.new(18, 14)
local GHOST_TRANSPARENCY = 0.45
local GHOST_OK = Color3.fromRGB(225, 235, 240)
local GHOST_BAD = Color3.fromRGB(200, 60, 60)
local PINNED = Color3.fromRGB(62, 62, 71)
local UNPINNED = Color3.fromRGB(38, 38, 44)

local player = Players.LocalPlayer
local hud = script.Parent
local tip = hud:WaitForChild("Tip")
local actions = hud:WaitForChild("Actions")
local actionsHome = actions.Position
local servePrompt = hud:WaitForChild("ServePrompt")
local serveScale = servePrompt:WaitForChild("Pop")
local side = hud:WaitForChild("Side")
local makingCard = side:WaitForChild("Making")
local orderCard = side:WaitForChild("Orders")
local sideScale = side:WaitForChild("UIScale")
local reticle = hud:WaitForChild("Reticle")
local rowTemplate = hud:WaitForChild("Templates"):WaitForChild("Row")
local orderTemplate = hud.Templates:WaitForChild("Order")
local controls = hud:WaitForChild("BarControls")
local drinkMeter = hud:WaitForChild("DrinkMeter")
local drinkFill = drinkMeter:WaitForChild("Fill")
local menu = player:WaitForChild("PlayerGui"):WaitForChild("DrinkMenu")
local hotbarBag = player.PlayerGui:WaitForChild("Hotbar"):WaitForChild("Bag")

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local actionRemote = remotes:WaitForChild("Bar_Action")
local noticeRemote = remotes:WaitForChild("Bar_Notice")
local templates = ReplicatedStorage:WaitForChild("Barware")
local bar = Workspace:WaitForChild("Club"):WaitForChild("Bar")
local stations = bar:WaitForChild("Stations")
local staffArea = bar:WaitForChild("StaffArea")
local items = Workspace:WaitForChild("BarItems")

local highlight = templates:WaitForChild("Parts"):WaitForChild("Hover"):Clone()
highlight.Parent = hud
local customerHighlight = Instance.new("Highlight")
customerHighlight.Name = "CustomerHighlight"
customerHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
customerHighlight.FillColor = Config.CustomerHighlight.color
customerHighlight.FillTransparency = Config.CustomerHighlight.fill
customerHighlight.OutlineColor = Config.CustomerHighlight.color
customerHighlight.Enabled = false
customerHighlight.Parent = hud
local guide = RecipeGuide.new(player, stations, items, templates.Parts:WaitForChild("Needed"), hud)
local making = RecipeCard.new(makingCard, rowTemplate)

local KEY_NAMES = {
	Action = { key = "F", pad = "X" },
	PutAway = { key = "Q", pad = "B" },
	Recipes = { key = "R", pad = "Y" },
}

local bottles = {}
local stockGlasses = {}
local stands = {}
local taps = {}
local ghosts = {}
local pinned = nil
local busy = false
local lastPlaced = nil
local lastFilled = nil
local pointer = Vector2.zero
local touchStart = nil
local touchedAt = -math.huge
local noticeText = nil
local noticeUntil = 0
local current = nil
local secondary = nil
local press = nil
local orderRows = {}
local rowCustomers = {}
local takenCustomer: Player? = nil
local meterGlass = nil
local meterShare = 0
local popAt = 0
local poppedFor = nil

local function watch(folder: Instance, add: (any) -> ())
	folder.ChildAdded:Connect(add)
	for _, child in folder:GetChildren() do
		task.spawn(add, child)
	end
end

watch(stations, function(station)
	watch(station:WaitForChild("Bottles"), function(bottle)
		table.insert(bottles, bottle)
	end)
	watch(station:WaitForChild("Glasses"), function(glass)
		table.insert(stockGlasses, glass)
	end)
	watch(station:WaitForChild("Taps"), function(tap)
		table.insert(taps, tap)
		table.insert(stands, tap:WaitForChild("Hit"):WaitForChild("Stand"))
	end)
end)

local function send(action: string, argument: any?)
	actionRemote:FireServer(action, argument)
end

local function inputKind(): string
	local last = UserInputService:GetLastInputType()
	if last == Enum.UserInputType.Touch then
		return "Touch"
	elseif string.find(last.Name, "Gamepad", 1, true) then
		return "Gamepad"
	end
	return "Mouse"
end

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function isStaff(root: BasePart): boolean
	return BarAreas.canServe(player, staffArea, root.Position)
end

local function scan(): (Instance?, { Instance })
	local held = nil
	local resting = { stations :: Instance }
	for _, list in { items:GetChildren(), bottles } do
		for _, item in list do
			local holder = item:GetAttribute("Holder")
			if holder == player.UserId then
				held = item
			elseif holder == 0 and item.Parent == items then
				table.insert(resting, item)
			end
		end
	end
	return held, resting
end

local function owningItem(part: Instance): Instance?
	local node: Instance? = part
	while node and node ~= Workspace do
		for _, name in { "Kind", "Source", "Extra", "Sink", "Puller", "Ingredient" } do
			if node:GetAttribute(name) ~= nil then
				return node
			end
		end
		node = node.Parent
	end
	return nil
end

local function pointerRay(): Ray
	if Headset.on() then
		return Headset.pointer()
	end
	return Workspace.CurrentCamera:ViewportPointToRay(pointer.X, pointer.Y)
end

local function contents(glass: Instance): { Drinks.Layer }
	return Drinks.decode(glass:GetAttribute("Layers"))
end

local function canDrink(glass: Instance?): boolean
	return glass ~= nil
		and glass:GetAttribute("Kind") ~= nil
		and glass:GetAttribute("State") == TAKEN
		and #contents(glass) > 0
end

local function canShake(held: Instance?): boolean
	return held ~= nil and held:GetAttribute("Kind") == SHAKER and #contents(held) > 0
end

local function isMine(glass: Instance): boolean
	return GlassRules.isMaker(player, glass)
end

local function glassIntent(target: Instance, held: Instance?, staff: boolean)
	local title = target:GetAttribute("Drink")
	local finished = staff and GlassRules.isFinished(target)
	local mine = isMine(target) or finished or GlassRules.canPour(player, target, held)
	local open = target:GetAttribute("State") == OPEN
	local maker = target:GetAttribute("Bartender")
	if target:GetAttribute("State") == SERVED and maker then
		title = `{title}, by {maker}`
	end
	local intent = { title = title, model = target, glass = target }
	local heldKind = held and held:GetAttribute("Kind")
	if held and held:GetAttribute("Sealed") then
		intent.hint = Config.Notices.PopFirst
	elseif held and canShake(held) and not held:GetAttribute("Shaken") then
		intent.hint = "Hold to shake"
	elseif held and mine and (held:GetAttribute("Ingredient") or heldKind == SHAKER) then
		local ingredient = held:GetAttribute("Ingredient")
		local layers = if finished then {} else contents(target)
		local ours = finished or isMine(target)
		local needed = if ours and ingredient then Drinks.needed(pinned, layers, ingredient) else nil
		if needed and needed <= Config.EmptyOunces then
			intent.hint = Config.Notices.Enough
			return intent
		elseif needed then
			intent.hint = `Pour {RecipeCard.ounces(needed)} oz {Config.Ingredients[ingredient].short}`
		else
			intent.hint = if ingredient then `Hold to pour {Config.Ingredients[ingredient].short}` else "Hold to pour"
		end
		intent.action, intent.argument, intent.hold = "Pour", target, needed == nil
	elseif held and mine and held:GetAttribute("Extra") then
		if not GlassRules.takesExtra(target:GetAttribute("Kind"), held:GetAttribute("Extra")) then
			intent.hint = Config.Notices.NoFruit
			return intent
		end
		intent.hint = `Add {string.lower(Config.Extras[held:GetAttribute("Extra")].name)}`
		intent.action, intent.argument = "Add", target
	elseif not heldKind then
		if open and GlassRules.isEmpty(target) then
			intent.hint = if TableShare.canUse(player, target)
				then Config.Notices.PourFirst
				else Config.Notices[TableShare.shareNotice(target)]
		elseif GlassRules.canTake(player, target, staff) then
			intent.hint = if finished then "Pick up to refill" else "Pick Up"
			intent.action, intent.argument = "Take", target
		else
			intent.hint = if target:GetAttribute("State") == PREPARING
				then Config.Notices.NotYours
				elseif open then Config.Notices[TableShare.shareNotice(target)]
				else Config.Notices.NotYourDrink
		end
	end
	return intent
end

local function tableBottleIntent(target: Instance, held: Instance?)
	local left = target:GetAttribute("Left")
	local intent = {
		title = `{Config.Ingredients[target:GetAttribute("Ingredient")].name}, from {target:GetAttribute("Buyer")}`,
		model = target,
	}
	if not TableShare.canUse(player, target) then
		intent.hint = Config.Notices[TableShare.shareNotice(target)]
	elseif left <= Config.EmptyOunces then
		intent.hint = Config.Notices.BottleEmpty
	elseif target:GetAttribute("Sealed") then
		intent.hint = "Pick up to shake and pop"
		if not held or held:GetAttribute("State") ~= PREPARING then
			intent.action, intent.argument = "Take", target
		end
	else
		intent.hint = `Pick up to pour, {math.ceil(left / target:GetAttribute("Size") * 100)}% left`
		if not held or held:GetAttribute("State") ~= PREPARING then
			intent.action, intent.argument = "Take", target
		end
	end
	return intent
end

local function stockIntent(target: Instance, held: Instance?, staff: boolean)
	local source = target:GetAttribute("Source")
	local extra = target:GetAttribute("Extra")
	local ingredient = target:GetAttribute("Ingredient")
	local heldGlass = held and held:GetAttribute("Kind")
	if target:GetAttribute(TableShare.ATTRIBUTE) then
		return tableBottleIntent(target, held)
	elseif target:GetAttribute("Sink") then
		if not heldGlass then
			return nil
		end
		return { title = "Sink", hint = "Wash the glass", action = "Wash" }
	elseif not staff then
		return nil
	elseif target:GetAttribute("Puller") then
		return {
			title = Config.Ingredients[ingredient].name,
			hint = "Hold to pour",
			action = "Pull",
			argument = target,
			hold = true,
			model = target:FindFirstChild("Lever"),
		}
	end
	local title = if source
		then Config.Glasses[source].name
		elseif extra then Config.Extras[extra].name
		else Config.Ingredients[ingredient].name
	local intent = { title = title, model = if target:IsA("Model") then target else nil }
	if not heldGlass then
		intent.hint = "Pick Up"
		intent.action, intent.argument = "Take", target
	end
	return intent
end

local function obstacles(): { Instance }
	local list = items:GetChildren()
	local fixtures = Placement.fixtures()
	table.move(fixtures, 1, #fixtures, #list + 1, list)
	table.move(bottles, 1, #bottles, #list + 1, list)
	table.move(stockGlasses, 1, #stockGlasses, #list + 1, list)
	return list
end

local function isCarried(held: Instance?): boolean
	return held ~= nil and held:GetAttribute("Carrier") == player.UserId
end

local function findSpot(held: Instance, root: BasePart, ray: Ray): (Vector3?, boolean)
	local hit = Placement.cast(ray.Origin, ray.Direction * RAY_LENGTH)
	local feet = Placement.feet(player.Character)
	if not hit or not feet or not Placement.isSurface(hit, feet) then
		return nil, false
	elseif (hit.Position - root.Position).Magnitude > Config.Reach then
		return nil, false
	end
	local spot = if held:GetAttribute("Kind") then Placement.snap(hit.Position, stands) else hit.Position
	return spot, Placement.isClear(spot, held, obstacles())
end

local function ghostKey(held: Instance): string
	local kind = held:GetAttribute("Kind")
	if kind then
		return kind
	end
	return `{held.Name}/{held:GetAttribute("Ingredient")}/{held:GetAttribute("Sealed") == true}`
end

local function makeGhost(held: Instance): Model
	local kind = held:GetAttribute("Kind")
	local ghost = if kind then templates.Glasses[kind]:Clone() else held:Clone() :: Model
	for _, child in ghost:GetDescendants() do
		if child:IsA("BasePart") then
			child.Material = Enum.Material.SmoothPlastic
			child.Transparency = GHOST_TRANSPARENCY
			child.CanQuery = false
			child.CanCollide = false
			child.CanTouch = false
		elseif not child:IsA("Model") then
			child:Destroy()
		end
	end
	return ghost
end

local function showGhost(held: Instance?, spot: Vector3?, clear: boolean)
	local key = if held then ghostKey(held) else nil
	for name, ghost in ghosts do
		if name ~= key or not spot then
			ghost.Parent = nil
		end
	end
	if not held or not key or not spot then
		return
	end
	local ghost = ghosts[key]
	if not ghost then
		ghost = makeGhost(held)
		ghosts[key] = ghost
	end
	for _, part in ghost:GetDescendants() do
		if part:IsA("BasePart") then
			part.Color = if clear then GHOST_OK else GHOST_BAD
		end
	end
	ghost:PivotTo(CFrame.new(spot))
	ghost.Parent = Workspace.CurrentCamera
end

local function distanceTo(root: BasePart, target: Instance): number
	local home = target:GetAttribute("Home")
	local position = if home then home.Position else (target :: PVInstance):GetPivot().Position
	return (position - root.Position).Magnitude
end

local function inReach(root: BasePart, target: Instance): boolean
	return distanceTo(root, target) <= if target:GetAttribute("Kind") then Config.TakenReach else Config.Reach
end

local function findIntent(root: BasePart, held: Instance?, resting: { Instance })
	local ray = pointerRay()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = resting
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * RAY_LENGTH, params)
	local target = hit and owningItem(hit.Instance)
	if target and distanceTo(root, target) <= Config.HintReach then
		local intent = if target:GetAttribute("Kind")
			then glassIntent(target, held, isStaff(root))
			else stockIntent(target, held, isStaff(root))
		if intent and not inReach(root, target) then
			return { title = intent.title, hint = Config.Notices.TooFar, glass = intent.glass }, nil, false
		elseif intent then
			return intent, nil, false
		end
	end
	if held and held:GetAttribute("BuyerId") and not held:GetAttribute("Kind") and held:GetAttribute("Ingredient") then
		local spot, clear = findSpot(held, root, ray)
		local offTable = spot ~= nil and isCarried(held) and not TableShare.tableNear(spot, BottleService.OrderReach)
		if offTable and not held:GetAttribute("Sealed") then
			return {
				title = Config.Ingredients[held:GetAttribute("Ingredient")].name,
				hint = Config.Notices.SetAtTable,
				quiet = true,
			},
				nil,
				false
		elseif spot and not offTable then
			return {
				title = Config.Ingredients[held:GetAttribute("Ingredient")].name,
				hint = if clear then "Set Down" else Config.Notices.NoRoom,
				action = if clear then "Set" else nil,
				argument = spot,
			},
				spot,
				clear
		end
	end
	if held and held:GetAttribute("Sealed") then
		local pressure = held:GetAttribute("Pressure") or 0
		return {
			title = Config.Ingredients[held:GetAttribute("Ingredient")].name,
			hint = if pressure > 0 then `Shaken {math.floor(pressure * 100)}%, click to pop` else "Click to pop",
			action = "Pop",
			argument = ray.Direction.Unit,
		},
			nil,
			false
	elseif not held or not held:GetAttribute("Kind") then
		return nil, nil, false
	end
	local spot, clear = findSpot(held, root, ray)
	if spot then
		return {
			title = held:GetAttribute("Drink"),
			hint = if not clear
				then Config.Notices.NoRoom
				elseif canDrink(held) then "Set down, or hold to chug"
				elseif canShake(held) then "Set down, or hold to shake"
				else "Set Down",
			action = if clear then "Set" else nil,
			argument = spot,
			glass = held,
		},
			spot,
			clear
	elseif canDrink(held) then
		return { title = held:GetAttribute("Drink"), hint = "Drink", action = "Sip", glass = held, quiet = true },
			nil,
			false
	elseif canShake(held) then
		return {
			title = held:GetAttribute("Drink"),
			hint = "Hold to shake",
			glass = held,
			quiet = held:GetAttribute("Shaken") == true,
		},
			nil,
			false
	end
	return nil, nil, false
end

local function fillingGlass(held: Instance?): Instance?
	if held and held:FindFirstChild("Target") and held.Target.Value then
		return held.Target.Value
	end
	for _, tap in taps do
		if tap:GetAttribute("Puller") == player.UserId then
			return tap.Target.Value
		end
	end
	return nil
end

local function glassInProgress(root: BasePart, held: Instance?): Instance?
	local filling = fillingGlass(held)
	if filling then
		lastFilled = filling
		return filling
	elseif
		lastFilled
		and lastFilled.Parent == items
		and lastFilled:GetAttribute("State") == PREPARING
		and isMine(lastFilled)
		and inReach(root, lastFilled)
	then
		return lastFilled
	end
	return nil
end

local function canServe(glass: Instance?): boolean
	return glass ~= nil
		and glass.Parent == items
		and isMine(glass)
		and not GlassRules.isSelfPoured(glass)
		and glass:GetAttribute("Kind") ~= SHAKER
		and #contents(glass) > 0
end

local function serveHere(glass: Instance, spot: Vector3)
	send("Set", spot)
	local deadline = os.clock() + 1
	while glass:GetAttribute("Holder") ~= 0 and os.clock() < deadline do
		task.wait()
	end
	task.wait(Config.ActionGapGuard * 1.5)
	if glass:GetAttribute("Holder") == 0 then
		send("Serve", glass)
	end
end

local function servable(root: BasePart, glass: Instance?): boolean
	return canServe(glass) and (glass :: Instance):GetAttribute("Holder") == 0 and inReach(root, glass :: Instance)
end

local function glassToServe(root: BasePart, intent): Instance?
	for _, glass in { intent and intent.glass or false, lastPlaced or false, lastFilled or false } do
		if glass and servable(root, glass) then
			return glass
		end
	end
	local best, nearest = nil, math.huge
	for _, glass in items:GetChildren() do
		if servable(root, glass) and distanceTo(root, glass) < nearest then
			best, nearest = glass, distanceTo(root, glass)
		end
	end
	return best
end

local function findSecondary(root: BasePart, held: Instance?, intent, spot: Vector3?, clear: boolean)
	if held and held:GetAttribute("Sealed") then
		return {
			label = if (held:GetAttribute("Pressure") or 0) > 0 then "Shake More" else "Shake",
			action = "Shake",
			hold = true,
		}
	elseif held and held:GetAttribute("Kind") == SHAKER then
		if not canShake(held) then
			return nil
		end
		return { label = if held:GetAttribute("Shaken") then "Shake Again" else "Shake", action = "Shake", hold = true }
	elseif held and held:GetAttribute("State") == TAKEN then
		return if canDrink(held) then { label = "Drink", action = "Sip" } else nil
	elseif held and canServe(held) then
		if spot and clear then
			return {
				label = "Serve Here",
				glass = held,
				at = spot,
				run = function()
					serveHere(held, spot)
				end,
			}
		end
		return nil
	end
	local glass = glassToServe(root, intent)
	if glass then
		return {
			label = "Serve",
			action = "Serve",
			argument = glass,
			glass = glass,
			at = glass:GetAttribute("Home").Position,
		}
	end
	return nil
end

local function perform(intent)
	if intent.run then
		task.spawn(intent.run)
	elseif intent.action then
		if intent.hold then
			busy = true
		end
		if intent.action == "Set" then
			lastPlaced = intent.glass
		end
		send(intent.action, intent.argument)
	end
end

local function beginPress(intent)
	local held = scan()
	local starts = intent ~= nil and intent.hold and intent.action ~= "Pull"
	if canDrink(held) or (canShake(held) and not starts) then
		press = { at = os.clock(), intent = intent }
	elseif intent then
		perform(intent)
	end
end

local function stepPress(held: Instance?)
	if not press or busy then
		return
	end
	local waited = os.clock() - press.at
	if canDrink(held) and waited >= Drinking.Chug.holdSeconds then
		press = nil
		perform({ action = "Chug", hold = true })
	elseif canShake(held) and waited >= Config.ShakeHoldSeconds then
		press = nil
		perform({ action = "Shake", hold = true })
	end
end

local function stopHolding()
	if press then
		local intent = press.intent
		press = nil
		if intent then
			perform(intent)
		end
	end
	if busy then
		busy = false
		send("Stop")
	end
end

local function setButton(button: GuiObject, visible: boolean, label: string?)
	button.Visible = visible
	if label then
		button.Label.Text = label
	end
	local kind = inputKind()
	local names = KEY_NAMES[button.Name]
	button.Key.Visible = kind ~= "Touch"
	button.Key.Text = if kind == "Gamepad" then names.pad else names.key
end

local function isCompact(): boolean
	return Headset.room(hud).Y < Config.SideCompact.below
end

local function drawMaking(glass: Instance?)
	if pinned then
		local glassInUse, shaker = guide:vessels()
		making:showRecipe(pinned, glassInUse, shaker, if isCompact() then Config.SideCompact.steps else nil)
	elseif glass and isMine(glass) and #contents(glass) > 0 then
		making:showContents(glass)
	else
		making:hide()
	end
end

local function drawDrinkMeter(held: Instance?, dt: number)
	local drinking = held ~= nil and canDrink(held)
	drinkMeter.Visible = drinking
	if not drinking then
		meterGlass = nil
		return
	end
	local glass = held :: Instance
	local layers = contents(glass)
	local share = math.clamp(Drinks.total(layers) / (glass:GetAttribute("Fullest") or math.huge), 0, 1)
	if meterGlass ~= glass then
		meterGlass, meterShare = glass, share
	end
	meterShare += (share - meterShare) * (1 - math.exp(-dt * Config.DrinkMeterFollow))
	drinkFill.Size = UDim2.fromScale(meterShare, 1)
	drinkFill.BackgroundColor3 = Drinks.color(layers):Lerp(Color3.new(1, 1, 1), METER_LIFT)
end

local function clock(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function orderRow(index: number)
	local row = orderRows[index]
	if not row then
		row = orderTemplate:Clone()
		row.LayoutOrder = index
		row.Activated:Connect(function()
			takenCustomer = rowCustomers[index]
			if player:GetAttribute("Recipe") ~= row.Drink.Text then
				send("Recipe", row.Drink.Text)
			end
		end)
		row.Parent = orderCard.List
		orderRows[index] = row
	end
	return row
end

local function customerFor(name: string): Player?
	if takenCustomer and takenCustomer.Parent == Players and takenCustomer:GetAttribute("Order") == name then
		return takenCustomer
	end
	local first, since = nil, math.huge
	for _, customer in Players:GetPlayers() do
		local at = customer:GetAttribute("OrderedAt") or 0
		if customer:GetAttribute("Order") == name and at < since then
			first, since = customer, at
		end
	end
	return first
end

local function drawCustomer(customer: Player?)
	local character = if customer then customer.Character else nil
	customerHighlight.Adornee = character
	customerHighlight.Enabled = character ~= nil
end

local function drawOrders(staff: boolean)
	local taken = if staff and pinned then customerFor(pinned.name) else nil
	drawCustomer(taken)
	local waiting = {}
	if staff then
		for _, customer in Players:GetPlayers() do
			if customer:GetAttribute("Order") then
				table.insert(waiting, customer)
			end
		end
		table.sort(waiting, function(a, b)
			return (a:GetAttribute("OrderedAt") or 0) < (b:GetAttribute("OrderedAt") or 0)
		end)
	end
	local shown = math.min(#waiting, Drinking.Orders.maxShown)
	orderCard.Visible = shown > 0
	for index = 1, shown do
		local customer = waiting[index]
		local name = customer:GetAttribute("Order")
		local row = orderRow(index)
		row.Visible = true
		row.Drink.Text = name
		rowCustomers[index] = customer
		local waited = math.max(0, Workspace:GetServerTimeNow() - (customer:GetAttribute("OrderedAt") or 0))
		row.Who.Text = `{customer.DisplayName}, {clock(waited)}`
		row.BackgroundColor3 = if customer == taken then PINNED else UNPINNED
	end
	for index = shown + 1, #orderRows do
		orderRows[index].Visible = false
	end
end

local function drawServe()
	local Prompt = Config.ServePrompt
	local glass, at = nil, nil
	if secondary and secondary.at and not busy then
		glass, at = secondary.glass, secondary.at
	end
	local point, onScreen = Vector3.zero, false
	if glass then
		local rim = GlassShapes[glass:GetAttribute("Kind")].Rim.height
		point, onScreen = Workspace.CurrentCamera:WorldToScreenPoint(at + Vector3.yAxis * (rim + Prompt.above))
	end
	servePrompt.Visible = glass ~= nil
	if not glass then
		poppedFor = nil
		return
	end
	local name = glass:GetAttribute("Drink")
	local customer = customerFor(name)
	local ready = customer ~= nil or (if pinned then pinned.name == name else DrinkEffects.recipe(name) ~= nil)
	local popKey = if ready then name else glass
	if poppedFor ~= popKey then
		poppedFor, popAt = popKey, os.clock()
	end
	local grown = math.min(1, (os.clock() - popAt) / Prompt.popSeconds)
	serveScale.Scale = Prompt.popFrom + (1 - Prompt.popFrom) * (1 - (1 - grown) ^ 2)

	local half, height = servePrompt.AbsoluteSize.X / 2, servePrompt.AbsoluteSize.Y
	local area = hud.AbsoluteSize
	local x, y = point.X, point.Y
	if not onScreen then
		x, y = area.X / 2, area.Y / 2
	end
	servePrompt.Position = UDim2.fromOffset(
		math.clamp(x, half + Prompt.margin, math.max(half + Prompt.margin, area.X - half - Prompt.margin)),
		math.clamp(y, height + Prompt.margin, math.max(height + Prompt.margin, area.Y - Config.HotbarClearance))
	)
	local kind = inputKind()
	servePrompt.Key.Visible = kind ~= "Touch"
	servePrompt.Key.Text = if kind == "Gamepad" then KEY_NAMES.Action.pad else KEY_NAMES.Action.key
	servePrompt.BackgroundColor3 = if ready then Prompt.readyColor else Prompt.quietColor
	servePrompt.Words.Title.Text = "Serve"
	servePrompt.Words.Title.TextColor3 = if ready then Prompt.readyText else Prompt.quietText
	servePrompt.Words.Detail.Text = if customer then `{name} for {customer.DisplayName}` else name
	servePrompt.Words.Detail.TextColor3 = if ready then Prompt.readyDetail else Prompt.quietDetail
end

local function hotbarShown(): boolean
	local backpack = player:FindFirstChildOfClass("Backpack")
	local character = player.Character
	return (backpack ~= nil and backpack:FindFirstChildOfClass("Tool") ~= nil)
		or (character ~= nil and character:FindFirstChildOfClass("Tool") ~= nil)
end

local function canPutBack(held: Instance?): boolean
	if not held then
		return false
	elseif not held:GetAttribute("BuyerId") or held:GetAttribute("Kind") or isCarried(held) then
		return true
	end
	local home = held:GetAttribute("Home")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return home ~= nil and root ~= nil and (home.Position - root.Position).Magnitude <= BottleService.ReturnReach
end

local function putAwayLabel(held: Instance?): string
	if isCarried(held) then
		return "Put Away"
	elseif held and not held:GetAttribute("Kind") then
		return "Put Back"
	end
	return if canDrink(held) then "Put Away" else "Throw Out"
end

local function drawTip(intent)
	local now = os.clock()
	local notice = if now < noticeUntil then noticeText else nil
	local shown = notice ~= nil or (intent ~= nil and not intent.quiet)
	if inputKind() == "Touch" and now - touchedAt > Config.NoticeSeconds and not notice then
		shown = false
	end
	tip.Visible = shown
	if not shown then
		return
	end
	tip.Title.Text = if intent then intent.title else notice
	local hint = if intent then notice or intent.hint else nil
	tip.Hint.Visible = hint ~= nil
	tip.Hint.Text = if hint then hint else ""
	tip.Position = UDim2.fromOffset(pointer.X + TIP_OFFSET.X, pointer.Y + TIP_OFFSET.Y)
end

local function placeStack()
	local bottom = if hotbarShown() then Config.HotbarClearance else Config.BottomGap
	if hotbarBag.Visible then
		bottom += hotbarBag.AbsoluteSize.Y + Config.StackGap
	end
	actions.Position = UDim2.new(actionsHome.X, UDim.new(actionsHome.Y.Scale, -bottom))
	if actions.Visible and actions.AbsoluteSize.Y > 0 then
		bottom += actions.AbsoluteSize.Y + Config.StackGap
	end
	drinkMeter.Position = UDim2.new(actionsHome.X, UDim.new(actionsHome.Y.Scale, -bottom))
	if drinkMeter.Visible then
		bottom += drinkMeter.AbsoluteSize.Y + Config.StackGap
	end
	if hud:GetAttribute("StackTop") ~= bottom then
		hud:SetAttribute("StackTop", bottom)
	end
end

local function setMenu(name: string, value: boolean)
	if menu:GetAttribute(name) ~= value then
		menu:SetAttribute(name, value)
	end
end

local function clear()
	current, secondary = nil, nil
	drawCustomer(nil)
	highlight.Adornee = nil
	highlight.Enabled = false
	guide:hide()
	showGhost(nil, nil, false)
	tip.Visible = false
	actions.Visible = false
	servePrompt.Visible = false
	poppedFor = nil
	side.Visible = false
	reticle.Visible = false
	drinkMeter.Visible = false
	setMenu("Open", false)
	placeStack()
end

local function updatePointer()
	local kind = inputKind()
	if kind == "Mouse" then
		pointer = UserInputService:GetMouseLocation()
	elseif kind == "Gamepad" then
		pointer = Workspace.CurrentCamera.ViewportSize / 2
	end
end

local function step(dt: number)
	local root = rootPart()
	if not root or (BarAreas.distance(staffArea, root.Position) > ACTIVE_RANGE and #items:GetChildren() == 0) then
		clear()
		return
	end
	updatePointer()
	pinned = DrinkEffects.recipe(player:GetAttribute("Recipe"))
	local staff = isStaff(root)
	local atBar = staff or DrinkEffects.canOrder(player, staffArea, root.Position)
	setMenu("Staff", staff)
	if not atBar then
		setMenu("Open", false)
	end
	local open = menu:GetAttribute("Open") == true
	local held, resting = scan()
	stepPress(held)
	local intent, spot, clearSpot = nil, nil, false
	local handsBusy = player:GetAttribute("HandsBusy") == true
	if not open and not handsBusy then
		intent, spot, clearSpot = findIntent(root, held, resting)
	end
	local filling = fillingGlass(held)
	if not busy then
		current = intent
		secondary = if open or filling or handsBusy then nil else findSecondary(root, held, intent, spot, clearSpot)
	end
	local action = if intent then intent.action else nil
	local claimed = action ~= nil and action ~= "Sip" and action ~= "Set"
	hud:SetAttribute("ClaimsPointer", claimed or busy)
	local glow = if intent and intent.action then intent.model else nil
	highlight.Adornee = glow
	highlight.Enabled = glow ~= nil
	showGhost(held, if inputKind() == "Touch" then nil else spot, clearSpot)
	drawTip(intent)

	if staff then
		guide:step(pinned, root.Position, held, filling, glow)
	else
		guide:hide()
	end
	drawOrders(BarAreas.isBehindBar(player, staffArea, root.Position))
	local active = staff or held ~= nil
	actions.Visible = not open and (active or atBar or secondary ~= nil)
	local serving = secondary ~= nil and secondary.at ~= nil
	local clickDrinks = secondary ~= nil and secondary.action == "Sip" and spot == nil and inputKind() == "Mouse"
	setButton(
		actions.Action,
		secondary ~= nil and not serving and not clickDrinks,
		if secondary then secondary.label else nil
	)
	setButton(actions.PutAway, canPutBack(held), putAwayLabel(held))
	drawServe()
	local ordered = player:GetAttribute("Order")
	setButton(
		actions.Recipes,
		atBar,
		if staff then "Recipes" elseif ordered then `Ordered: {ordered}` else "Order a Drink"
	)
	side.Visible = staff and not open
	if staff then
		drawMaking(if held and held:GetAttribute("Kind") then held else glassInProgress(root, held))
	end
	drawDrinkMeter(held, dt)
	placeStack()
	reticle.Visible = active and not open and inputKind() == "Gamepad"
end

local function pressUse()
	if menu:GetAttribute("Open") or player:GetAttribute("HandsBusy") then
		return
	end
	local onPlayer = player:GetAttribute("PointingAt") and not hud:GetAttribute("ClaimsPointer")
	beginPress(if onPlayer then nil else current)
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		pressUse()
	elseif input.UserInputType == Enum.UserInputType.Touch then
		pointer = Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
		touchedAt = os.clock()
		touchStart = { at = os.clock(), position = pointer }
		step(0)
		if current and current.hold then
			pressUse()
			touchStart = nil
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		stopHolding()
	elseif input.UserInputType == Enum.UserInputType.Touch then
		if touchStart then
			local moved = (
				Vector2.new(input.Position.X, input.Position.Y)
				+ GuiService:GetGuiInset()
				- touchStart.position
			).Magnitude
			if os.clock() - touchStart.at < Config.TapTouchSeconds and moved < Config.TapTouchPixels then
				pressUse()
			end
			touchStart = nil
		end
		stopHolding()
	end
end)

controls:WaitForChild("Use").Pressed:Connect(pressUse)
controls.Use.Released:Connect(stopHolding)
controls:WaitForChild("Action").Pressed:Connect(function()
	if secondary and not player:GetAttribute("HandsBusy") and not UserInputService:GetFocusedTextBox() then
		beginPress(secondary)
	end
end)
controls.Action.Released:Connect(stopHolding)
controls:WaitForChild("PutAway").Pressed:Connect(function()
	if player:GetAttribute("CameraUp") then
		return
	elseif menu:GetAttribute("Open") then
		menu:SetAttribute("Open", false)
	elseif actions.PutAway.Visible and actions.Visible and not UserInputService:GetFocusedTextBox() then
		send("PutAway")
	end
end)
controls:WaitForChild("Recipes").Pressed:Connect(function()
	if player:GetAttribute("CameraUp") or UserInputService:GetFocusedTextBox() then
		return
	elseif menu:GetAttribute("Open") then
		menu:SetAttribute("Open", false)
	elseif actions.Visible and actions.Recipes.Visible then
		menu:SetAttribute("Open", true)
	end
end)

local function fitScreen()
	sideScale.Scale = if isCompact()
		then Config.SideCompact.scale
		else math.min(Config.SideMaxScale, Headset.room(hud).Y / Config.SideFullHeight)
end

hud:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()

makingCard:WaitForChild("Stop").Activated:Connect(function()
	if pinned then
		send("Recipe", pinned.name)
	end
end)

noticeRemote.OnClientEvent:Connect(function(notice: string)
	noticeText = Config.Notices[notice]
	noticeUntil = os.clock() + Config.NoticeSeconds
end)

RunService:BindToRenderStep("BarHud", Enum.RenderPriority.Last.Value, step)
