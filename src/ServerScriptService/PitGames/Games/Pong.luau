local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Boards = require(ReplicatedStorage.PitGames.Boards)
local Config = require(ReplicatedStorage.Config.PitGames)
local PongSim = require(ReplicatedStorage.PitGames.PongSim)

local bar = ServerScriptService:FindFirstChild("Bar")
local drunkModule = bar and bar:FindFirstChild("Drunkenness")
local Drunkenness = if drunkModule then require(drunkModule) :: any else nil

local G = Config.Pong

local Pong = {}

local random = Random.new()

local SIDES = { [1] = "V", [-1] = "B" }
local TEAM_SIDE = { 1, -1 }

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and math.abs(value) < 1e6
end

local function gauss(): number
	return math.sqrt(-2 * math.log(1 - random:NextNumber())) * math.cos(2 * math.pi * random:NextNumber())
end

local function cupsFolder(station): Model
	local folder = station.model:FindFirstChild("Cups")
	if not folder then
		folder = Instance.new("Model")
		folder.Name = "Cups"
		folder.Parent = station.model
	end
	return folder
end

function Pong.reset(station)
	local folder = cupsFolder(station)
	folder:ClearAllChildren()
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local pieces = assets and assets:FindFirstChild("PitGames")
	if not pieces then
		warn("[PitGames] ReplicatedStorage.Assets.PitGames is missing")
		return
	end
	local pivot = station.model:GetPivot()
	for side, letter in SIDES do
		for index, spot in Boards.cupSpots(side) do
			local cup = pieces:FindFirstChild(`Cup{letter}`):Clone()
			cup.Name = `Cup{letter}_{index}`
			cup:PivotTo(pivot * CFrame.new(spot.X, G.TableHeight + 0.002, spot.Y))
			cup.Parent = folder
		end
	end
end

function Pong.run(station)
	local order = table.clone(station.players)
	local alive = { [1] = {}, [-1] = {} }
	for side in SIDES do
		for index in Boards.cupSpots(side) do
			alive[side][index] = true
		end
	end
	local function count(side: number): number
		local n = 0
		for _ in alive[side] do
			n += 1
		end
		return n
	end
	local function members(team: number): { Player }
		local list = {}
		for index, player in order do
			if (index - 1) % 2 + 1 == team and station:has(player) then
				table.insert(list, player)
			end
		end
		return list
	end
	local function teamName(team: number): string
		local names = {}
		for _, player in members(team) do
			table.insert(names, player.DisplayName)
		end
		return if #names > 0 then table.concat(names, " & ") else "Nobody"
	end
	local team = 1
	local thrower = order[1]
	local missed = {}
	local note = `{thrower.DisplayName} throws first`

	station.describe = function(viewer: Player)
		local lines = {}
		for t = 1, 2 do
			local mark = if t == team then "▶ " else ""
			local colour = if TEAM_SIDE[t] == 1 then "Violet" else "Blue"
			table.insert(lines, `{mark}{colour} · {teamName(t)} · {count(TEAM_SIDE[t])} cups`)
		end
		local mine = viewer == thrower and station.waitFor ~= nil
		local viewTeam = if table.find(members(team), viewer) then team else 3 - team
		local playing = table.find(members(1), viewer) ~= nil or table.find(members(2), viewer) ~= nil
		local myCups = count(TEAM_SIDE[viewTeam])
		local theirCups = count(TEAM_SIDE[3 - viewTeam])
		return {
			losing = if playing then math.max(0, theirCups - myCups) else 0,
			lines = lines,
			status = note,
			active = mine,
			phase = if mine then "Throw" else "Watch",
			side = TEAM_SIDE[viewTeam],
			hint = if mine
				then "Aim and click, then click again to throw · the meter sets how far it goes · right-click to re-aim"
				else nil,
		}
	end

	local function check(_kind: string, data: unknown)
		if type(data) ~= "table" or not (finite(data.x) and finite(data.z) and finite(data.power)) then
			return nil
		end
		return {
			x = math.clamp(data.x, -G.AimLimit * 3, G.AimLimit * 3),
			z = math.clamp(data.z, -G.AimLimit, G.AimLimit),
			power = math.clamp(data.power, 0, 1),
		}
	end

	while true do
		if #members(1) == 0 or #members(2) == 0 then
			local stay = if #members(1) > 0 then 1 else 2
			return if #members(stay) > 0 then `{teamName(stay)} win · the other side left` else "Game over"
		end
		local side = TEAM_SIDE[team]
		local target = -side
		local throwers = members(team)
		for throw = 1, G.ThrowsPerTurn do
			thrower = throwers[(throw - 1) % #throwers + 1]
			if not station:has(thrower) then
				break
			end
			local _, aim = station:await(thrower, { "Throw" }, G.TurnSeconds, check)
			if not station:has(thrower) then
				break
			end
			if not aim then
				missed[thrower] = (missed[thrower] or 0) + 1
				note = `{thrower.DisplayName} ran out of time`
				if missed[thrower] >= G.MissedTurns then
					station:leave(thrower)
				end
				continue
			end
			missed[thrower] = 0
			local landing = Boards.pongLanding(side, aim.x, aim.z, aim.power)
			landing += Vector2.new(gauss(), gauss()) * G.Scatter
			local start = PongSim.start(side)
			local velocity = PongSim.launch(start, landing)
			local standing = {}
			local cups = {}
			for index, spot in Boards.cupSpots(target) do
				if alive[target][index] then
					table.insert(standing, index)
					table.insert(cups, { index = index, spot = spot })
				end
			end
			local flight = PongSim.run(start, velocity, cups)
			station:play({
				kind = "PongThrow",
				side = side,
				target = target,
				start = start,
				velocity = velocity,
				cups = standing,
				thrower = thrower.UserId,
			})
			local sank = flight.result == "cup" and flight.cup ~= nil
			note = if sank and flight.bounces > 0
				then `{thrower.DisplayName} bounced it in!`
				elseif sank then `{thrower.DisplayName} sank one!`
				elseif flight.rim then `{thrower.DisplayName} rimmed out`
				else `{thrower.DisplayName} missed`
			task.wait(flight.seconds)
			station:push()
			if sank and flight.cup then
				local hitIndex = flight.cup
				alive[target][hitIndex] = nil
				local defenders = members(3 - team)
				local lost = #Boards.cupSpots(target) - count(target)
				local drinker = defenders[(lost - 1) % math.max(#defenders, 1) + 1]
				task.wait(G.SinkSeconds)
				station:play({
					kind = "PongSip",
					target = target,
					cup = hitIndex,
					drinker = if drinker then drinker.UserId else nil,
				})
				local cup = cupsFolder(station):FindFirstChild(`Cup{SIDES[target]}_{hitIndex}`)
				if cup then
					cup:Destroy()
				end
				if drinker and Drunkenness then
					Drunkenness.sip(drinker, G.SipLevel)
				end
				station:push()
				task.wait(G.RemoveDelay)
				if count(target) == 0 then
					return `{teamName(team)} win!`
				end
			else
				task.wait(G.RemoveDelay)
			end
		end
		task.wait(G.ResetSeconds)
		team = 3 - team
		local nextUp = members(team)[1]
		if nextUp then
			thrower = nextUp
			note = `{nextUp.DisplayName} to throw`
		end
	end
end

return Pong
