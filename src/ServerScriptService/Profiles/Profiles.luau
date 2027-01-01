local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Analytics = require(script.Parent.Analytics)
local Config = require(ReplicatedStorage.Config.Profiles)
local LoadGate = require(script.Parent.LoadGate)

local STORE_NAME = "PlayerProfiles_v1"
local STUDIO_SCOPE = "studio"
local LIVE_SCOPE = "global"
local SCHEMA_VERSION = 1

local Saving = Config.Saving

export type Comment = { id: number, by: number, at: number, text: string }
export type SavedCamera = { look: string, shots: number, away: boolean? }
export type Wear = { pieces: { any }, waiting: { [string]: any }? }
export type Party = { away: { [string]: boolean }, signs: { [string]: any }, wanted: { [string]: string } }
export type Quest = { id: string, from: number, claimed: boolean }
export type Goals = { day: number, quests: { Quest }, claimed: { [string]: number } }
export type Gifts = { day: number, given: number, taken: number }
export type Data = {
	schemaVersion: number,
	since: number,
	stats: { [string]: number },
	drinks: { [string]: number },
	bio: string,
	votes: { [string]: number },
	comments: { Comment },
	lastComment: number,
	receipts: { string },
	cash: number,
	cashDay: number,
	loginStreak: number,
	goals: Goals,
	cameras: { SavedCamera },
	cameraGift: boolean,
	partyItems: { [string]: number },
	party: Party,
	wear: Wear,
	title: string,
	invitedBy: number,
	gifts: Gifts,
}
export type Session = {
	data: Data,
	loaded: boolean,
	failed: boolean,
	saving: boolean,
}

local Profiles = {}

local store = DataStoreService:GetDataStore(STORE_NAME, if RunService:IsStudio() then STUDIO_SCOPE else LIVE_SCOPE)
local serverId = if game.JobId ~= "" then game.JobId else "studio"
local sessions: { [Player]: Session } = {}

local function keyFor(player: Player): string
	return "u_" .. player.UserId
end

local function blank(): Data
	return {
		schemaVersion = SCHEMA_VERSION,
		since = os.time(),
		stats = {},
		drinks = {},
		bio = "",
		votes = {},
		comments = {},
		lastComment = 0,
		receipts = {},
		cash = 0,
		cashDay = 0,
		loginStreak = 0,
		goals = { day = 0, quests = {}, claimed = {} },
		cameras = {},
		cameraGift = false,
		partyItems = {},
		party = { away = {}, signs = {}, wanted = {} },
		wear = { pieces = {}, waiting = {} },
		title = "",
		invitedBy = 0,
		gifts = { day = 0, given = 0, taken = 0 },
	}
end

local function reconcile(saved: any): Data
	local data = blank() :: any
	for key, default in data do
		if type(saved[key]) == type(default) then
			data[key] = saved[key]
		end
	end
	data.schemaVersion = SCHEMA_VERSION
	return data
end

local function addAll(into: { [string]: number }, from: { [string]: number })
	for key, amount in from do
		into[key] = (into[key] or 0) + amount
	end
end

local function claim(player: Player, force: boolean): (boolean, any)
	local busy = false
	local ok, result = pcall(function()
		return store:UpdateAsync(keyFor(player), function(old: any)
			busy = false
			local value = if type(old) == "table" then old else {}
			local lock = value.lock
			local held = type(lock) == "table" and lock.id ~= serverId and os.time() - lock.at < Saving.LockSeconds
			if held and not force then
				busy = true
				return nil
			end
			value.lock = { id = serverId, at = os.time() }
			return value, { player.UserId }
		end)
	end)
	if not ok then
		warn(`[Profiles] Load failed for {player.UserId}: {result}`)
		return false, nil
	end
	return not busy, result
end

local writing = 0

local function write(player: Player, session: Session, release: boolean): boolean
	if not session.loaded then
		return false
	end
	writing += 1
	while session.saving do
		task.wait()
	end
	session.saving = true
	local data = session.data
	local ok, saved = pcall(function()
		return store:UpdateAsync(keyFor(player), function(old: any)
			local lock = if type(old) == "table" then old.lock else nil
			if type(lock) ~= "table" or lock.id ~= serverId then
				return nil
			end
			local value = table.clone(data) :: any
			value.lock = if release then nil else { id = serverId, at = os.time() }
			return value, { player.UserId }
		end)
	end)
	session.saving = false
	writing -= 1
	if not ok then
		warn(`[Profiles] Save failed for {player.UserId}: {saved}`)
	end
	return ok and saved ~= nil
end

local function load(player: Player)
	if sessions[player] then
		return
	end
	local session: Session = { data = blank(), loaded = false, failed = false, saving = false }
	sessions[player] = session
	for attempt = 1, Saving.LoadAttempts do
		local ok, saved = claim(player, attempt == Saving.LoadAttempts)
		if ok then
			local early = session.data
			local data = reconcile(saved)
			addAll(data.stats, early.stats)
			addAll(data.drinks, early.drinks)
			data.stats.Visits = (data.stats.Visits or 0) + 1
			session.data = data
			session.loaded = true
			break
		end
		task.wait(Saving.RetrySeconds)
		if sessions[player] ~= session then
			return
		end
	end
	session.failed = not session.loaded
	if session.failed then
		LoadGate.open(player)
	else
		LoadGate.done(player, "Profile")
	end
	if session.loaded and not player.Parent then
		sessions[player] = nil
		write(player, session, true)
	end
