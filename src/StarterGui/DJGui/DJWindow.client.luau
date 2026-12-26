local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).Window
local WindowFrame = require(script.Parent:WaitForChild("WindowFrame"))

local SIMPLE_ATTRIBUTE = "Simple"

local gui = script.Parent
local tabs = gui:WaitForChild("Tabs")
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

local function placeDefault(): boolean
	local main = music()
	main:refit()
	lights:refit()
	local screen = Headset.room(gui)
	local mainSize, lightsSize = main:shownSize(), lights:shownSize()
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
		if not placeDefault() then
			lights:shrink(true)
		end
		raise(main)
	end
end

for _, entry in { decks, simple, lights } do
	entry.tab.Activated:Connect(function()
		raise(entry)
	end)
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
	end
end)
gui:GetPropertyChangedSignal("Enabled"):Connect(open)
open()
