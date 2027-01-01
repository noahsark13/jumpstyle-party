local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Settings"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))

local KEY = "FavoriteDances"
local LOADED_ATTRIBUTE = "SettingsLoaded"

local player = Players.LocalPlayer
local changeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Settings_Change")

local FavoriteDances = {}

local sending: thread? = nil

function FavoriteDances.read(): { [number]: boolean }
	local found = {}
	for id in string.gmatch(PlayerSettings.get(KEY), "%d+") do
		found[tonumber(id) :: number] = true
	end
	return found
end

function FavoriteDances.toggle(id: number)
	if not player:GetAttribute(LOADED_ATTRIBUTE) then
		return
	end
	local favorites = FavoriteDances.read()
	favorites[id] = not favorites[id] or nil
	local ids = {}
	for each in favorites do
		table.insert(ids, each)
	end
	PlayerSettings.set(KEY, PlayerSettings.clean(KEY, table.concat(ids, ",")))
	if sending then
		task.cancel(sending)
	end
	sending = task.delay(Config.SendDelaySeconds, function()
		sending = nil
		changeRemote:FireServer(KEY, PlayerSettings.get(KEY))
	end)
end

function FavoriteDances.observe(callback: () -> ())
	PlayerSettings.observe(KEY, callback)
end

return FavoriteDances
