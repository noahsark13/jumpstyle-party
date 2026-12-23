local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config.Reports)

local STORE_NAME = "Reports_v1"
local QUEUE_KEY = "queue"
local STUDIO_SCOPE = "studio"
local LIVE_SCOPE = "global"

export type Post = {
	key: string,
	kind: "Comment" | "Photo",
	id: string,
	by: number,
	text: string,
	image: number?,
	at: number,
	reporters: { number },
}
type Visit = { hidden: { string }, loaded: boolean, sent: number, sentAt: number }

local Reports = {}

local removedSignal = Instance.new("BindableEvent")
Reports.Removed = removedSignal.Event

local store = DataStoreService:GetDataStore(STORE_NAME, if RunService:IsStudio() then STUDIO_SCOPE else LIVE_SCOPE)
local visits: { [Player]: Visit } = {}
local queue: { Post } = {}
local removed: { [string]: number } = {}

local function hiddenKey(player: Player): string
	return "u_" .. player.UserId
end

local function read(saved: any): { posts: { Post }, removed: { [string]: number } }
	local value = if type(saved) == "table" then saved else {}
	return {
		posts = if type(value.posts) == "table" then value.posts else {},
		removed = if type(value.removed) == "table" then value.removed else {},
	}
end

local function accept(saved: any)
	local value = read(saved)
	local before = removed
	queue = value.posts
	removed = value.removed
	for key in removed do
		if not before[key] then
			removedSignal:Fire(key)
		end
	end
end

local function update(transform: (any) -> boolean): boolean
	local ok, result = pcall(function()
		return store:UpdateAsync(QUEUE_KEY, function(old: any)
			local value = read(old)
			return if transform(value) then value else nil
		end)
	end)
	if not ok then
		warn(`[Reports] Save failed: {result}`)
		return false
	elseif result then
		accept(result)
	end
	return result ~= nil
end

local function trimRemoved(list: { [string]: number })
	local count, oldest = 0, nil
	for key, at in list do
		count += 1
		if not oldest or at < list[oldest] then
			oldest = key
		end
	end
	if count > Config.RemovedMost and oldest then
		list[oldest] = nil
	end
end

local function mergeHidden(into: { string }, from: any): { string }
	if type(from) == "table" then
		for _, key in from do
			if not table.find(into, key) then
				table.insert(into, key)
			end
		end
	end
	while #into > Config.HiddenMost do
		table.remove(into, 1)
	end
	return into
end

local function saveHidden(player: Player, key: string)
	local ok, problem = pcall(function()
		store:UpdateAsync(hiddenKey(player), function(old: any)
			return mergeHidden(mergeHidden({}, old), { key })
		end)
	end)
	if not ok then
		warn(`[Reports] Hidden list failed for {player.UserId}: {problem}`)
	end
end

local function load(player: Player)
	if visits[player] then
		return
	end
	local visit: Visit = { hidden = {}, loaded = false, sent = 0, sentAt = -math.huge }
	visits[player] = visit
	local ok, saved = pcall(function()
		return store:GetAsync(hiddenKey(player))
	end)
	if ok then
		mergeHidden(visit.hidden, saved)
	else
		warn(`[Reports] Hidden list load failed for {player.UserId}: {saved}`)
	end
	visit.loaded = true
end

function Reports.commentKey(ownerId: number, commentId: number): string
	return `C_{ownerId}_{commentId}`
end

function Reports.photoKey(photoId: string): string
	return `P_{photoId}`
end

function Reports.isRemoved(key: string): boolean
	return removed[key] ~= nil
end

function Reports.hides(player: Player, key: string): boolean
	local visit = visits[player]
	return removed[key] ~= nil or (visit ~= nil and table.find(visit.hidden, key) ~= nil)
end

function Reports.hiddenBy(player: Player): { string }
	local deadline = os.clock() + Config.LoadWaitSeconds
	while player.Parent and os.clock() < deadline and not (visits[player] and visits[player].loaded) do
		task.wait(0.2)
	end
	return if visits[player] then visits[player].hidden else {}
end

function Reports.add(player: Player, post: Post): string?
	local visit = visits[player]
	if not visit or os.clock() - visit.sentAt < Config.GapSeconds then
		return "slow"
	elseif visit.sent >= Config.MostPerVisit then
		return "most"
	elseif Reports.hides(player, post.key) then
		return "gone"
	end
	visit.sentAt = os.clock()
	local saved = update(function(value)
		if value.removed[post.key] then
			return true
		end
		for _, other in value.posts do
			if other.key == post.key then
				if not table.find(other.reporters, player.UserId) then
					table.insert(other.reporters, player.UserId)
				end
				return true
			end
		end
		post.reporters = { player.UserId }
		table.insert(value.posts, post)
		if #value.posts > Config.QueueMost then
			table.remove(value.posts, 1)
		end
		return true
	end)
	if not saved then
		return "failed"
	end
	visit.sent += 1
	table.insert(visit.hidden, post.key)
	task.spawn(saveHidden, player, post.key)
	return nil
end

function Reports.decide(key: string, remove: boolean): Post?
	local decided: Post? = nil
	update(function(value)
		decided = nil
		for index, post in value.posts do
			if post.key == key then
				decided = table.remove(value.posts, index)
				if remove then
					value.removed[key] = os.time()
					trimRemoved(value.removed)
				end
				return true
			end
		end
		return false
	end)
	return decided
end

function Reports.waiting(): { Post }
	local list = table.clone(queue)
	table.sort(list, function(first, second)
		if #first.reporters ~= #second.reporters then
			return #first.reporters > #second.reporters
		end
		return first.at > second.at
	end)
	return list
end

function Reports.start()
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		visits[player] = nil
	end)
	task.spawn(function()
		while true do
			local ok, value = pcall(function()
				return store:GetAsync(QUEUE_KEY)
			end)
			if ok then
				accept(value)
			else
				warn(`[Reports] Load failed: {value}`)
			end
			task.wait(Config.RefreshSeconds)
		end
	end)
end

return Reports
