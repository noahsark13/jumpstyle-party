local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Hotbar"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local HotbarPicture = require(script.Parent.HotbarPicture)
local HotbarSlots = require(script.Parent.HotbarSlots)
local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))

type Slot = { button: TextButton, drawn: Tool?, hasPicture: boolean }
type Press = { slot: number, input: InputObject, from: Vector2, dragging: boolean }

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("Hotbar")
local bar = gui:WaitForChild("Bar")
local more = bar:WaitForChild("More")
local bag = gui:WaitForChild("Bag")
local bagList = bag:WaitForChild("List")
local search = bag:WaitForChild("Search")
local tip = gui:WaitForChild("Tip")
local ghost = gui:WaitForChild("Ghost")
local template = gui:WaitForChild("Templates"):WaitForChild("Slot")
local controls = gui:WaitForChild("HotbarControls")

local views: { [number]: Slot } = {}
local shown = Config.MostSlots
local loaded = false
local bagOpen = false
local press: Press? = nil
local hovered: number? = nil
local queued = false

local function pointOf(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y)
end

local function heldTool(): Tool?
	local character = player.Character
	return if character then character:FindFirstChildOfClass("Tool") else nil
end

local function carried(): { Tool }
	local list = {}
	for _, holder in { player:FindFirstChildOfClass("Backpack") :: Instance?, player.Character } do
		for _, child in holder:GetChildren() do
			if child:IsA("Tool") then
				table.insert(list, child)
			end
		end
	end
	return list
end

local function isShown(): boolean
	return loaded
		and not Headset.on()
		and not player:GetAttribute("GameView")
		and not player:GetAttribute("BoothView")
		and not player:GetAttribute("HudHidden")
end

local function use(tool: Tool?)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or not tool then
		return
	elseif tool.Parent == player.Character then
		humanoid:UnequipTools()
	else
		humanoid:EquipTool(tool)
	end
end

local function slotUnder(point: Vector2): number?
	for slot, view in views do
		local button = view.button
		local corner = button.AbsolutePosition
		local far = corner + button.AbsoluteSize
		if
			button.Visible
			and (button.Parent == bar or bag.Visible)
			and point.X >= corner.X
			and point.Y >= corner.Y
			and point.X <= far.X
			and point.Y <= far.Y
		then
			return slot
		end
	end
	return nil
end

local function isOver(frame: GuiObject, point: Vector2): boolean
	local corner = frame.AbsolutePosition
	local far = corner + frame.AbsoluteSize
	return frame.Visible and point.X >= corner.X and point.Y >= corner.Y and point.X <= far.X and point.Y <= far.Y
end

local function viewOf(slot: number): Slot
	local view = views[slot]
	if view then
		return view
	end
	local button = template:Clone()
	button.Name = `Slot{slot}`
	button.LayoutOrder = slot
	button.Visible = false
	button.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			if not press and HotbarSlots.at(slot) then
				press = { slot = slot, input = input, from = pointOf(input), dragging = false }
			end
		elseif kind == Enum.UserInputType.MouseMovement then
			hovered = slot
		end
	end)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement and hovered == slot then
			hovered = nil
		end
	end)
	local made: Slot = { button = button, drawn = nil, hasPicture = false }
	views[slot] = made
	return made
end

local function matches(tool: Tool): boolean
	return string.find(string.lower(tool.Name), string.lower(search.Text), 1, true) ~= nil
end

local function drawSlot(slot: number, isVisible: boolean)
	local view = viewOf(slot)
	local button = view.button
	local tool = HotbarSlots.at(slot)
	local parent = if slot <= shown then bar else bagList
	if button.Parent ~= parent then
		button.Parent = parent
	end
	button.Visible = isVisible
	if view.drawn ~= tool then
		view.drawn = tool
		button.View:ClearAllChildren()
		view.hasPicture = tool ~= nil and HotbarPicture.draw(tool, button.View)
	end
	local isHeld = tool ~= nil and tool == heldTool()
	local isDragged = press ~= nil and press.dragging and press.slot == slot
	button.Fill.BackgroundTransparency = if tool then Config.FullFill else Config.EmptyFill
	button.Ring.Enabled = isHeld
	button.View.Visible = view.hasPicture and not isDragged
	button.Title.Visible = tool ~= nil and not view.hasPicture and not isDragged
	button.Title.Text = if tool then tool.Name else ""
	button.Number.Visible = slot <= Config.MostSlots
		and UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	button.Number.Text = tostring(slot % Config.MostSlots)
end