end

function Profiles.get(player: Player): Session?
	return sessions[player]
end

function Profiles.add(player: Player, stat: string, amount: number)
	local session = sessions[player]
	if session then
		local stats = session.data.stats
		stats[stat] = (stats[stat] or 0) + amount
		Analytics.count(player, stat, amount)
	end
end

local function loadedData(player: Player): Data?
	local session = sessions[player]
	return if session and session.loaded then session.data else nil
end

function Profiles.cashOf(player: Player): number?
	local data = loadedData(player)
	return data and data.cash
end

function Profiles.changeCash(player: Player, amount: number): number?
	local data = loadedData(player)
	if not data or data.cash + amount < 0 then
		return nil
	end
	data.cash += amount
	return data.cash
end

function Profiles.giftsOf(player: Player, day: number): Gifts?
	local data = loadedData(player)
	if data and data.gifts.day ~= day then
		data.gifts = { day = day, given = 0, taken = 0 }
	end
	return data and data.gifts
end

function Profiles.loginOf(player: Player, day: number): (number?, boolean)
	local data = loadedData(player)
	if not data then
		return nil, false
	end
	return if data.cashDay >= day - 1 then data.loginStreak else 0, data.cashDay < day
end

function Profiles.claimDay(player: Player, day: number): number?
	local data = loadedData(player)
	local streak, ready = Profiles.loginOf(player, day)
	if not data or not streak or not ready then
		return nil
	end
	data.cashDay = day
	data.loginStreak = streak + 1
	data.stats.BestStreak = math.max(data.stats.BestStreak or 0, data.loginStreak)
	return data.loginStreak
end

function Profiles.goalsOf(player: Player): Goals?
	local data = loadedData(player)
	return data and data.goals
end

function Profiles.statsOf(player: Player): { [string]: number }?
	local data = loadedData(player)
	return data and data.stats
end

function Profiles.isLoaded(player: Player): boolean
	return loadedData(player) ~= nil
end

function Profiles.camerasOf(player: Player): { SavedCamera }?
	local data = loadedData(player)
	return data and data.cameras
end

function Profiles.setCameras(player: Player, cameras: { SavedCamera })
	local data = loadedData(player)
	if data then
		data.cameras = cameras
	end
end

function Profiles.partyItemsOf(player: Player): { [string]: number }?
	local data = loadedData(player)
	return data and data.partyItems
end

function Profiles.partyOf(player: Player): Party?
	local data = loadedData(player)
	return data and data.party
end

function Profiles.wearOf(player: Player): Wear?
	local data = loadedData(player)
	return data and data.wear
end

function Profiles.titleOf(player: Player): string?
	local data = loadedData(player)
	return data and data.title
end

function Profiles.setTitle(player: Player, title: string)
	local data = loadedData(player)
	if data then
		data.title = title
	end
end

function Profiles.save(player: Player)
	local session = sessions[player]
	if session then
		write(player, session, false)
	end
end

function Profiles.claimCameraGift(player: Player): boolean
	local data = loadedData(player)
	if not data or data.cameraGift then
		return false
	end
	data.cameraGift = true
	return true
end

function Profiles.markInvited(player: Player, inviterId: number): boolean
	local data = loadedData(player)
	if not data or data.invitedBy ~= 0 then
		return false
	end
	data.invitedBy = inviterId
	return true
end

function Profiles.hasReceipt(player: Player, receiptId: string): boolean
	local data = loadedData(player)
	return data ~= nil and table.find(data.receipts, receiptId) ~= nil
end

function Profiles.addReceipt(player: Player, stat: string, amount: number, receiptId: string): boolean
	local session = sessions[player]
	if not session or not session.loaded then
		return false
	end
	local receipts = session.data.receipts
	if not table.find(receipts, receiptId) then
		table.insert(receipts, receiptId)
		if #receipts > Config.Tips.ReceiptsKept then
			table.remove(receipts, 1)
		end
		Profiles.add(player, stat, amount)
	end
	return write(player, session, false)
end

function Profiles.finishDrink(player: Player, drink: string?)
	Profiles.add(player, "DrinksFinished", 1)
	local session = sessions[player]
	if session and drink then
		local drinks = session.data.drinks
		drinks[drink] = (drinks[drink] or 0) + 1
	end
end

function Profiles.start()
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		sessions[player] = nil
		if session then
			write(player, session, true)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Saving.EverySeconds * (0.9 + math.random() * 0.2))
			for player, session in table.clone(sessions) do
				task.spawn(write, player, session, false)
			end
		end
	end)
	game:BindToClose(function()
		for player, session in table.clone(sessions) do
			sessions[player] = nil
			task.spawn(write, player, session, true)
		end
		while writing > 0 do
			task.wait()
		end
	end)
end

return Profiles
