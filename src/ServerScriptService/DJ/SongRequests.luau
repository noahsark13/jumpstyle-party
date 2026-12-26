local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Cash = require(ServerScriptService.Cash.Cash)
local Config = require(ReplicatedStorage.Config.DJ).Requests

type Request = { player: Player, index: number }

local SongRequests = {}

local waiting: { Request } = {}
local isOpen = false
local playing: number? = nil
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
			playing = playing,
			line = line,
		})
	)
end

local function mayAdd(player: Player, index: number): boolean
	if not isOpen or index == playing or #waiting >= Config.MostWaiting then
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

function SongRequests.update(open: boolean, playingIndex: number?)
	if open ~= isOpen or playingIndex ~= playing then
		isOpen = open
		playing = playingIndex
		publish()
	end
end

function SongRequests.add(player: Player, index: number): boolean
	if not mayAdd(player, index) or not Cash.spend(player, Config.Price) then
		return false
	end
	table.insert(waiting, { player = player, index = index })
	publish()
	return true
end

function SongRequests.first(): (number?, Player?)
	local request = waiting[1]
	if request then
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
	publish()
	return true
end

function SongRequests.close(): boolean
	local refunds = waiting
	waiting = {}
	isOpen = false
	for _, request in refunds do
		if request.player.Parent then
			Cash.adjust(request.player, Config.Price, Config.RefundText)
		end
	end
	publish()
	return #refunds > 0
end

return SongRequests
