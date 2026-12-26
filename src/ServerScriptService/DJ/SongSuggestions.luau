local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.DJ).Suggestions

type Suggestion = { index: number, by: { number } }

local SongSuggestions = {}

local list: { Suggestion } = {}
local askedAt: { [Player]: number } = {}
local playing: number? = nil
local remote: RemoteEvent

local function publish()
	table.sort(list, function(first, second)
		if #first.by ~= #second.by then
			return #first.by > #second.by
		end
		return first.index < second.index
	end)
	remote:SetAttribute("State", HttpService:JSONEncode({ playing = playing, list = list }))
end

local function find(index: number): (Suggestion?, number?)
	for place, suggestion in list do
		if suggestion.index == index then
			return suggestion, place
		end
	end
	return nil, nil
end

local function waitingFrom(userId: number): number
	local count = 0
	for _, suggestion in list do
		if table.find(suggestion.by, userId) then
			count += 1
		end
	end
	return count
end

function SongSuggestions.start(suggestRemote: RemoteEvent)
	remote = suggestRemote
	publish()
end

function SongSuggestions.add(player: Player, index: number)
	local now = os.clock()
	local last = askedAt[player]
	if
		index == playing
		or (last and now - last < Config.GapSeconds)
		or waitingFrom(player.UserId) >= Config.MostEach
	then
		return
	end
	local suggestion = find(index)
	if not suggestion then
		table.insert(list, { index = index, by = { player.UserId } })
	elseif table.find(suggestion.by, player.UserId) then
		return
	else
		table.insert(suggestion.by, player.UserId)
	end
	askedAt[player] = now
	publish()
end

function SongSuggestions.played(index: number?)
	if index == playing then
		return
	end
	playing = index
	local _, place = find(index or 0)
	if place then
		table.remove(list, place)
	end
	publish()
end

function SongSuggestions.clear()
	list = {}
	publish()
end

function SongSuggestions.leave(player: Player)
	askedAt[player] = nil
	for place = #list, 1, -1 do
		local by = list[place].by
		local mine = table.find(by, player.UserId)
		if mine then
			table.remove(by, mine)
			if #by == 0 then
				table.remove(list, place)
			end
		end
	end
	publish()
end

return SongSuggestions
