local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.DJ).Skip

local ATTRIBUTE = "Skip"

local SkipVote = {}

local remote: RemoteEvent
local voters: { Player } = {}
local isOpen = false
local isRequest = false
local song: number? = nil

local function needed(): number
	local count = #Players:GetPlayers()
	return math.max(math.ceil(count * Config.Share), math.min(count, Config.LeastVotes), 1)
end

local function publish()
	local by = {}
	for place, player in voters do
		by[place] = player.UserId
	end
	remote:SetAttribute(
		ATTRIBUTE,
		HttpService:JSONEncode({ open = isOpen, request = isRequest, need = needed(), by = by })
	)
end

function SkipVote.start(voteRemote: RemoteEvent)
	remote = voteRemote
	publish()
end

function SkipVote.add(player: Player)
	if isOpen and not table.find(voters, player) then
		table.insert(voters, player)
		publish()
	end
end

function SkipVote.leave(player: Player)
	local place = table.find(voters, player)
	if place then
		table.remove(voters, place)
	end
end

function SkipVote.step(mayVote: boolean, playing: number?, request: boolean): boolean
	local open = mayVote and not request
	isRequest = request
	if open ~= isOpen or playing ~= song then
		voters = {}
		isOpen = open
		song = playing
	end
	publish()
	return isOpen and #voters >= needed()
end

return SkipVote
