local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Admins = require(script.Parent.Admins)
local Commands = require(script.Parent.Commands)
local Config = require(script.Parent.AdminConfig)
local Grants = require(ServerScriptService.Shop.Grants)
local Mover = require(script.Parent.Mover)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local helloRemote = remotes:WaitForChild("Admin_Hello") :: RemoteFunction
local runRemote = remotes:WaitForChild("Admin_Run") :: RemoteFunction

local ranAt: { [Player]: number } = {}
local greeting: { [Player]: boolean } = {}

local function adminOnly(handler: (Player, any) -> any): (Player, any) -> any
	return function(player: Player, argument: any)
		if not Admins.is(player) then
			return { ok = false, message = "Not an admin" }
		end
		return handler(player, argument)
	end
end

local function menu()
	local items = {}
	for _, entry in Grants.all() do
		table.insert(items, entry.name)
	end
	table.sort(items)
	local places = {}
	for _, place in Config.Places do
		table.insert(places, { id = place.id, name = place.name })
	end
	return { ok = true, commands = Config.Commands, places = places, items = items }
end

helloRemote.OnServerInvoke = function(player: Player)
	if greeting[player] then
		return { ok = false, message = "Busy" }
	end
	greeting[player] = true
	local isAdmin = Admins.learn(player)
	greeting[player] = nil
	return if isAdmin then menu() else { ok = false, message = "Not an admin" }
end

runRemote.OnServerInvoke = adminOnly(function(player: Player, text: any)
	local now = os.clock()
	if type(text) ~= "string" or #text > Config.LongestText or not utf8.len(text) then
		return { ok = false, message = "That's too long" }
	elseif now - (ranAt[player] or -math.huge) < Config.CommandGapGuard then
		return { ok = false, message = "Too fast" }
	end
	ranAt[player] = now
	local ok, reply = pcall(Commands.run, player, text)
	if not ok then
		warn(`[Admin] "{text}" failed: {reply}`)
		return { ok = false, message = "That command broke. The error is in the server log" }
	end
	print(`[Admin] {player.UserId} ran "{text}": {if reply.ok then "done" else reply.message}`)
	return reply
end)

Players.PlayerRemoving:Connect(function(player: Player)
	Admins.forget(player)
	Mover.forget(player)
	ranAt[player] = nil
	greeting[player] = nil
end)
