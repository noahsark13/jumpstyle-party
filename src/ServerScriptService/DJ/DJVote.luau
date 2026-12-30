local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.DJ).Vote

local BENCHED_ATTRIBUTE = "DJBenchedUntil"

type Vote = { ends: number, choices: { [Player]: boolean } }

local DJVote = {}

local remote: RemoteEvent
local onVotedOff: (Player) -> ()
local dj: Player? = nil
local vote: Vote? = nil
local safeUntil = 0
local benched: { [number]: number } = {}

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function tally(open: Vote): (number, number)
	local off, keep = 0, 0
	for _, wantsOff in open.choices do
		if wantsOff then
			off += 1
		else
			keep += 1
		end
	end
	return off, keep
end

local function publish()
	local open = nil
	if vote and dj then
		local off, keep = tally(vote)
		open = { id = dj.UserId, name = dj.DisplayName, ends = vote.ends, off = off, keep = keep }
	end
	remote:SetAttribute("Vote", HttpService:JSONEncode({ safeUntil = safeUntil, open = open }))
end

local function voterCount(): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if player ~= dj then
			count += 1
		end
	end
	return count
end

local function close(passed: boolean)
	local loser = dj
	vote = nil
	safeUntil = now() + Config.RetrySeconds
	publish()
	if passed and loser then
		benched[loser.UserId] = now() + Config.BenchSeconds
		loser:SetAttribute(BENCHED_ATTRIBUTE, benched[loser.UserId])
		onVotedOff(loser)
	end
end

local function settle()
	local open = vote
	if not open then
		return
	end
	local off, keep = tally(open)
	local voters = voterCount()
	local enough = off >= math.max(Config.LeastVotes, math.ceil(voters * Config.LeastShare))
	if now() >= open.ends then
		close(enough and off > keep)
	elseif enough and off > voters / 2 then
		close(true)
	elseif keep >= voters / 2 then
		close(false)
	else
		publish()
	end
end

function DJVote.start(voteRemote: RemoteEvent, votedOff: (Player) -> ())
	remote = voteRemote
	onVotedOff = votedOff
	publish()
end

function DJVote.setDJ(player: Player?)
	dj = player
	vote = nil
	safeUntil = now() + Config.FirstSeconds
	publish()
end

function DJVote.open(player: Player)
	if not dj or player == dj or vote or now() < safeUntil or voterCount() < Config.LeastVotes then
		return
	end
	vote = { ends = now() + Config.Seconds, choices = { [player] = true } }
	settle()
end

function DJVote.choose(player: Player, wantsOff: boolean)
	if vote and player ~= dj and vote.choices[player] ~= wantsOff then
		vote.choices[player] = wantsOff
		settle()
	end
end

function DJVote.step()
	if vote and now() >= vote.ends then
		settle()
	end
end

function DJVote.isBenched(player: Player): boolean
	local ends = benched[player.UserId]
	return ends ~= nil and now() < ends
end

function DJVote.join(player: Player)
	if DJVote.isBenched(player) then
		player:SetAttribute(BENCHED_ATTRIBUTE, benched[player.UserId])
	end
end

function DJVote.leave(player: Player)
	if vote and vote.choices[player] ~= nil then
		vote.choices[player] = nil
		publish()
	end
end

return DJVote