local function draw()
	local filled = HotbarSlots.filled()
	local last = math.max(shown, filled[#filled] or 0)
	local showsAll = bagOpen or (press ~= nil and press.dragging)
	for slot = 1, last do
		local tool = HotbarSlots.at(slot)
		local hasTool = tool ~= nil and (slot <= shown or matches(tool))
		if tool or views[slot] or slot <= shown then
			drawSlot(slot, hasTool or (showsAll and slot <= shown))
		end
	end
	for slot, view in views do
		if slot > last then
			drawSlot(slot, false)
			view.button.Visible = false
		end
	end
	more.Visible = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	bag.Visible = bagOpen
	gui:SetAttribute("Open", bagOpen)
	local room = gui.AbsoluteSize.Y - Config.BagTopRoom - Config.BagHeader - Config.BagEdge
	local rows = math.clamp(math.floor(room / Config.SlotPitch), 1, Config.BagRows)
	bag.Size = UDim2.fromOffset(
		shown * Config.SlotPitch + Config.BagEdge,
		rows * Config.SlotPitch + Config.BagHeader + Config.BagEdge
	)
end

local function measure()
	local room = gui.AbsoluteSize.X - Config.SideRoom
	shown = math.clamp(math.floor(room / Config.SlotPitch), Config.LeastSlots, Config.MostSlots)
end

local function refresh()
	if queued or not loaded then
		return
	end
	queued = true
	task.defer(function()
		queued = false
		HotbarSlots.sync(carried(), shown)
		draw()
	end)
end

local function startDrag(current: Press)
	current.dragging = true
	ghost.View:ClearAllChildren()
	local tool = HotbarSlots.at(current.slot) :: Tool
	local hasPicture = HotbarPicture.draw(tool, ghost.View)
	ghost.Title.Visible = not hasPicture
	ghost.Title.Text = tool.Name
	ghost.Visible = true
	draw()
end

local function endPress(point: Vector2?)
	local current = press
	press = nil
	ghost.Visible = false
	if not current then
		return
	elseif point and not current.dragging then
		use(HotbarSlots.at(current.slot))
	elseif point then
		local target = slotUnder(point)
		if not target and isOver(bag, point) and current.slot <= shown then
			target = HotbarSlots.freeFrom(shown + 1)
		end
		if target then
			HotbarSlots.move(current.slot, target)
		end
	end
	draw()
end

local function cycle(step: number)
	local filled = HotbarSlots.filled()
	local held = heldTool()
	local at = if held then table.find(filled, HotbarSlots.slotOf(held) or 0) or 0 else 0
	local nextAt = (at + step) % (#filled + 1)
	use(if nextAt == 0 then held else HotbarSlots.at(filled[nextAt]))
end

local function canPress(): boolean
	return bar.Visible and not UserInputService:GetFocusedTextBox()
end

local function onPressed(name: string, callback: () -> ())
	controls:WaitForChild(name).Pressed:Connect(function()
		if canPress() then
			callback()
		end
	end)
end

local function toggleBag()
	bagOpen = not bagOpen
	search:ReleaseFocus()
	search.Text = ""
	draw()
end

local function watch(holder: Instance)
	holder.ChildAdded:Connect(refresh)
	holder.ChildRemoved:Connect(refresh)
	refresh()
end

for slot = 1, Config.MostSlots do
	onPressed(`Slot{slot}`, function()
		use(HotbarSlots.at(slot))
	end)
end
for name, step in { Next = 1, Back = -1 } do
	onPressed(name, function()
		if not player:GetAttribute("CameraUp") then
			cycle(step)
		end
	end)
end
MenuKit.closeForOthers(gui, function()
	bagOpen = false
	draw()
end)
local function pressBag()
	if (canPress() or search:IsFocused()) and not MenuKit.isAnyOpen() then
		toggleBag()
	end
end
controls:WaitForChild("More").Pressed:Connect(pressBag)
UserInputService.InputBegan:Connect(function(input)
	if input.KeyCode == Config.BagKey then
		pressBag()
	end
end)
search:GetPropertyChangedSignal("Text"):Connect(draw)
more.Activated:Connect(toggleBag)

UserInputService.InputChanged:Connect(function(input)
	local current = press
	if not current then
		return
	elseif input ~= current.input and input.UserInputType ~= Enum.UserInputType.MouseMovement then
		return
	end
	local point = pointOf(input)
	if
		not current.dragging
		and (point - current.from).Magnitude >= Config.DragStart
		and HotbarSlots.at(current.slot)
	then
		startDrag(current)
	end
	if current.dragging then
		local at = point - gui.AbsolutePosition
		ghost.Position = UDim2.fromOffset(at.X, at.Y)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	local current = press
	local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1
	if current and (input == current.input or (isMouse and current.input.UserInputType == input.UserInputType)) then
		endPress(pointOf(input))
	end
end)
UserInputService.WindowFocusReleased:Connect(function()
	endPress(nil)
end)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	measure()
	refresh()
end)
player.ChildAdded:Connect(function(child)
	if child:IsA("Backpack") then
		watch(child)
	end
end)
player.CharacterAdded:Connect(watch)

RunService.PreRender:Connect(function()
	local visible = isShown()
	if bar.Visible ~= visible then
		bar.Visible = visible
		if not visible then
			bagOpen = false
			endPress(nil)
		end
		draw()
	end
	local tool = if visible and hovered and not press then HotbarSlots.at(hovered) else nil
	local view = if hovered then views[hovered] else nil
	tip.Visible = tool ~= nil and view ~= nil and view.button.Visible
	if tool and view and tip.Visible then
		local button = view.button
		local at = button.AbsolutePosition - gui.AbsolutePosition
		tip.Position = UDim2.fromOffset(at.X + button.AbsoluteSize.X / 2, at.Y - 8)
		tip.Title.Text = tool.Name
		tip.Hint.Text = tool.ToolTip
		tip.Hint.Visible = tool.ToolTip ~= ""
	end
end)

measure()
HotbarSlots.whenLoaded(function()
	HotbarSlots.load()
	loaded = true
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		watch(backpack)
	end
	if player.Character then
		watch(player.Character)
	end
	refresh()
end)
