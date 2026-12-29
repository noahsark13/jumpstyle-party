local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Config.Photos).Album
local LoadGate = require(ServerScriptService.Profiles.LoadGate)
local Snapshot = require(script.Parent.Snapshot)

type Record = Snapshot.Record
type Update = { id: string, image: number?, back: { any }? }
type Change = { add: Record?, remove: string?, update: Update? }
type Session = { photos: { Record }, pending: { Change }, saving: boolean }

local STORE_NAME = "PlayerPhotos_v1"
local STUDIO_SCOPE = "studio"
local LIVE_SCOPE = "global"

local Albums = {}

local store = DataStoreService:GetDataStore(STORE_NAME, if RunService:IsStudio() then STUDIO_SCOPE else LIVE_SCOPE)
local sessions: { [Player]: Session } = {}
local loaded = Instance.new("BindableEvent")

Albums.Loaded = loaded.Event

local function indexOf(photos: { Record }, id: string): number?
	for index, photo in photos do
		if photo.id == id then
			return index
		end
	end
	return nil
end

local function apply(photos: { Record }, changes: { Change })
	for _, change in changes do
		local update = change.update
		local id = if change.add then change.add.id elseif update then update.id else change.remove :: string
		local index = indexOf(photos, id)
		if change.add and not index then
			table.insert(photos, change.add)
		elseif update and index then
			photos[index].image = update.image or photos[index].image
			photos[index].back = update.back or photos[index].back
		elseif change.remove and index then
			table.remove(photos, index)
		end
	end
end

local function savedPhotos(value: any): { Record }
	return if type(value) == "table" and type(value.photos) == "table" then value.photos else {}
end

local function save(player: Player, session: Session): boolean
	while session.saving do
		task.wait()
	end
	local changes = session.pending
	if #changes == 0 then
		return true
	end
	session.saving = true
	session.pending = {}
	local ok, problem = pcall(function()
		store:UpdateAsync("u_" .. player.UserId, function(old: any)
			local photos = savedPhotos(old)
			apply(photos, changes)
			return { photos = photos }, { player.UserId }
		end)
	end)
	if not ok then
		warn(`[Photos] Album save failed for {player.UserId}: {problem}`)
		session.pending = table.move(session.pending, 1, #session.pending, #changes + 1, changes)
	end
	session.saving = false
	return ok
end

local function saveFully(player: Player, session: Session)
	for _ = 1, Config.SaveAttempts do
		if save(player, session) then
			return
		end
		task.wait(Config.RetrySeconds)
	end
end

local function load(player: Player)
	if sessions[player] then
		return
	end
	local session: Session = { photos = {}, pending = {}, saving = false }
	sessions[player] = session
	for _ = 1, Config.LoadAttempts do
		local ok, value = pcall(function()
			return store:GetAsync("u_" .. player.UserId)
		end)
		if sessions[player] ~= session then
			return
		elseif ok then
			local early = session.photos
			local photos = savedPhotos(value)
			for _, photo in early do
				if not indexOf(photos, photo.id) then
					table.insert(photos, photo)
				end
			end
			apply(photos, session.pending)
			for index = #photos, 1, -1 do
				if not Snapshot.isKept(photos[index]) and not indexOf(early, photos[index].id) then
					local lost = table.remove(photos, index)
					table.insert(session.pending, { remove = lost.id })
				end
			end
			session.photos = photos
			loaded:Fire(player)
			LoadGate.done(player, "Album")
			return
		end
		warn(`[Photos] Album load failed for {player.UserId}: {value}`)
		task.wait(Config.RetrySeconds)
	end
	LoadGate.done(player, "Album")
end

local function change(player: Player, what: Change)
	local session = sessions[player]
	if session then
		apply(session.photos, { what })
		table.insert(session.pending, what)
	end
end

function Albums.add(player: Player, photo: Record)
	change(player, { add = photo })
end

function Albums.remove(player: Player, id: string)
	change(player, { remove = id })
end

function Albums.setImage(id: string, image: number)
	for player in sessions do
		if Albums.get(player, id) then
			change(player, { update = { id = id, image = image } })
		end
	end
end

function Albums.setBack(player: Player, id: string, back: { any })
	change(player, { update = { id = id, back = back } })
end

function Albums.get(player: Player, id: string): Record?
	local session = sessions[player]
	local index = session and indexOf(session.photos, id)
	return if session and index then session.photos[index] else nil
end

function Albums.find(id: string): Record?
	for player in sessions do
		local photo = Albums.get(player, id)
		if photo then
			return photo
		end
	end
	return nil
end

function Albums.ids(player: Player): { string }
	local ids = {}
	local session = sessions[player]
	if session then
		for _, photo in session.photos do
			table.insert(ids, photo.id)
		end
	end
	return ids
end

function Albums.isFull(player: Player): boolean
	local session = sessions[player]
	return not session or #session.photos >= Config.Most
end

function Albums.start()
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		sessions[player] = nil
		if session then
			saveFully(player, session)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Config.SaveSeconds)
			for player, session in table.clone(sessions) do
				task.spawn(save, player, session)
			end
		end
	end)
	game:BindToClose(function()
		local waiting = 0
		for player, session in table.clone(sessions) do
			waiting += 1
			task.spawn(function()
				saveFully(player, session)
				waiting -= 1
			end)
		end
		while waiting > 0 do
			task.wait()
		end
	end)
end

return Albums
