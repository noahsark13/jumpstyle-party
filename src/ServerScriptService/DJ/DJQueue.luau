local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.DJ).Queue

type Entry = { player: Player, vip: boolean, passed: number }

local DJQueue = {}

local line: { Entry } = {}
local dj: Player? = nil
local setEnds: number? = nil
local called: Player? = nil
local calledEnds: number? = nil
local held = false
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
			held = held,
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

local function callNext()
	local entry = if dj or held then nil else table.remove(line, 1)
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

function DJQueue.isAnyoneNext(): boolean
	return called ~= nil or #line > 0
end

function DJQueue.setHeld(value: boolean)
	if value == held then
		return
	end
	held = value
	if held and called then
		table.insert(line, 1, { player = called, vip = called:GetAttribute("Vip") == true, passed = Config.MostPassed })
		called = nil
		calledEnds = nil
	elseif not held and not dj and not called then
		callNext()
	end
	publish()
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
	publish()
end

function DJQueue.leave(player: Player)
	local index = placeOf(player)
	if index then
		table.remove(line, index)
	elseif called == player then
		callNext()
	else
		return
	end
	publish()
end

function DJQueue.take(player: Player, noLimit: boolean)
	local index = placeOf(player)
	if index then
		table.remove(line, index)
	end
	called = nil
	calledEnds = nil
	dj = player
	setEnds = if noLimit then nil else Workspace:GetServerTimeNow() + Config.SetSeconds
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
