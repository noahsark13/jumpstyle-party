local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BottleService = require(ReplicatedStorage.Config:WaitForChild("BottleService"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending"))
local Drinking = require(ReplicatedStorage.Config:WaitForChild("Drinking"))
local barModules = ReplicatedStorage:WaitForChild("Bar")
local BarAreas = require(barModules:WaitForChild("BarAreas"))
local DrinkEffects = require(barModules:WaitForChild("DrinkEffects"))
local Drinks = require(barModules:WaitForChild("Drinks"))
local GlassRules = require(barModules:WaitForChild("GlassRules"))
local GlassShapes = require(barModules:WaitForChild("GlassShapes"))
local Placement = require(barModules:WaitForChild("Placement"))
local RecipeGuide = require(script.Parent:WaitForChild("RecipeGuide"))
local TableShare = require(barModules:WaitForChild("TableShare"))

local PREPARING, SERVED, TAKEN, OPEN = GlassRules.PREPARING, GlassRules.SERVED, GlassRules.TAKEN, GlassRules.OPEN
local SHAKER = "Shaker"
local RAY_LENGTH = 80
local ACTIVE_RANGE = 60
local TIP_OFFSET = Vector2.new(18, 14)
local GHOST_TRANSPARENCY = 0.45
local GHOST_OK = Color3.fromRGB(225, 235, 240)
local GHOST_BAD = Color3.fromRGB(200, 60, 60)
local ROW_WHITE = Color3.fromRGB(245, 245, 247)
local ROW_MUTED = Color3.fromRGB(130, 130, 140)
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
local mixCard = side:WaitForChild("Mix")
local recipeCard = side:WaitForChild("Recipes")
local orderCard = side:WaitForChild("Orders")
local reticle = hud:WaitForChild("Reticle")
local rowTemplate = hud:WaitForChild("Templates"):WaitForChild("Row")
local recipeTemplate = hud.Templates:WaitForChild("Recipe")
local orderTemplate = hud.Templates:WaitForChild("Order")
local controls = hud:WaitForChild("BarControls")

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
local guide = RecipeGuide.new(player, stations, items, templates.Parts:WaitForChild("Needed"), hud)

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
local rows = {}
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
local specialShown = nil
local staffNow = false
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
	local camera = Workspace.CurrentCamera
	return camera:ViewportPointToRay(pointer.X, pointer.Y)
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
	elseif held and mine and (held:GetAttribute("Ingredient") or heldKind == SHAKER) then
		local ingredient = held:GetAttribute("Ingredient")
		intent.hint = if ingredient then `Hold to pour {Config.Ingredients[ingredient].short}` else "Hold to pour"
		intent.action, intent.argument, intent.hold = "Pour", target, true
	elseif held and mine and held:GetAttribute("Extra") then
		intent.hint = `Add {string.lower(Config.Extras[held:GetAttribute("Extra")].name)}`
		intent.action, intent.argument = "Add", target
	elseif not heldKind then
		if open and GlassRules.isEmpty(target) then
			intent.hint = if TableShare.canUse(player, target)
				then Config.Notices.PourFirst
				else Config.Notices.SitToShare
		elseif GlassRules.canTake(player, target, staff) then
			intent.hint = if finished then "Pick up to refill" else "Pick up"
			intent.action, intent.argument = "Take", target
		else
			intent.hint = if target:GetAttribute("State") == PREPARING
				then Config.Notices.NotYours
				elseif open then Config.Notices.SitToShare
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
		intent.hint = Config.Notices.SitToShare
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
		intent.hint = "Pick up"
		intent.action, intent.argument = "Take", target
	end
	return intent
end

local function obstacles(): { Instance }
	local list = items:GetChildren()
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
				hint = if clear then "Set down" else Config.Notices.NoRoom,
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
				else "Set down",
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
			label = if (held:GetAttribute("Pressure") or 0) > 0 then "Shake more" else "Shake",
			action = "Shake",
			hold = true,
		}
	elseif held and held:GetAttribute("Kind") == SHAKER then
		if #contents(held) == 0 then
			return nil
		end
		return { label = if held:GetAttribute("Shaken") then "Shake again" else "Shake", action = "Shake", hold = true }
	elseif held and held:GetAttribute("State") == TAKEN then
		return if canDrink(held) then { label = "Sip, hold to chug", action = "Sip" } else nil
	elseif held and canServe(held) then
		if spot and clear then
			return {
				label = "Serve here",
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
	if canDrink((scan())) then
		press = { at = os.clock(), intent = intent }
	elseif intent then
		perform(intent)
	end
end

local function stepPress(held: Instance?)
	if press and not busy and canDrink(held) and os.clock() - press.at >= Drinking.Chug.holdSeconds then
		press = nil
		perform({ action = "Chug", hold = true })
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

local function ounces(amount: number): string
	return (string.gsub(string.format("%.1f", amount), "%.0$", ""))
end

local function rowAt(index: number)
	local row = rows[index]
	if not row then
		row = rowTemplate:Clone()
		row.LayoutOrder = index
		row.Parent = mixCard.Rows
		rows[index] = row
	end
	return row
end

local function clock(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function drawEffect(glass: Instance, layers: { Drinks.Layer })
	local kind = glass:GetAttribute("Kind")
	local name, perfect = glass:GetAttribute("Drink"), glass:GetAttribute("Perfect") == true
	local ordered = glass:GetAttribute("Ordered") == true
	local result = if kind ~= SHAKER and #layers > 0 then DrinkEffects.of(kind, name, perfect, ordered, layers) else nil
	mixCard.Effect.Visible = result ~= nil
	mixCard.Bonus.Visible = result ~= nil
	if not result then
		return
	end
	local effect = Drinking.Effects[result.effect]
	local bonus = { clock(result.seconds) }
	if perfect then
		table.insert(bonus, "perfect")
	elseif DrinkEffects.recipe(name) then
		table.insert(bonus, "longer if made perfectly")
	end
	if ordered then
		table.insert(bonus, "ordered")
	end
	if name == DrinkEffects.special() then
		table.insert(bonus, "tonight's special")
	end
	mixCard.Effect.Text = `{effect.name}: {string.lower(effect.blurb)}`
	mixCard.Effect.TextColor3 = effect.color
	mixCard.Bonus.Text = table.concat(bonus, ", ")
end

local function drawMix(glass: Instance?)
	mixCard.Visible = glass ~= nil
	if not glass then
		return
	end
	local layers = contents(glass)
	local amounts = Drinks.amounts(layers)
	local info = Config.Glasses[glass:GetAttribute("Kind")]
	mixCard.Title.Text = glass:GetAttribute("Drink")
	mixCard.Fill.Text = `{ounces(Drinks.total(layers))} / {info.capacity} oz`
	drawEffect(glass, layers)
	local order, wanted = {}, {}
	if pinned and isMine(glass) then
		for _, part in pinned.parts do
			wanted[part[1]] = part[2]
			table.insert(order, part[1])
		end
	end
	for _, layer in layers do
		if not table.find(order, layer.ingredient) then
			table.insert(order, layer.ingredient)
		end
	end
	for index, ingredient in order do
		local row = rowAt(index)
		local amount = amounts[ingredient] or 0
		row.Visible = true
		row.Swatch.BackgroundColor3 = Config.Ingredients[ingredient].color
		row.Label.Text = Config.Ingredients[ingredient].short
		row.Label.TextColor3 = if amount > 0 then ROW_WHITE else ROW_MUTED
		row.Amount.Text = if wanted[ingredient]
			then `{ounces(amount)} / {ounces(wanted[ingredient])}`
			else ounces(amount)
	end
	for index = #order + 1, #rows do
		rows[index].Visible = false
	end
end

local function finishing(recipe): string
	local parts = {}
	if recipe.shaken then
		table.insert(parts, "shaken")
	end
	for _, extra in recipe.extras do
		table.insert(parts, string.lower(Config.Extras[extra].name))
	end
	return table.concat(parts, ", ")
end

local function drawPins()
	local chosen = if staffNow then pinned and pinned.name else player:GetAttribute("Order")
	for _, row in recipeCard.List:GetChildren() do
		if row:IsA("GuiButton") then
			row.BackgroundColor3 = if chosen == row.Name then PINNED else UNPINNED
		end
	end
end

for index, recipe in Config.Recipes do
	local row = recipeTemplate:Clone()
	local parts = {}
	for _, part in recipe.parts do
		table.insert(parts, `{ounces(part[2])} {Config.Ingredients[part[1]].short}`)
	end
	local finish = finishing(recipe)
	row.Visible = true
	row.Name = recipe.name
	row.LayoutOrder = index
	row.Title.Text = recipe.name
	row.Glass.Text = Config.Glasses[recipe.glass].name
	row.Detail.Text = table.concat(parts, ", ") .. (if finish ~= "" then `\n{finish}` else "")
	local effect = Drinking.Effects[recipe.effect]
	row.Effect.Text = `{effect.name}: {string.lower(effect.blurb)}`
	row.Effect.TextColor3 = effect.color
	row.Effect.Visible = Drinking.EffectsEnabled
	row.Special.Visible = false
	row.Activated:Connect(function()
		if staffNow then
			pinned = if pinned == recipe then nil else recipe
			drawPins()
		else
			send("Order", recipe.name)
		end
	end)
	row.Parent = recipeCard.List
end

player:GetAttributeChangedSignal("Order"):Connect(drawPins)

local function drawSpecial()
	local special = DrinkEffects.special()
	if special == specialShown then
		return
	end
	specialShown = special
	for index, recipe in Config.Recipes do
		local row = recipeCard.List[recipe.name]
		local isSpecial = recipe.name == special
		row.LayoutOrder = if isSpecial then 0 else index
		row.Special.Visible = isSpecial
	end
end

local function orderRow(index: number)
	local row = orderRows[index]
	if not row then
		row = orderTemplate:Clone()
		row.LayoutOrder = index
		row.Activated:Connect(function()
			pinned = DrinkEffects.recipe(row.Drink.Text)
			drawPins()
		end)
		row.Parent = orderCard.List
		orderRows[index] = row
	end
	return row
end

local function drawOrders(staff: boolean)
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
		row.Who.Text = customer.DisplayName
		row.BackgroundColor3 = if pinned and pinned.name == name then PINNED else UNPINNED
	end
	for index = shown + 1, #orderRows do
		orderRows[index].Visible = false
	end
end

local function customerFor(name: string): Player?
	local first, since = nil, math.huge
	for _, customer in Players:GetPlayers() do
		local at = customer:GetAttribute("OrderedAt") or 0
		if customer:GetAttribute("Order") == name and at < since then
			first, since = customer, at
		end
	end
	return first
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
	servePrompt.Words.Title.Text = if ready then secondary.label else "Serve as it is"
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
		return "Put away"
	elseif held and not held:GetAttribute("Kind") then
		return "Put back"
	end
	return if canDrink(held) then "Put away" else "Throw out"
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

local function clear()
	current, secondary = nil, nil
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
end

local function updatePointer()
	local kind = inputKind()
	if kind == "Mouse" then
		pointer = UserInputService:GetMouseLocation()
	elseif kind == "Gamepad" then
		pointer = Workspace.CurrentCamera.ViewportSize / 2
	end
end

local function step()
	local root = rootPart()
	if not root or (BarAreas.distance(staffArea, root.Position) > ACTIVE_RANGE and #items:GetChildren() == 0) then
		clear()
		return
	end
	updatePointer()
	local held, resting = scan()
	stepPress(held)
	local intent, spot, clearSpot = findIntent(root, held, resting)
	if not busy then
		current = intent
		secondary = findSecondary(root, held, intent, spot, clearSpot)
	end
	local staff = isStaff(root)
	local glow = if intent and intent.action then intent.model else nil
	highlight.Adornee = glow
	highlight.Enabled = glow ~= nil
	showGhost(held, if inputKind() == "Touch" then nil else spot, clearSpot)
	drawTip(intent)

	if staff ~= staffNow then
		staffNow = staff
		drawPins()
	end
	if not staff then
		guide:hide()
	elseif guide:step(pinned, root.Position, held, fillingGlass(held), glow) then
		pinned = nil
		drawPins()
	end
	drawSpecial()
	drawOrders(BarAreas.isBehindBar(player, staffArea, root.Position))
	local atBar = staff or DrinkEffects.atBar(staffArea, root.Position)
	local open = atBar and recipeCard:GetAttribute("Open") == true
	local active = staff or held ~= nil
	actions.Visible = active or atBar or secondary ~= nil
	actions.Position = if hotbarShown()
		then UDim2.new(actionsHome.X, UDim.new(actionsHome.Y.Scale, -Config.HotbarClearance))
		else actionsHome
	local serving = secondary ~= nil and secondary.at ~= nil
	setButton(actions.Action, secondary ~= nil and not serving, if secondary then secondary.label else nil)
	setButton(actions.PutAway, canPutBack(held), putAwayLabel(held))
	drawServe()
	setButton(actions.Recipes, atBar, if staff then "Recipes" else "Order a drink")
	side.Visible = active or open or (intent ~= nil and intent.glass ~= nil)
	recipeCard.Visible = open
	recipeCard.Title.Text = if staff then "Recipes" else "Order a drink"
	local inProgress = glassInProgress(root, held)
	local shownGlass = if busy and inProgress
		then inProgress
		elseif intent and intent.glass then intent.glass
		elseif held and held:GetAttribute("Kind") then held
		else inProgress
	drawMix(shownGlass)
	reticle.Visible = active and inputKind() == "Gamepad"
end

local function pressUse()
	beginPress(current)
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
		step()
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
	if secondary and not UserInputService:GetFocusedTextBox() then
		beginPress(secondary)
	end
end)
controls.Action.Released:Connect(stopHolding)
controls:WaitForChild("PutAway").Pressed:Connect(function()
	if actions.PutAway.Visible and not UserInputService:GetFocusedTextBox() then
		send("PutAway")
	end
end)
controls:WaitForChild("Recipes").Pressed:Connect(function()
	if actions.Recipes.Visible and not UserInputService:GetFocusedTextBox() then
		recipeCard:SetAttribute("Open", recipeCard:GetAttribute("Open") ~= true)
	end
end)

noticeRemote.OnClientEvent:Connect(function(notice: string)
	noticeText = Config.Notices[notice]
	noticeUntil = os.clock() + Config.NoticeSeconds
end)

RunService:BindToRenderStep("BarHud", Enum.RenderPriority.Last.Value, step)
