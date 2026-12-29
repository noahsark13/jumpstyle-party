local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Config.Settings)
local LoadGate = require(ServerScriptService.Profiles.LoadGate)
local PlayerSettings = require(ReplicatedStorage.Settings.PlayerSettings)

local STORE_NAME = "PlayerSettings_v1"

type Session = {
	values: { [string]: any },
	loaded: boolean,
	dirty: boolean,
	windowStart: number,
	requests: number,
}

local changeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Settings_Change")
local store = DataStoreService:GetDataStore(STORE_NAME)
local sessions: { [Player]: Session } = {}

local function keyFor(player: Player): string
	return "u_" .. player.UserId
end

local function load(player: Player)
	if sessions[player] then
		return
	end
	local session: Session = { values = {}, loaded = false, dirty = false, windowStart = 0, requests = 0 }
	sessions[player] = session
	local ok, saved = pcall(function()
		return store:GetAsync(keyFor(player))
	end)
	if not ok then
		warn(`[Settings] Load failed for {player.UserId}, not saving this session: {saved}`)
		player:SetAttribute("SettingsLoaded", true)
		LoadGate.done(player, "Settings")
		return
	end
	session.loaded = true
	if type(saved) == "table" then
		for _, item in Config.Items do
			local value = PlayerSettings.clean(item.key, saved[item.key])
			if value ~= nil and session.values[item.key] == nil then
				session.values[item.key] = value
				player:SetAttribute(PlayerSettings.attribute(item.key), value)
			end
		end
	end
	player:SetAttribute("SettingsLoaded", true)
	LoadGate.done(player, "Settings")
end

local function save(player: Player)
	local session = sessions[player]
	if not session or not session.loaded or not session.dirty then
		return
	end
	session.dirty = false
	local ok, err = pcall(function()
		store:SetAsync(keyFor(player), session.values, { player.UserId })
	end)
	if not ok then
		session.dirty = true
		warn(`[Settings] Save failed for {player.UserId}: {err}`)
	end
end

changeRemote.OnServerEvent:Connect(function(player: Player, key: any, rawValue: any)
	local session = sessions[player]
	if not session then
		return
	end
	local now = os.clock()
	if now - session.windowStart >= 1 then
		session.windowStart = now
		session.requests = 0
	end
	session.requests += 1
	if session.requests > Config.MaxRequestsPerSecond then
		return
	end
	local value = PlayerSettings.clean(key, rawValue)
	if value == nil or session.values[key] == value then
		return
	end
	session.values[key] = value
	session.dirty = true
end)

Players.PlayerAdded:Connect(load)
for _, player in Players:GetPlayers() do
	task.spawn(load, player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	save(player)
	sessions[player] = nil
end)

game:BindToClose(function()
	local waiting = 0
	for player in sessions do
		waiting += 1
		task.spawn(function()
			save(player)
			waiting -= 1
		end)
	end
	while waiting > 0 do
		task.wait()
	end
end)
