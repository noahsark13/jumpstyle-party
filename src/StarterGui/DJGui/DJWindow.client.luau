local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).Window
local WindowFrame = require(script.Parent:WaitForChild("WindowFrame"))

local SIMPLE_ATTRIBUTE = "Simple"
local SECTION_GAP = 8

local player = Players.LocalPlayer
local gui = script.Parent
local tabs = gui:WaitForChild("Tabs")
local tabRow = tabs:WaitForChild("UIListLayout")
local root = gui:WaitForChild("Root")

local function deckRules(): { WindowFrame.Rule }
	local rules = {
		{ instance = root:WaitForChild("TrackBrowser"), grow = Vector2.one, move = Vector2.zero },
		{ instance = root:WaitForChild("CrossfaderPanel"), grow = Vector2.zero, move = Vector2.yAxis },
	}
	for _, name in { "Deck1", "Deck2" } do
		local deck = root:WaitForChild(name)
		local info = deck:WaitForChild("TrackInfo")
		for _, instance in { deck, info, info:WaitForChild("Waveform") } do
			table.insert(rules, { instance = instance, grow = Vector2.yAxis, move = Vector2.zero })
		end
		table.insert(rules, { instance = info:WaitForChild("Timestamp"), grow = Vector2.zero, move = Vector2.yAxis })
		local infoBottom = info.Position.Y.Offset + info.Size.Y.Offset
		for _, child in deck:GetChildren() do
			if child:IsA("GuiObject") and child ~= info and child.Position.Y.Offset >= infoBottom then
				table.insert(rules, { instance = child, grow = Vector2.zero, move = Vector2.yAxis })
			end
		end
	end
	return rules
end

local function window(name: string, rules: { WindowFrame.Rule })
	return WindowFrame.new(gui:WaitForChild(name), tabs:WaitForChild(name), rules)
end

local decks = window("Root", deckRules())
local simple = window("SimpleWindow", {})
local lights = window("LightsWindow", {})
local lightsPanel = gui.LightsWindow:WaitForChild("LightingPanel")
local lightGroups = lightsPanel:WaitForChild("Groups")
local lightsMiddle = lightsPanel:WaitForChild("Middle")
local bpmSync = lightsMiddle:WaitForChild("Movement"):WaitForChild("Toggles"):WaitForChild("ToggleBpmSync")
local fullLights = lights.minSize
local fullMiddle = lightsMiddle.Size
local simpleFrame = gui:WaitForChild("SimpleWindow")
local simpleSize = simple.minSize
local meter = gui.Parent:WaitForChild("BarHud"):WaitForChild("DrunkMeter")
local compactParts = {}
for _, part in
	{
		simpleFrame:WaitForChild("NowPlaying"),
		simpleFrame:WaitForChild("UpNext"),
		simpleFrame:WaitForChild("Sound"),
		simpleFrame:WaitForChild("TrackBrowser"),
		tabs,
	}
do
	compactParts[part] = { position = part.Position, size = part.Size }
end
local order = { lights, simple, decks }

local function raise(front)
	table.remove(order, table.find(order, front))
	table.insert(order, front)
	for index, entry in order do
		entry.frame.ZIndex = index
	end
end

local function music()
	return if gui:GetAttribute(SIMPLE_ATTRIBUTE) then simple else decks
end

local function fitLights()
	local isSimple = gui:GetAttribute(SIMPLE_ATTRIBUTE) == true
	local spare = if isSimple then lightGroups.Size.Y.Offset + SECTION_GAP else 0
	lightGroups.Visible = not isSimple
	bpmSync.Visible = not isSimple
	lightsMiddle.Size = fullMiddle + UDim2.fromOffset(0, spare)
	lights:setLeast(fullLights - Vector2.yAxis * spare)
end

local function isCompact(): boolean
	return Headset.room(gui).Y < Config.CompactBelowHeight
end

local function fitCompact()
	local compact = isCompact()
	for part, wide in compactParts do
		part.Position = if compact then part:GetAttribute("CompactPosition") else wide.position
		part.Size = if compact then part:GetAttribute("CompactSize") else wide.size
	end
	tabRow.HorizontalAlignment = if compact then Enum.HorizontalAlignment.Center else Enum.HorizontalAlignment.Left
	simple:setLeast(if compact then simpleFrame:GetAttribute("CompactSize") else simpleSize)
end

local function showBoothView()
	local covered = false
	for _, entry in { decks, simple, lights } do
		covered = covered or (entry.inUse and not entry.shrunk)
	end
	local filled = gui.Enabled and covered and isCompact()
	if filled == (player:GetAttribute("BoothView") == true) then
		return
	end
	player:SetAttribute("BoothView", if filled then true else nil)
	meter.Visible = not filled
	GuiService.TouchControlsEnabled = not filled
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, not filled)
end

local function placeDefault(): boolean
	fitCompact()
	local main = music()
	main:refit()
	lights:refit()
	local screen = Headset.room(gui)
	local mainSize, lightsSize = main:shownSize(), lights:shownSize()
	if isCompact() then
		for _, entry in { main, lights } do
			local size = entry:shownSize()
			entry:place(Vector2.new((screen.X - size.X) / 2, screen.Y - Config.Margin - size.Y))
		end
		return false
	end
	local bottom = math.max(mainSize.Y + Config.Margin, screen.Y - Config.ButtonSpace)
	local together = mainSize.X + Config.Margin + lightsSize.X
	local fits = together + Config.Margin * 2 <= screen.X
	local left = if fits then (screen.X - together) / 2 else (screen.X - mainSize.X) / 2
	if not main.userPlaced then
		main:place(Vector2.new(left, bottom - mainSize.Y))
	end
	if not lights.userPlaced then
		local lightsLeft = if fits then left + mainSize.X + Config.Margin else (screen.X - lightsSize.X) / 2
		lights:place(Vector2.new(lightsLeft, bottom - lightsSize.Y))
	end
	return fits
end

local function open()
	local main = music()
	for _, entry in { decks, simple, lights } do
		entry:setInUse(gui.Enabled and (entry == main or entry == lights))
	end
	if gui.Enabled then
		fitLights()
		if not placeDefault() then
			lights:shrink(true)
		end
		raise(main)
	end
	showBoothView()
end

for _, entry in { decks, simple, lights } do
	entry.tab.Activated:Connect(function()
		raise(entry)
		if isCompact() then
			for _, other in { decks, simple, lights } do
				if other ~= entry then
					other:shrink(true)
				end
			end
		end
	end)
	entry.tab:GetPropertyChangedSignal("Visible"):Connect(showBoothView)
end

UserInputService.InputBegan:Connect(function(input)
	if
		not gui.Enabled
		or (input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch)
	then
		return
	end
	for index = #order, 1, -1 do
		if order[index]:covers(input.Position) then
			raise(order[index])
			return
		end
	end
end)

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if gui.Enabled then
		placeDefault()
		if isCompact() and not order[#order].shrunk then
			for _, entry in { decks, simple, lights } do
				if entry ~= order[#order] then
					entry:shrink(true)
				end
			end
		end
		showBoothView()
	end
end)
gui:GetPropertyChangedSignal("Enabled"):Connect(open)
open()
