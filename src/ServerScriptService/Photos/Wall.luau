local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config.Photos).Wall
local Snapshot = require(script.Parent.Snapshot)

type Entry = { photo: Snapshot.Record, back: { any }, by: number, name: string, at: number, slot: number }

local STORE_NAME = "PhotoWall_v1"
local KEY = "arch"
local STUDIO_SCOPE = "studio"
local LIVE_SCOPE = "global"

local Wall = {}

local store = DataStoreService:GetDataStore(STORE_NAME, if RunService:IsStudio() then STUDIO_SCOPE else LIVE_SCOPE)
local entries: { Entry } = {}

local folder = Instance.new("Folder")
folder.Name = "PhotoWall"
folder.Parent = ReplicatedStorage

local function savedEntries(value: any): { Entry }
	return if type(value) == "table" and type(value.entries) == "table" then value.entries else {}
end

local function show(list: { Entry })
	entries = list
	local kept = {}
	for _, entry in list do
		if not Snapshot.isKept(entry.photo) then
			continue
		end
		local id = entry.photo.id
		local back = HttpService:JSONEncode(entry.back)
		kept[id] = true
		local item = folder:FindFirstChild(id)
		if item and (item:GetAttribute("Back") ~= back or item:GetAttribute("Slot") ~= entry.slot) then
			item:Destroy()
			item = nil
		end
		if not item then
			item = Instance.new("Configuration")
			item.Name = id
			item:SetAttribute("Back", back)
			item:SetAttribute("By", entry.by)
			item:SetAttribute("ByName", entry.name)
			item:SetAttribute("Slot", entry.slot)
			item.Parent = folder
		end
		item:SetAttribute("Image", entry.photo.image)
	end
	for _, item in folder:GetChildren() do
		if not kept[item.Name] then
			item:Destroy()
		end
	end
end

local function update(transform: ({ Entry }) -> string?): string?
	local refused: string? = nil
	local ok, result = pcall(function()
		return store:UpdateAsync(KEY, function(old: any)
			local list = savedEntries(old)
			refused = transform(list)
			return if refused then nil else { entries = list }
		end)
	end)
	if not ok then
		warn(`[Photos] Wall save failed: {result}`)
		return "wallFailed"
	elseif refused then
		return refused
	end
	show(savedEntries(result))
	return nil
end

local function slotFor(list: { Entry }): number
	local taken = {}
	for _, entry in list do
		taken[entry.slot] = true
	end
	for slot = 1, Config.Slots do
		if not taken[slot] then
			return slot
		end
	end
	local oldest = 1
	for index, entry in list do
		if entry.at < list[oldest].at then
			oldest = index
		end
	end
	return table.remove(list, oldest).slot
end

function Wall.pin(player: Player, photo: Snapshot.Record, back: { any }): (string?, boolean)
	local swapped = false
	local refused = update(function(list)
		for _, entry in list do
			if entry.photo.id == photo.id and entry.by ~= player.UserId then
				return "wallTaken"
			end
		end
		local slot: number? = nil
		for index = #list, 1, -1 do
			if list[index].by == player.UserId then
				slot = table.remove(list, index).slot
			elseif not Snapshot.isKept(list[index].photo) then
				table.remove(list, index)
			end
		end
		swapped = slot ~= nil
		table.insert(list, {
			photo = photo,
			back = back,
			by = player.UserId,
			name = player.DisplayName,
			at = os.time(),
			slot = slot or slotFor(list),
		})
		return nil
	end)
	return refused, swapped
end

function Wall.unpin(id: string, userId: number, moderator: boolean): string?
	return update(function(list)
		for index, entry in list do
			if entry.photo.id == id and (moderator or entry.by == userId) then
				table.remove(list, index)
				return nil
			end
		end
		return "wallGone"
	end)
end

function Wall.entry(id: string): Entry?
	for _, entry in entries do
		if entry.photo.id == id then
			return entry
		end
	end
	return nil
end

function Wall.find(id: string): Snapshot.Record?
	local entry = Wall.entry(id)
	return entry and entry.photo
end

function Wall.start()
	task.spawn(function()
		while true do
			local ok, value = pcall(function()
				return store:GetAsync(KEY)
			end)
			if ok then
				show(savedEntries(value))
			else
				warn(`[Photos] Wall load failed: {value}`)
			end
			task.wait(Config.RefreshSeconds)
		end
	end)
end

return Wall
