local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.DJ).Crates

local STORE_NAME = "CustomCrates_v1"

local CrateStore = {}

local store = DataStoreService:GetDataStore(STORE_NAME)
local cache = {}
local dirty = {}
local unavailable = {}

local function keyFor(userId: number): string
	return "u_" .. tostring(userId)
end

local function findCrate(userId: number, name: string)
	local list = cache[userId]
	if not list then
		return nil
	end
	for index, crate in list do
		if crate.name == name then
			return index, crate
		end
	end
	return nil
end

local function cleanName(name: any): string?
	if type(name) ~= "string" then
		return nil
	end
	name = string.gsub(string.gsub(name, "^%s+", ""), "%s+$", "")
	if #name == 0 then
		return nil
	end
	return string.sub(name, 1, Config.MaxNameLength)
end

local function editableList(userId: number)
	if unavailable[userId] then
		return nil, "crates unavailable"
	end
	local list = cache[userId]
	if not list then
		return nil, "not loaded"
	end
	return list
end

function CrateStore.Load(userId: number)
	local ok, data = pcall(function()
		return store:GetAsync(keyFor(userId))
	end)
	if ok then
		cache[userId] = if type(data) == "table" then data else {}
		unavailable[userId] = nil
	else
		warn(string.format("[DJ] Crate load failed for %d, editing disabled this session: %s", userId, tostring(data)))
		cache[userId] = {}
		unavailable[userId] = true
	end
	dirty[userId] = false
	return cache[userId]
end

function CrateStore.Save(userId: number): boolean
	local data = cache[userId]
	if not data or unavailable[userId] then
		return false
	end
	local ok, err = pcall(function()
		store:SetAsync(keyFor(userId), data, { userId })
	end)
	if ok then
		dirty[userId] = false
	else
		warn(string.format("[DJ] Crate save failed for %d: %s", userId, tostring(err)))
	end
	return ok
end

function CrateStore.Get(userId: number)
	return cache[userId] or {}
end

function CrateStore.IsDirty(userId: number): boolean
	return dirty[userId] == true
end

function CrateStore.Unload(userId: number)
	if dirty[userId] then
		CrateStore.Save(userId)
	end
	cache[userId] = nil
	dirty[userId] = nil
	unavailable[userId] = nil
end

function CrateStore.Create(userId: number, name: string)
	local list, err = editableList(userId)
	if not list then
		return false, err
	end
	if #list >= Config.MaxCratesPerPlayer then
		return false, "crate limit reached"
	end
	local cleaned = cleanName(name)
	if not cleaned then
		return false, "invalid name"
	end
	if findCrate(userId, cleaned) then
		return false, "name already exists"
	end
	table.insert(list, { name = cleaned, trackIds = {} })
	dirty[userId] = true
	return true
end

function CrateStore.Delete(userId: number, name: string)
	local list, err = editableList(userId)
	if not list then
		return false, err
	end
	local index = findCrate(userId, name)
	if not index then
		return false, "no such crate"
	end
	table.remove(list, index)
	dirty[userId] = true
	return true
end

function CrateStore.AddTrack(userId: number, crateName: string, assetId: string)
	local list, err = editableList(userId)
	if not list then
		return false, err
	end
	local _, crate = findCrate(userId, crateName)
	if not crate then
		return false, "no such crate"
	end
	if #crate.trackIds >= Config.MaxTracksPerCrate then
		return false, "crate full"
	end
	if table.find(crate.trackIds, assetId) then
		return false, "already in crate"
	end
	table.insert(crate.trackIds, assetId)
	dirty[userId] = true
	return true
end

function CrateStore.RemoveTrack(userId: number, crateName: string, assetId: string)
	local list, err = editableList(userId)
	if not list then
		return false, err
	end
	local _, crate = findCrate(userId, crateName)
	if not crate then
		return false, "no such crate"
	end
	local index = table.find(crate.trackIds, assetId)
	if not index then
		return false, "not in crate"
	end
	table.remove(crate.trackIds, index)
	dirty[userId] = true
	return true
end

function CrateStore.MoveTrack(userId: number, crateName: string, assetId: string, targetIndex: number)
	local list, err = editableList(userId)
	if not list then
		return false, err
	end
	local _, crate = findCrate(userId, crateName)
	if not crate then
		return false, "no such crate"
	end
	local ids = crate.trackIds
	local from = table.find(ids, assetId)
	if not from then
		return false, "not in crate"
	end
	table.remove(ids, from)
	table.insert(ids, math.clamp(math.floor(targetIndex), 1, #ids + 1), assetId)
	dirty[userId] = true
	return true
end

return CrateStore
