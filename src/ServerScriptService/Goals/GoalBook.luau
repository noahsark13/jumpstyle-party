local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Config.Goals)
local Profiles = require(ServerScriptService.Profiles.Profiles)

local DAY_SECONDS = 86400

type Quest = { id: string, from: number, claimed: boolean }

local GoalBook = {}

local function today(): number
	return os.time() // DAY_SECONDS
end

local function total(stats: { [string]: number }, names: { string }): number
	local sum = 0
	for _, name in names do
		sum += stats[name] or 0
	end
	return math.floor(sum)
end

local function pick(userId: number, day: number, stats: { [string]: number }): { Quest }
	local random = Random.new(userId + day * 7919)
	local pool = table.clone(Config.Quests.Order)
	random:Shuffle(pool)
	local quests: { Quest }, kinds = {}, {}
	for _, id in pool do
		local info = Config.Quests[id]
		if #quests < Config.QuestsPerDay and not kinds[info.Kind] then
			kinds[info.Kind] = true
			table.insert(quests, { id = id, from = total(stats, info.Stats), claimed = false })
		end
	end
	return quests
end

local function areKnown(quests: { Quest }): boolean
	for _, quest in quests do
		if not Config.Quests[quest.id] then
			return false
		end
	end
	return #quests == Config.QuestsPerDay
end

local function questsOf(player: Player): { Quest }?
	local goals, stats = Profiles.goalsOf(player), Profiles.statsOf(player)
	if not goals or not stats then
		return nil
	end
	local day = today()
	if goals.day ~= day or not areKnown(goals.quests) then
		goals.day = day
		goals.quests = pick(player.UserId, day, stats)
	end
	return goals.quests
end

function GoalBook.state(player: Player): any
	local quests, stats = questsOf(player), Profiles.statsOf(player)
	local goals = Profiles.goalsOf(player)
	local streak, ready = Profiles.loginOf(player, today())
	if not quests or not stats or not goals or not streak then
		return nil
	end
	local list = {}
	for index, quest in quests do
		local info = Config.Quests[quest.id]
		local have = math.min(total(stats, info.Stats) - quest.from, info.Goal)
		list[index] = { id = quest.id, have = have, claimed = quest.claimed }
	end
	local achievements = {}
	for _, id in Config.Achievements.Order do
		achievements[id] = { have = total(stats, Config.Achievements[id].Stats), claimed = goals.claimed[id] or 0 }
	end
	return { streak = streak, ready = ready, quests = list, achievements = achievements }
end

function GoalBook.claimLogin(player: Player): (number?, string?)
	local streak = Profiles.claimDay(player, today())
	if not streak then
		return nil, nil
	end
	return Config.Login[(streak - 1) % #Config.Login + 1], string.format(Config.PayText.Login, streak)
end

function GoalBook.claimQuest(player: Player, index: any): (number?, string?)
	local quests, stats = questsOf(player), Profiles.statsOf(player)
	local quest = quests and quests[index]
	if not quest or not stats or quest.claimed then
		return nil, nil
	end
	local info = Config.Quests[quest.id]
	if total(stats, info.Stats) - quest.from < info.Goal then
		return nil, nil
	end
	quest.claimed = true
	return info.Cash, Config.PayText.Quest
end

function GoalBook.claimAchievement(player: Player, id: any): (number?, string?)
	local goals, stats = Profiles.goalsOf(player), Profiles.statsOf(player)
	if not goals or not stats or not table.find(Config.Achievements.Order, id) then
		return nil, nil
	end
	local info = Config.Achievements[id]
	local claimed = goals.claimed[id] or 0
	local tier = info.Tiers[claimed + 1]
	if not tier or total(stats, info.Stats) < tier[1] then
		return nil, nil
	end
	goals.claimed[id] = claimed + 1
	return tier[2], Config.PayText.Achievement
end

return GoalBook
