--!strict
local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local Config = require(script.Parent.AnalyticsConfig)

type Run = { id: string, step: number, at: number }
type Visit = {
	joinedAt: number,
	reached: { [number]: boolean },
	step: number,
	tried: number,
	totals: { [string]: number },
	runs: { [string]: Run },
	minute: number,
	sent: number,
}

local FIELDS = {
	Enum.AnalyticsCustomFieldKeys.CustomField01.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField02.Name,
}

local Analytics = {}

local visits: { [Player]: Visit } = {}

local function visitOf(player: Player): Visit?
	local visit = visits[player]
	if not visit and player.Parent then
		visit =
			{ joinedAt = os.clock(), reached = {}, step = 0, tried = 0, totals = {}, runs = {}, minute = 0, sent = 0 }
		visits[player] = visit
	end
	return visit
end

local function fieldsFrom(...: string?): { [string]: string }?
	local fields = {}
	for index, text in { ... } do
		if text then
			fields[FIELDS[index]] = text
		end
	end
	return if next(fields) then fields else nil
end

local function hasRoom(player: Player): boolean
	local visit = visits[player]
	if not visit then
		return true
	end
	local minute = os.clock() // 60
	if visit.minute ~= minute then
		visit.minute = minute
		visit.sent = 0
	end
	visit.sent += 1
	return visit.sent <= Config.MostPerMinute
end

local function send(method: string, player: Player, ...: any)
	if not hasRoom(player) then
		return
	end
	if Config.Debug then
		print("[Analytics]", method, ...)
	end
	local service = AnalyticsService :: any
	local ok, problem = pcall(service[method], service, player, ...)
	if not ok then
		warn(`[Analytics] {method} failed: {problem}`)
	end
end

function Analytics.reach(player: Player, name: string)
	local visit = visitOf(player)
	local index = table.find(Config.FirstVisit, name)
	if not visit or not index then
		return
	end
	visit.reached[index] = true
	while visit.reached[visit.step + 1] do
		visit.step += 1
		send("LogOnboardingFunnelStepEvent", player, visit.step, Config.FirstVisit[visit.step])
	end
end

function Analytics.begin(player: Player, funnel: string, about: string?)
	local visit = visitOf(player)
	if visit then
		local run = { id = HttpService:GenerateGUID(false), step = 1, at = os.clock() }
		visit.runs[funnel] = run
		send("LogFunnelStepEvent", player, funnel, run.id, 1, Config.Funnels[funnel][1], fieldsFrom(about))
	end
end

function Analytics.step(player: Player, funnel: string, name: string)
	local visit = visitOf(player)
	local run = visit and visit.runs[funnel]
	local index = table.find(Config.Funnels[funnel], name)
	if run and index == run.step + 1 then
		run.step = index
		run.at = os.clock()
		send("LogFunnelStepEvent", player, funnel, run.id, index, name)
	end
end

function Analytics.event(player: Player, name: string, value: number, about: string?)
	send("LogCustomEvent", player, name, value, fieldsFrom(about))
end

function Analytics.cash(player: Player, amount: number, balance: number, kind: string, item: string)
	send(
		"LogEconomyEvent",
		player,
		if amount > 0 then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink,
		Config.Currency,
		math.abs(amount),
		balance,
		kind,
		item
	)
end

function Analytics.bought(player: Player)
	Analytics.reach(player, "Bought Something")
	local visit = visitOf(player)
	local run = visit and visit.runs.Shop
	if run and os.clock() - run.at < Config.BoughtWithin then
		Analytics.step(player, "Shop", "Bought")
	end
end

function Analytics.count(player: Player, stat: string, amount: number)
	local info = Config.Stats[stat]
	local visit = info and visitOf(player)
	if not visit then
		return
	end
	local before = visit.totals[stat] or 0
	local total = before + amount
	visit.totals[stat] = total
	if info.Try and before < info.From and total >= info.From then
		visit.tried += 1
		Analytics.reach(player, "Tried Something")
		if visit.tried >= Config.ThingsToTry then
			Analytics.reach(player, "Tried Three Things")
		end
	end
end

function Analytics.entered(player: Player)
	local visit = visitOf(player)
	if visit and not visit.reached[2] then
		Analytics.reach(player, "Walked In")
		Analytics.event(player, "SecondsToGetIn", math.round(os.clock() - visit.joinedAt))
	end
end

local function leave(player: Player)
	local visit = visits[player]
	visits[player] = nil
	if not visit then
		return
	end
	for stat, total in visit.totals do
		local info = Config.Stats[stat]
		if total >= info.From then
			Analytics.event(player, "VisitTotal", math.max(1, math.round(total / (info.Per or 1))), info.Name)
		end
	end
end

local function join(player: Player)
	Analytics.reach(player, "Joined")
end

Players.PlayerAdded:Connect(join)
for _, player in Players:GetPlayers() do
	task.spawn(join, player)
end
Players.PlayerRemoving:Connect(leave)

return Analytics
