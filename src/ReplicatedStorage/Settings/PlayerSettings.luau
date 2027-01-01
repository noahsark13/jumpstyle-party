local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VRService = game:GetService("VRService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Settings"))

local Dances = require(ReplicatedStorage.Config:WaitForChild("Dances"))
local HotbarLayout = require(script.Parent:WaitForChild("HotbarLayout"))

local ATTRIBUTE_PREFIX = "Setting"

local PlayerSettings = {}

local items = {}
for _, item in Config.Items do
	items[item.key] = item
end

local function cleanDances(value: string): string
	local listed = {}
	for id in string.gmatch(value, "%d+") do
		listed[id] = true
	end
	local kept = {}
	for _, slot in Dances.Slots do
		local id = string.format("%d", slot.Id)
		if listed[id] then
			table.insert(kept, id)
		end
	end
	return table.concat(kept, ",")
end

function PlayerSettings.attribute(key: string): string
	return ATTRIBUTE_PREFIX .. key
end

function PlayerSettings.clean(key: any, value: any): any
	local item = if type(key) == "string" then items[key] else nil
	if not item or type(value) ~= type(item.default) or value ~= value then
		return nil
	end
	if item.kind == "dances" then
		return cleanDances(value)
	elseif item.kind == "hotbar" then
		return HotbarLayout.write(HotbarLayout.read(value))
	end
	return if item.kind == "slider" then math.clamp(value, 0, 1) else value
end

function PlayerSettings.get(key: string): any
	if VRService.VREnabled then
		if Config.VrOff[key] then
			return false
		end
		key = Config.VrKeys[key] or key
	end
	local value = Players.LocalPlayer:GetAttribute(PlayerSettings.attribute(key))
	return if value == nil then items[key].default else value
end

function PlayerSettings.set(key: string, value: any)
	Players.LocalPlayer:SetAttribute(PlayerSettings.attribute(key), value)
end

function PlayerSettings.isStill(): boolean
	return GuiService.ReducedMotionEnabled or not PlayerSettings.get("CameraMovement")
end

function PlayerSettings.volume(key: string): number
	return PlayerSettings.get(key) ^ Config.VolumeCurve
end

function PlayerSettings.observe(key: string, callback: () -> ())
	Players.LocalPlayer:GetAttributeChangedSignal(PlayerSettings.attribute(key)):Connect(callback)
	callback()
end

return PlayerSettings
