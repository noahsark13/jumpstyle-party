local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local UserService = game:GetService("UserService")

local Config = require(ReplicatedStorage.Config.Leaderboards)
local Profiles = require(ServerScriptService.Profiles.Profiles)
local Purchases = require(ServerScriptService.Shop.Purchases)
local Shop = require(ReplicatedStorage.Config.Shop)

local SCOPE = if RunService:IsStudio() then "studio" else "global"
local KEY = "u_%d"
local Donations = Config.Donations

type Row = { id: number, name: string, value: number }

local donateRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Donate_Buy") :: RemoteEvent
local stores: { [string]: OrderedDataStore } = {}
local boards: { [string]: StringValue } = {}
local values: { [Player]: { [string]: number } } = {}
local saved: { [Player]: { [string]: number } } = {}
local names: { [number]: string } = {}
local askedAt: { [Player]: number } = {}

local folder = Instance.new("Folder")
folder.Name = Config.Folder
for _, key in Config.Order do
	stores[key] = DataStoreService:GetOrderedDataStore(Config.StorePrefix .. key, SCOPE)
	local board = Instance.new("StringValue")
	board.Name = key
	board.Value = "[]"
	board.Parent = folder
	boards[key] = board
end
folder.Parent = ReplicatedStorage

local function measure(player: Player)
	local stats, cash = Profiles.statsOf(player), Profiles.cashOf(player)
	if not stats or not cash then
		return
	end
	local mine = {}
	for _, key in Config.Order do
		local stat = Config.Boards[key].Stat
		mine[key] = math.floor(if stat then stats[stat] or 0 else cash)
	end
	values[player] = mine
end

local function save(player: Player, mine: { [string]: number })
	if player.UserId <= 0 then
		return
	end
	local before = saved[player] or {}
	saved[player] = before
	for key, value in mine do
		if value == before[key] or (value <= 0 and before[key] == nil) then
			continue
		end
		local ok, problem = pcall(function()
			stores[key]:SetAsync(string.format(KEY, player.UserId), value)
		end)
		if ok then
			before[key] = value
		else
			warn(`[Leaderboards] {key} save failed for {player.UserId}: {problem}`)
		end
	end
end

local function learnNames(ids: { number })
	local missing = {}
	for _, id in ids do
		local player = Players:GetPlayerByUserId(id)
		if player then
			names[id] = player.Name
		elseif not names[id] and id > 0 then
			table.insert(missing, id)
		end
	end
	if #missing == 0 then
		return
	end
	local ok, found = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync(missing)
	end)
	if not ok then
		warn(`[Leaderboards] Names failed: {found}`)
		return
	end
	for _, info in found do
		names[info.Id] = info.Username
	end
end

local function read(key: string)
	local ok, page = pcall(function()
		return stores[key]:GetSortedAsync(false, Config.Listed):GetCurrentPage()
	end)
	if not ok then
		warn(`[Leaderboards] {key} read failed: {page}`)
		return
	end
	local ids, rows = {}, {} :: { Row }
	for _, entry in page do
		local id = tonumber(string.match(entry.key, "%-?%d+$"))
		if id then
			table.insert(ids, id)
			table.insert(rows, { id = id, name = "", value = entry.value })
		end
	end
	learnNames(ids)
	for _, row in rows do
		row.name = names[row.id] or tostring(row.id)
	end
	boards[key].Value = HttpService:JSONEncode(rows)
end

local function readAll()
	for _, key in Config.Order do
		read(key)
	end
end

local function thank(player: Player)
	measure(player)
	local mine = values[player]
	if mine then
		save(player, { Donated = mine.Donated })
		read("Donated")
	end
end

for _, id in Donations.Order do
	Purchases.onBought(id, function(player: Player): boolean
		if not Profiles.isLoaded(player) then
			return false
		end
		Profiles.add(player, Donations.Stat, Shop.Products[id].Planned)
		task.spawn(thank, player)
		return true
	end)
end

donateRemote.OnServerEvent:Connect(function(player: Player, id: any)
	local now = os.clock()
	if type(id) ~= "string" or not table.find(Donations.Order, id) then
		return
	elseif now - (askedAt[player] or -math.huge) >= Donations.Gap then
		askedAt[player] = now
		Purchases.prompt(player, id)
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	local mine = values[player]
	values[player] = nil
	askedAt[player] = nil
	if mine then
		save(player, mine)
	end
	saved[player] = nil
end)

task.spawn(function()
	while true do
		for _, player in Players:GetPlayers() do
			measure(player)
		end
		task.wait(Config.CacheSeconds)
	end
end)
task.spawn(function()
	while true do
		task.wait(Config.SaveSeconds)
		for player, mine in table.clone(values) do
			task.spawn(save, player, mine)
		end
	end
end)
task.wait(Config.StartSeconds)
while true do
	readAll()
	task.wait(Config.ReadSeconds)
end
