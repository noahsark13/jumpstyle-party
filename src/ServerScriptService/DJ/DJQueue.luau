local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.DJ).Queue

type Entry = { player: Player, vip: boolean, passed: number }

local DJQueue = {}

local line: { Entry } = {}
local dj: Player? = nil
local startedAt = 0
local setEnds: number? = nil
local called: Player? = nil
local calledEnds: number? = nil
local remote: RemoteEvent

local function describe(player: Player?)
	return if player then { id = player.UserId, name = player.DisplayName } else nil
end

local function publish()
	local waiting = {}
	for index, entry in line do
		waiting[index] = { id = entry.player.UserId, name = entry.player.DisplayName, vip = entry.vip }
	end
	remote:SetAttribute(
		"State",
		HttpService:JSONEncode({
			dj = describe(dj),
			setEnds = setEnds,
			called = describe(called),
			calledEnds = calledEnds,
			line = waiting,
		})
	)
end

local function placeOf(player: Player): number?
	for index, entry in line do
		if entry.player == player then
			return index
		end
	end
	return nil
end

local function timeSet()
	if not dj or #line == 0 then
		setEnds = nil
	elseif not setEnds then
		setEnds = math.max(startedAt + Config.SetSeconds, Workspace:GetServerTimeNow() + Config.LeastLeftSeconds)
	end
end

local function callNext()
	local entry = if dj then nil else table.remove(line, 1)
	called = if entry then entry.player else nil
	calledEnds = if entry then Workspace:GetServerTimeNow() + Config.CallSeconds else nil
end

function DJQueue.start(stateRemote: RemoteEvent)
	remote = stateRemote
	publish()
end

function DJQueue.called(): Player?
	return called
end

function DJQueue.isFreeFor(player: Player): boolean
	return dj == nil and (called == nil or called == player)
end

function DJQueue.join(player: Player, vip: boolean)
	if dj == player or called == player or placeOf(player) then
		return
	end
	local index = #line + 1
	while vip and index > 1 do
		local ahead = line[index - 1]
		if ahead.vip or ahead.passed >= Config.MostPassed then
			break
		end
		ahead.passed += 1
		index -= 1
	end
	table.insert(line, index, { player = player, vip = vip, passed = 0 })
	if not dj and not called then
		callNext()
	end
	timeSet()
	publish()
end

function DJQueue.leave(player: Player)
	local index = placeOf(player)
	if index then
		table.remove(line, index)
		timeSet()
	elseif called == player then
		callNext()
	else
		return
	end
	publish()
end

function DJQueue.take(player: Player)
	local index = placeOf(player)
	if index then
		table.remove(line, index)
	end
	called = nil
	calledEnds = nil
	dj = player
	startedAt = Workspace:GetServerTimeNow()
	setEnds = nil
	timeSet()
	publish()
end

function DJQueue.finish()
	dj = nil
	setEnds = nil
	callNext()
	publish()
end

function DJQueue.isSetOver(): boolean
	local now = Workspace:GetServerTimeNow()
	if calledEnds and now >= calledEnds then
		callNext()
		publish()
	end
	return setEnds ~= nil and now >= setEnds
end

return DJQueue
