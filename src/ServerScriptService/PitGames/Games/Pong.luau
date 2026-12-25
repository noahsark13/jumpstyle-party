local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Boards = require(ReplicatedStorage.PitGames.Boards)
local Config = require(ReplicatedStorage.Config.PitGames)
local PongSim = require(ReplicatedStorage.PitGames.PongSim)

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
	station:arm(nil, false)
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

local function rerack(station, target: number, standing: { [number]: Vector2 })
	local placed = Boards.rerack(target, standing)
	if not placed then
		return
	end
	local moves = {}
	for index, spot in placed do
		table.insert(moves, { index = index, from = standing[index], to = spot })
		standing[index] = spot
	end
	station:play({ kind = "PongRerack", target = target, moves = moves })
	task.wait(G.RerackSeconds + G.RerackSettle)
	local pivot = station.model:GetPivot()
	local folder = cupsFolder(station)
	for _, move in moves do
		local cup = folder:FindFirstChild(`Cup{SIDES[target]}_{move.index}`)
		if cup then
			cup:PivotTo(pivot * CFrame.new(move.to.X, G.TableHeight + 0.002, move.to.Y))
		end
	end
end

function Pong.run(station)
	local order = table.clone(station.players)
	local alive = { [1] = {}, [-1] = {} }
	for side in SIDES do
		for index, spot in Boards.cupSpots(side) do
			alive[side][index] = spot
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
	local calls = { G.ReracksPerTeam, G.ReracksPerTeam }
	local team = 1
	local thrower = order[1]
	local missed = {}
	local called = nil

	local function announce(player: Player, side: number)
		local key = `{player.UserId}/{side}`
		if key == called then
			return
		end
		local opening = called == nil
		called = key
		if opening then
			station:call(function(viewer)
				local title = if viewer == player then "You start!" else `{player.DisplayName} starts!`
				return { title = title, tone = if viewer == player then "Turn" else "Plain" }
			end)
		else
			station:callTurn(player)
		end
	end

	station.describe = function(viewer: Player)
		local cards = {}
		for t = 1, 2 do
			local ids = {}
			for _, player in members(t) do
				table.insert(ids, player.UserId)
			end
			local cups = count(TEAM_SIDE[t])
			table.insert(cards, {
				ids = ids,
				name = teamName(t),
				sub = if cups == 1 then "Last cup" else "Cups left",
				score = tostring(cups),
				pips = { cups, #Boards.cupSpots(TEAM_SIDE[t]) },
				colour = if TEAM_SIDE[t] == 1 then "Violet" else "Blue",
				active = t == team,
			})
		end
		local mine = viewer == thrower and station.waitFor ~= nil
		local viewTeam = if table.find(members(team), viewer) then team else 3 - team
		local playing = table.find(members(1), viewer) ~= nil or table.find(members(2), viewer) ~= nil
		local myCups = count(TEAM_SIDE[viewTeam])
		local mates = members(viewTeam)
		local place = table.find(mates, viewer)
		local callable = mine and calls[team] > 0 and count(-TEAM_SIDE[team]) > 1
		return {
			drunk = if playing then #Boards.cupSpots(TEAM_SIDE[viewTeam]) - myCups else 0,
			cards = cards,
			active = mine,
			phase = if mine then "Throw" else "Watch",
			side = TEAM_SIDE[viewTeam],
			stand = if #mates > 1 and place then (place * 2 - 3) * G.TeamSpread else 0,
			rerack = if callable and Boards.rerack(-TEAM_SIDE[team], alive[-TEAM_SIDE[team]])
				then `Re-rack ({calls[team]})`
				else nil,
			hint = if mine
				then "Aim and click to throw · the power bar sets how far it goes"
				elseif viewer ~= thrower then "Drag to look around · scroll to zoom"
				else nil,
		}
	end

	local function check(kind: string, data: unknown)
		if kind == "Rerack" then
			local target = -TEAM_SIDE[team]
			local allowed = calls[team] > 0 and count(target) > 1 and Boards.rerack(target, alive[target]) ~= nil
			return if allowed then true else nil
		end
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
			return "The other side left", members(stay)
		end
		local side = TEAM_SIDE[team]
		local target = -side
		local throwers = members(team)
		local hits = 0
		for throw = 1, G.ThrowsPerTurn do
			thrower = throwers[(throw - 1) % #throwers + 1]
			if not station:has(thrower) then
				break
			end
			station:arm(thrower, true)
			announce(thrower, side)
			local kind, aim = station:await(thrower, { "Throw", "Rerack" }, G.TurnSeconds, check)
			while kind == "Rerack" do
				calls[team] -= 1
				station:push()
				local caller = thrower.DisplayName
				station:call(function(viewer)
					return {
						title = "Re-rack!",
						sub = if viewer == thrower then `You can call {calls[team]} more` else `{caller} called it`,
						tone = "Plain",
					}
				end)
				rerack(station, target, alive[target])
				kind, aim = station:await(thrower, { "Throw", "Rerack" }, G.TurnSeconds, check)
			end
			if not station:has(thrower) then
				break
			end
			if not aim then
				missed[thrower] = (missed[thrower] or 0) + 1
				station:call(function()
					return { title = "Time's up!", tone = "Bad" }
				end)
				station:arm(nil, false)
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
			local cups = {}
			for index, spot in alive[target] do
				table.insert(cups, { index = index, spot = spot })
			end
			local flight = PongSim.run(start, velocity, cups)
			station:play({
				kind = "PongThrow",
				side = side,
				target = target,
				start = start,
				velocity = velocity,
				cups = cups,
				thrower = thrower.UserId,
			})
			station:arm(thrower, false)
			local sank = flight.result == "cup" and flight.cup ~= nil
			task.wait(flight.seconds + Boards.releaseSeconds(G.Body))
			station:push()
			if not sank then
				station:call(function()
					return if flight.rim
						then { title = "So close!", sub = "Off the rim", tone = "Plain", quick = true }
						else { title = "Miss!", tone = "Plain", quick = true }
				end)
			end
			if sank and flight.cup then
				hits += 1
				local hitIndex = flight.cup
				local hitSpot = alive[target][hitIndex]
				alive[target][hitIndex] = nil
				local defenders = members(3 - team)
				local lost = #Boards.cupSpots(target) - count(target)
				local drinker = defenders[(lost - 1) % math.max(#defenders, 1) + 1]
				task.wait(G.SinkSeconds)
				station:play({
					kind = "PongSip",
					target = target,
					spot = hitSpot,
					drinker = if drinker then drinker.UserId else nil,
				})
				local cup = cupsFolder(station):FindFirstChild(`Cup{SIDES[target]}_{hitIndex}`)
				if cup then
					cup:Destroy()
				end
				station:push()
				local cupsLeft = count(target)
				if cupsLeft > 0 then
					local throwing = members(team)
					local left = if cupsLeft == 1 then "1 cup left" else `{cupsLeft} cups left`
					local how = if flight.bounces > 0 then "Bounced it in!" else "Sunk it!"
					station:call(function(viewer)
						if table.find(throwing, viewer) then
							return {
								title = if cupsLeft == 1 then "Last cup!" else how,
								sub = left,
								tone = "Good",
								quick = true,
							}
						elseif viewer == drinker then
							return { title = "Drink!", sub = `You have {left}`, tone = "Bad", quick = true }
						end
						return { title = how, sub = `Your side has {left}`, tone = "Plain", quick = true }
					end)
				end
				task.wait(G.RemoveDelay)
				if cupsLeft == 0 then
					return "Every cup is gone", members(team)
				end
				if count(target) == 1 then
					rerack(station, target, alive[target])
				end
			else
				task.wait(G.RemoveDelay)
			end
		end
		if hits >= G.ThrowsPerTurn then
			local winners = members(team)
			local names = teamName(team)
			station:call(function(viewer)
				local ours = table.find(winners, viewer) ~= nil
				return {
					title = "Balls back!",
					sub = if ours then "Two for two, throw again" else `{names} sank both and throw again`,
					tone = if ours then "Good" else "Plain",
				}
			end)
			station:push()
			task.wait(G.BallsBackSeconds)
			continue
		end
		station:arm(nil, false)
		task.wait(G.ResetSeconds)
		team = 3 - team
		local nextUp = members(team)[1]
		if nextUp then
			thrower = nextUp
		end
	end
end

return Pong
