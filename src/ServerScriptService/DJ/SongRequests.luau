local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Cash = require(ServerScriptService.Cash.Cash)
local Config = require(ReplicatedStorage.Config.DJ).Requests

type Request = { player: Player, index: number }

local SongRequests = {}

local waiting: { Request } = {}
local isOpen = false
local isDJNext = false
local playing: number? = nil
local requested: number? = nil
local remote: RemoteEvent

local function publish()
	local line = {}
	for place, request in waiting do
		line[place] = { index = request.index, id = request.player.UserId, name = request.player.DisplayName }
	end
	remote:SetAttribute(
		"State",
		HttpService:JSONEncode({
			open = isOpen,
			djNext = isDJNext,
			playing = playing,
			line = line,
		})
	)
end

function SongRequests.mayAdd(player: Player, index: number): boolean
	if not isOpen or isDJNext or index == playing or #waiting >= Config.MostWaiting then
		return false
	end
	local mine = 0
	for _, request in waiting do
		if request.index == index then
			return false
		elseif request.player == player then
			mine += 1
		end
	end
	return mine < Config.MostEach
end

function SongRequests.start(requestsRemote: RemoteEvent)
	remote = requestsRemote
	publish()
end

function SongRequests.update(open: boolean, playingIndex: number?, djNext: boolean): boolean
	if playingIndex ~= requested then
		requested = nil
	end
	if open == isOpen and playingIndex == playing and djNext == isDJNext then
		return false
	end
	local reopened = open and not isOpen
	isOpen = open
	playing = playingIndex
	isDJNext = djNext
	publish()
	return reopened and #waiting > 0
end

function SongRequests.isPlaying(): boolean
	return requested ~= nil
end

function SongRequests.isBusy(): boolean
	return requested ~= nil or #waiting > 0
end

function SongRequests.add(player: Player, index: number): boolean
	if not SongRequests.mayAdd(player, index) or not Cash.spend(player, Config.Price, Config.Product) then
		return false
	end
	table.insert(waiting, { player = player, index = index })
	publish()
	return true
end

function SongRequests.addPaid(player: Player, index: number)
	table.insert(waiting, { player = player, index = index })
	publish()
end

function SongRequests.first(): (number?, Player?)
	local request = waiting[1]
	if request and isOpen then
		return request.index, request.player
	end
	return nil, nil
end

function SongRequests.started(index: number): boolean
	local request = waiting[1]
	if not request or request.index ~= index then
		return false
	end
	table.remove(waiting, 1)
	requested = index
	publish()
	return true
end

return SongRequests
