local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BottleService = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("BottleService"))
local Arrival = BottleService.Arrival
local Bubbly = BottleService.Champagne
local ArmReach = require(script.Parent:WaitForChild("ArmReach"))
local Champagne = require(script.Parent:WaitForChild("Champagne"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending"))
local DanceSpotter = require(script.Parent.Parent:WaitForChild("Dancing"):WaitForChild("DanceSpotter"))
local Drinking = require(ReplicatedStorage.Config:WaitForChild("Drinking"))
local GlassRules = require(ReplicatedStorage:WaitForChild("Bar"):WaitForChild("GlassRules"))
local GlassShapes = require(ReplicatedStorage:WaitForChild("Bar"):WaitForChild("GlassShapes"))
local GlassView = require(script.Parent:WaitForChild("GlassView"))
local HoldArm = require(script.Parent:WaitForChild("HoldArm"))
local InHand = require(script.Parent:WaitForChild("InHand"))
local ItemPoses = require(script.Parent:WaitForChild("ItemPoses"))
local PourStream = require(script.Parent:WaitForChild("PourStream"))
local SipArm = require(script.Parent:WaitForChild("SipArm"))
local StepUp = require(script.Parent:WaitForChild("StepUp"))

local POUR_READY = 0.35

local stations = Workspace:WaitForChild("Club"):WaitForChild("Bar"):WaitForChild("Stations")
local itemFolder = Workspace:WaitForChild("BarItems")

local items = {}
local taps = {}
local random = Random.new()

local function makeSound(parent: Instance, name: string): Sound
	local info = Config.Sounds[name]
	local sound = Instance.new("Sound")
	sound.SoundId = info.ids[random:NextInteger(1, #info.ids)]
	sound.Volume = info.volume
	sound.PlaybackSpeed = info.speed or 1
	sound.Looped = info.looped == true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMaxDistance = Config.HearDistance
	sound.RollOffMinDistance = Config.FullVolumeDistance
	sound.Parent = parent
	return sound
end

local function playOnce(item, name: string)
	local part = item.model.PrimaryPart
	if part then
		local sound = makeSound(part, name)
		sound.PlayOnRemove = false
		sound.Ended:Once(function()
			sound:Destroy()
		end)
		sound:Play()
	end
end

local function setLoop(owner, part: BasePart?, name: string, playing: boolean)
	local sound = owner.loops[name]
	if playing and not sound and part then
		sound = makeSound(part, name)
		owner.loops[name] = sound
		sound:Play()
	elseif not playing and sound then
		owner.loops[name] = nil
		sound:Destroy()
	end
end

local function characterOf(userId: number): (Model?, BasePart?)
	local player = userId ~= 0 and Players:GetPlayerByUserId(userId)
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return character, root
end

local function poseOf(item, character: Model, root: BasePart, dancing: boolean): (CFrame, boolean, BasePart?, boolean)
	local now = os.clock()
	local glass = item.target.Value
	if glass then
		local target = items[glass]
		if target then
			local rim = GlassShapes[target.kind].Rim
			local tip = (target.current * CFrame.new(0, rim.height + Config.Poses.pourLift, 0)).Position
			if item.spout then
				return ItemPoses.pourSpout(root, tip, item.spout), true
			end
			return ItemPoses.pour(root, tip, item.height, item.lip), true, nil, false
		end
	end
	local bottlePose = Champagne.pose(item.model, root, now, dancing)
	if bottlePose then
		return bottlePose, false, nil, true
	elseif item.model:GetAttribute("Shaking") then
		return ItemPoses.shake(root, now, item.height), false
	elseif item.chugFrom or now < item.sipUntil then
		local head = character:FindFirstChild("Head")
		if head then
			return ItemPoses.drink(root, head, item.tilt, item.height, item.lip), false
		end
	end
	local hand = nil
	if not dancing then
		hand = HoldArm.carry(character)
	elseif HoldArm.canHold(character) then
		hand = HoldArm.palm(character, 0)
	end
	if hand then
		local grip = item.grip
		return HoldArm.pose(character, root, item.height * grip.height, item.radius * grip.depth), false, hand
	end
	return ItemPoses.hold(root), false
end

local function liquidOf(item, target): PourStream.Liquid
	local ingredient = item.model:GetAttribute("Ingredient")
	if ingredient then
		return Config.Ingredients[ingredient]
	end
	local top = target.view.slices[1]
	local sparkling = top ~= nil and top.Material == Enum.Material.Neon
	return {
		color = if sparkling then target.view.color elseif top then top.Color else Config.Foam.color,
		sparkling = sparkling,
	}
end

local function drawPour(item, pouring: boolean, goal: CFrame)
	local target = pouring and items[item.target.Value]
	local flowing = target
		and target.model:GetAttribute("Filling") ~= nil
		and (item.current.Position - goal.Position).Magnitude < POUR_READY
	if flowing then
		local rim = GlassShapes[target.kind].Rim
		local from = (target.current * CFrame.new(0, rim.height + Config.Poses.pourLift, 0)).Position
		PourStream.flow(item, from, target.view:surfacePosition(), liquidOf(item, target), Config.Stream.width)
	end
	setLoop(item, item.model.PrimaryPart, "Pour", flowing == true)
end

local function grab(item, character: Model, side: string, grip)
	local at = item.current:PointToWorldSpace(Vector3.yAxis * item.height * grip.height)
	ArmReach.to(character, side, at, item.radius * grip.depth)
end

local function gripOf(item, bottlePose: boolean)
	if bottlePose then
		return Bubbly.Grips.base
	end
	return if item.model:GetAttribute("Shaking") then Config.Grip.shakeBase else item.grip
end

local function reach(
	item,
	character: Model,
	root: BasePart,
	goal: CFrame,
	bottlePose: boolean,
	dancing: boolean,
	alpha: number
)
	local grip = gripOf(item, bottlePose)
	local drinking = item.chugFrom ~= nil or os.clock() < item.sipUntil
	item.aim = InHand.aim(item.aim, root.CFrame, item.current, goal, alpha)
	local aim = root.CFrame * item.aim
	local point = Vector3.yAxis * item.height * grip.height
	local depth = item.radius * grip.depth
	ArmReach.to(character, "Right", aim * point, depth)
	return InHand.follow(character, item.offset, aim, {
		point = point,
		depth = depth,
		stretches = item.target.Value ~= nil or not (drinking or dancing),
	}, alpha)
end

local function sipHead(item, character: Model, bottlePose: boolean): BasePart?
	local drinking = item.chugFrom ~= nil or os.clock() < item.sipUntil
	if not drinking or bottlePose or item.target.Value or item.model:GetAttribute("Shaking") then
		return nil
	end
	return if SipArm.canRaise(character) then character:FindFirstChild("Head") else nil
end

local function sipDancing(item, character: Model, root: BasePart, head: BasePart, alpha: number)
	local pose = ItemPoses.drinkFromHead(root, item.tilt, item.height, item.lip)
	local grip = {
		point = Vector3.yAxis * item.height * item.grip.height,
		depth = item.radius * item.grip.depth,
		stretches = false,
	}
	item.aim = nil
	item.offset, item.sipAim = InHand.sip(character, head, item.sipAim, item.offset, pose, grip, alpha)
end

local function stepChug(item)
	if not item.chugFrom then
		return
	end
	local now = os.clock()
	local left = if item.chugFrom > 0 then item.view.fill / item.chugFrom else 0
	local Chug = Drinking.Chug
	item.tilt = Chug.endTilt + (Chug.startTilt - Chug.endTilt) * math.clamp(left, 0, 1)
	if now >= item.gulpAt then
		item.gulpAt = now + Chug.gulpSeconds
		playOnce(item, "Sip")
	end
end

local function moveItem(item, dt: number)
	local character, root = characterOf(item.holder)
	local goal, pouring, hand, bottlePose = item.home, false, nil, false
	local dancing = if character then DanceSpotter.isDancing(character) else false
	stepChug(item)
	if character and root then
		goal, pouring, hand, bottlePose = poseOf(item, character, root, dancing)
	end
	local posed = character and root and not hand and HoldArm.canHold(character)
	local frame = hand or if posed then HoldArm.palm(character, 0) else root
	if item.frame ~= frame then
		item.frame = frame
		item.offset = if frame then frame.CFrame:ToObjectSpace(item.current) else item.current
	end
	local base = if frame then frame.CFrame else CFrame.identity
	local wanted = base:ToObjectSpace(goal)
	if item.drawn and root then
		item.drawn = false
		item.offset = wanted
	end
	local alpha = 1 - math.exp(-dt * if bottlePose then Bubbly.Poses.follow else Config.Poses.follow)
	local sipping = if posed and dancing then sipHead(item, character, bottlePose == true) else nil
	if not sipping then
		item.sipAim = nil
	end
	if sipping then
		sipDancing(item, character, root, sipping, alpha)
	elseif posed then
		item.offset = reach(item, character, root, goal, bottlePose == true, dancing, alpha)
	elseif character and hand then
		item.aim = nil
		item.offset = InHand.follow(character, item.offset, goal, {
			point = Vector3.yAxis * item.height * item.grip.height,
			depth = item.radius * item.grip.depth,
			stretches = false,
		}, alpha)
	else
		item.aim = nil
		item.offset = item.offset:Lerp(wanted, alpha)
	end
	if not root and (item.offset.Position - wanted.Position).Magnitude < Config.Poses.settle then
		item.offset = wanted
		item.moving = false
	end
	item.current = base * item.offset
	item.model:PivotTo(item.current)
	if character and root and not hand and not dancing then
		if bottlePose then
			grab(item, character, "Left", Bubbly.Grips.neck)
		elseif item.model:GetAttribute("Shaking") then
			grab(item, character, "Left", Config.Grip.shakeTop)
		end
	end
	if pouring and item.holder == Players.LocalPlayer.UserId then
		StepUp.toward(items[item.target.Value].home.Position)
	end
	if item.target then
		drawPour(item, pouring, goal)
	end
	setLoop(item, item.model.PrimaryPart, "Shake", item.kind ~= nil and item.model:GetAttribute("Shaking") == true)
end

local function forget(model: Instance)
	local item = items[model]
	items[model] = nil
	if not item then
		return
	end
	for _, connection in item.connections do
		connection:Disconnect()
	end
	for _, sound in item.loops do
		sound:Destroy()
	end
	if item.view then
		item.view:destroy()
	end
	Champagne.remove(model)
end

local function addItem(model: Model)
	local target = model:WaitForChild("Target")
	if items[model] then
		return
	end
	local kind = model:GetAttribute("Kind")
	local home = model:GetAttribute("Home")
	local size = model:GetExtentsSize()
	local spout = model:FindFirstChild("Spout", true)
	local item = {
		model = model,
		kind = kind,
		home = home,
		current = home,
		offset = home,
		holder = model:GetAttribute("Holder") or 0,
		height = if kind then GlassShapes[kind].Rim.height else model:GetAttribute("Height"),
		radius = if kind then GlassShapes[kind].Rim.radius else math.min(size.X, size.Z) / 2,
		grip = if kind and Config.Glasses[kind].stem then Config.Grip.stem else Config.Grip.body,
		lip = if kind then GlassShapes[kind].Rim.radius else 0,
		spout = spout and model:GetPivot():PointToObjectSpace(spout.WorldPosition),
		target = target,
		moving = true,
		drawn = model:GetAttribute("State") == GlassRules.TAKEN,
		sipUntil = 0,
		tilt = Config.Poses.sipTilt,
		gulpAt = 0,
		sips = model:GetAttribute("Sips") or 0,
		loops = {},
		connections = {},
	}
	items[model] = item
	local function onChanged(attribute: string, changed: () -> ())
		table.insert(item.connections, model:GetAttributeChangedSignal(attribute):Connect(changed))
	end
	if kind then
		item.view = GlassView.new(model)
	end
	Champagne.add(model)
	local arrivedAt = model:GetAttribute("ArrivedAt")
	if item.holder ~= 0 then
		playOnce(item, "Take")
	elseif arrivedAt and Workspace:GetServerTimeNow() - arrivedAt < Arrival.seconds then
		item.current = home + Vector3.yAxis * Arrival.lift
		item.offset = item.current
		playOnce(item, "Place")
	end
	onChanged("Home", function()
		item.home = model:GetAttribute("Home")
		item.moving = true
	end)
	onChanged("Holder", function()
		item.holder = model:GetAttribute("Holder") or 0
		item.moving = true
		playOnce(item, if item.holder == 0 then "Place" else "Take")
	end)
	onChanged("Sips", function()
		item.sipUntil = os.clock() + Config.Poses.sipSeconds
		item.tilt = Config.Poses.sipTilt
		playOnce(item, "Sip")
	end)
	onChanged("Chugging", function()
		if model:GetAttribute("Chugging") then
			item.chugFrom = item.view.fill
			item.gulpAt = os.clock() + Drinking.Chug.raiseSeconds
		else
			item.chugFrom = nil
			item.sipUntil = os.clock() + Drinking.Chug.lowerSeconds
		end
	end)
	onChanged("Ice", function()
		playOnce(item, "Ice")
	end)
end

local function addTap(tap: Model)
	local lever = tap:WaitForChild("Lever")
	local hit = tap:WaitForChild("Hit")
	taps[tap] = {
		tap = tap,
		lever = lever,
		hit = hit,
		mouth = hit:WaitForChild("Mouth"),
		stand = hit:WaitForChild("Stand"),
		handle = lever:WaitForChild("black"),
		target = tap:WaitForChild("Target"),
		rest = lever:GetPivot(),
		pull = 0,
		loops = {},
	}
end

local function stepTap(entry, dt: number)
	local puller = entry.tap:GetAttribute("Puller")
	local wanted = if puller ~= 0 then 1 else 0
	if wanted == 0 and entry.pull == 0 then
		return
	end
	entry.pull += (wanted - entry.pull) * (1 - math.exp(-dt * Config.Poses.pullFollow))
	if wanted == 0 and entry.pull < 0.002 then
		entry.pull = 0
	end
	entry.lever:PivotTo(entry.rest * CFrame.Angles(math.rad(Config.Poses.pullDegrees) * entry.pull, 0, 0))
	local character = characterOf(puller)
	if puller == Players.LocalPlayer.UserId then
		StepUp.toward(entry.stand.WorldPosition)
	end
	if character then
		ArmReach.to(
			character,
			"Right",
			entry.lever:GetPivot():PointToWorldSpace(Vector3.yAxis * entry.handle.Size.Y * Config.Grip.lever.height),
			Config.Grip.lever.depth
		)
	end
	local flowing = wanted == 1 and entry.pull > 1 - POUR_READY
	if flowing then
		local target = entry.target.Value and items[entry.target.Value]
		local landing = if target then target.view:surfacePosition() else entry.stand.WorldPosition
		local liquid = Config.Ingredients[entry.tap:GetAttribute("Ingredient")]
		PourStream.flow(entry, entry.mouth.WorldPosition, landing, liquid, Config.Stream.tapWidth)
	end
	setLoop(entry, entry.hit, "Pour", flowing)
end

local function watch(folder: Instance, add: (any) -> ())
	folder.ChildAdded:Connect(add)
	for _, child in folder:GetChildren() do
		task.spawn(add, child)
	end
end

watch(stations, function(station)
	watch(station:WaitForChild("Bottles"), addItem)
	watch(station:WaitForChild("Taps"), addTap)
end)
watch(itemFolder, addItem)
itemFolder.ChildRemoved:Connect(forget)

RunService:BindToRenderStep("BarItems", Enum.RenderPriority.Character.Value + 1, function(dt)
	for _, item in items do
		if item.moving then
			moveItem(item, dt)
		end
		if item.view then
			item.view:step(dt)
		end
	end
	for _, entry in taps do
		stepTap(entry, dt)
	end
	PourStream.step(dt)
	Champagne.step(dt)
	StepUp.step(dt)
	ArmReach.step(dt)
	HoldArm.step(dt)
end)
