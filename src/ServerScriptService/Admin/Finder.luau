--!strict
local Players = game:GetService("Players")

local Config = require(script.Parent.AdminConfig)
local Grants = require(script.Parent.Parent.Shop.Grants)

local MOST_NAMED = 3

local Finder = {}

local function plain(text: string): string
	return (string.gsub(string.lower(text), "[^%w_]", ""))
end

local function find<T>(choices: { T }, query: string, namesOf: (T) -> { string }): ({ T }, boolean)
	local wanted = plain(query)
	if wanted == "" then
		return {}, false
	end
	local starts: { T } = {}
	local holds: { T } = {}
	for _, choice in choices do
		local best = 0
		for _, name in namesOf(choice) do
			local at = string.find(plain(name), wanted, 1, true)
			if plain(name) == wanted then
				return { choice }, true
			elseif at == 1 then
				best = 2
			elseif at then
				best = math.max(best, 1)
			end
		end
		if best == 2 then
			table.insert(starts, choice)
		elseif best == 1 then
			table.insert(holds, choice)
		end
	end
	return if #starts > 0 then starts else holds, false
end

local function pickOne<T>(found: { T }, query: string, nameOf: (T) -> string): (T?, string?)
	if #found == 1 then
		return found[1], nil
	elseif #found == 0 then
		return nil, `Nothing matches "{query}"`
	end
	local names = {}
	for index = 1, math.min(#found, MOST_NAMED) do
		table.insert(names, nameOf(found[index]))
	end
	local more = if #found > MOST_NAMED then ` and {#found - MOST_NAMED} more` else ""
	return nil, `Which one? {table.concat(names, ", ")}{more}`
end

local function playerNames(player: Player): { string }
	return { player.Name, player.DisplayName }
end

function Finder.player(query: string): (Player?, string?)
	local everyone = Players:GetPlayers()
	for _, player in everyone do
		if string.lower(player.Name) == string.lower(query) then
			return player, nil
		end
	end
	local wanted = plain(query)
	local exact = {}
	for _, player in everyone do
		if wanted ~= "" and plain(player.DisplayName) == wanted then
			table.insert(exact, player)
		end
	end
	local found = if #exact > 0 then exact else (find(everyone, query, playerNames))
	local player, problem = pickOne(found, query, function(match)
		return match.Name
	end)
	return player, if #found == 0 then `No one here is called "{query}"` else problem
end

function Finder.players(admin: Player, query: string): ({ Player }?, string?)
	local group = string.lower(query)
	if group == "me" then
		return { admin }, nil
	elseif group == "all" then
		return Players:GetPlayers(), nil
	elseif group == "others" then
		local others = Players:GetPlayers()
		table.remove(others, table.find(others, admin))
		return if #others > 0 then others else nil, "No one else is here"
	end
	local player, problem = Finder.player(query)
	return if player then { player } else nil, problem
end

function Finder.place(query: string)
	local found, exact = find(Config.Places, query, function(place)
		return { place.id, place.name }
	end)
	return if exact or #found == 1 then found[1] else nil
end

function Finder.item(query: string): (Grants.Entry?, string?)
	local found = find(Grants.all(), query, function(entry)
		return { entry.id, entry.name }
	end)
	return pickOne(found, query, function(entry)
		return entry.name
	end)
end

function Finder.command(query: string)
	local found = find(Config.Commands, query, function(command)
		return { command.name, table.unpack(command.aliases or {}) }
	end)
	return pickOne(found, query, function(command)
		return command.name
	end)
end

return Finder
