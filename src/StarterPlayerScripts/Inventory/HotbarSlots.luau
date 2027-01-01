local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HotbarLayout = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("HotbarLayout"))
local PlayerSettings = require(ReplicatedStorage.Settings:WaitForChild("PlayerSettings"))
local Settings = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Settings"))

local SETTING = "Hotbar"

local changeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Settings_Change")

local HotbarSlots = {}

local tools: { [number]: Tool } = {}
local slots: { [Tool]: number } = {}
local keys: { [Tool]: string } = {}
local saved: HotbarLayout.Layout = {}
local sending: thread? = nil

local function save()
	local text = HotbarLayout.write(saved)
	if text == PlayerSettings.get(SETTING) then
		return
	end
	PlayerSettings.set(SETTING, text)
	if sending then
		task.cancel(sending)
	end
	sending = task.delay(Settings.SendDelaySeconds, function()
		sending = nil
		changeRemote:FireServer(SETTING, PlayerSettings.get(SETTING))
	end)
end

local function put(tool: Tool, slot: number)
	tools[slot] = tool
	slots[tool] = slot
	local key = keys[tool]
	if not key then
		return
	end
	for other, at in saved do
		if at == slot and other ~= key then
			saved[other] = nil
		end
	end
	saved[key] = slot
end

local function firstFree(from: number): number
	local slot = from
	while tools[slot] do
		slot += 1
	end
	return slot
end

local function openSlot(shown: number): number
	local reserved = {}
	for _, slot in saved do
		reserved[slot] = true
	end
	for slot = 1, shown do
		if not tools[slot] and not reserved[slot] then
			return slot
		end
	end
	return firstFree(1)
end

local function isTaken(key: string): boolean
	for _, other in keys do
		if other == key then
			return true
		end
	end
	return false
end

local function add(tool: Tool, shown: number)
	local key = keys[tool]
	local home = if key then saved[key] else nil
	local there = if home then tools[home] else nil
	if not key then
		put(tool, firstFree(1))
	elseif not home or (there and keys[there]) then
		put(tool, openSlot(shown))
	else
		if there then
			tools[home] = nil
			put(tool, home)
			put(there, firstFree(1))
		else
			put(tool, home)
		end
	end
end

function HotbarSlots.load()
	saved = HotbarLayout.read(PlayerSettings.get(SETTING))
end

function HotbarSlots.sync(carried: { Tool }, shown: number)
	local present = {}
	for _, tool in carried do
		present[tool] = true
	end
	for tool, slot in table.clone(slots) do
		if not present[tool] then
			tools[slot] = nil
			slots[tool] = nil
			keys[tool] = nil
		end
	end
	local settled, rest = {}, {}
	for _, tool in carried do
		if not slots[tool] then
			keys[tool] = HotbarLayout.keyOf(tool, isTaken) :: any
			table.insert(if keys[tool] and saved[keys[tool]] then settled else rest, tool)
		end
	end
	for _, group in { settled, rest } do
		for _, tool in group do
			add(tool, shown)
		end
	end
	save()
end

function HotbarSlots.move(from: number, to: number)
	local moved, other = tools[from], tools[to]
	if not moved or from == to then
		return
	end
	tools[from] = nil
	put(moved, to)
	if other then
		put(other, from)
	end
	save()
end

function HotbarSlots.freeFrom(slot: number): number
	return firstFree(slot)
end

function HotbarSlots.at(slot: number): Tool?
	return tools[slot]
end

function HotbarSlots.slotOf(tool: Tool): number?
	return slots[tool]
end

function HotbarSlots.keyOf(tool: Tool): string?
	return keys[tool]
end

function HotbarSlots.filled(): { number }
	local list = {}
	for slot in tools do
		table.insert(list, slot)
	end
	table.sort(list)
	return list
end

function HotbarSlots.whenLoaded(callback: () -> ())
	local player = Players.LocalPlayer
	if player:GetAttribute("SettingsLoaded") then
		callback()
	else
		player:GetAttributeChangedSignal("SettingsLoaded"):Once(callback)
	end
end

return HotbarSlots
