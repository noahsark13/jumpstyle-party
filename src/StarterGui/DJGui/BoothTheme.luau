--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClubAccent = require(ReplicatedStorage:WaitForChild("Lighting"):WaitForChild("ClubAccent"))

local BoothTheme = {}

BoothTheme.Colors = {
	Ink = Color3.fromRGB(13, 13, 16),
	Button = Color3.fromRGB(38, 38, 44),
	ButtonText = Color3.fromRGB(200, 200, 208),
	Caption = Color3.fromRGB(140, 140, 150),
	Selected = Color3.fromRGB(62, 62, 71),
	White = Color3.fromRGB(245, 245, 247),
	Muted = Color3.fromRGB(130, 130, 140),
	Faint = Color3.fromRGB(84, 84, 94),
	Wave = Color3.fromRGB(96, 96, 106),
	Danger = Color3.fromRGB(150, 45, 45),
	Warning = Color3.fromRGB(255, 200, 80),
	WarningDim = Color3.fromRGB(70, 60, 20),
}

local Colors = BoothTheme.Colors
local accented: { [Instance]: { [string]: boolean } } = {}
local toggled: { [Instance]: boolean } = {}

local function forget(instance: Instance)
	accented[instance] = nil
	toggled[instance] = nil
end

local function setColor(instance: Instance, property: string, color: Color3)
	(instance :: any)[property] = color
end

function BoothTheme.accent(instance: Instance, property: string)
	local properties = accented[instance]
	if not properties then
		properties = {}
		accented[instance] = properties
		instance.Destroying:Once(function()
			forget(instance)
		end)
	end
	properties[property] = true
	setColor(instance, property, ClubAccent.get())
end

function BoothTheme.plain(instance: Instance, property: string, color: Color3)
	local properties = accented[instance]
	if properties then
		properties[property] = nil
	end
	setColor(instance, property, color)
end

function BoothTheme.toggle(button: GuiObject, active: boolean)
	if toggled[button] == active then
		return
	end
	if active then
		BoothTheme.accent(button, "BackgroundColor3")
	else
		BoothTheme.plain(button, "BackgroundColor3", Colors.Button)
	end
	toggled[button] = active
	setColor(button:FindFirstChild("Title") or button, "TextColor3", if active then Colors.Ink else Colors.ButtonText)
	local caption = button:FindFirstChild("Caption")
	if caption then
		setColor(caption, "TextColor3", if active then Colors.Ink else Colors.Caption)
	end
end

function BoothTheme.select(button: GuiObject, active: boolean)
	setColor(button, "BackgroundColor3", if active then Colors.Selected else Colors.Button)
	setColor(button, "TextColor3", if active then Colors.White else Colors.Muted)
end

ClubAccent.listen(function(color)
	for instance, properties in accented do
		for property in properties do
			setColor(instance, property, color)
		end
	end
end)

return BoothTheme
