--!strict
local CHUNK_SECONDS = 10
local SAMPLES_PER_SECOND = 32
local MAX_ACTIVE_JOBS = 1
local REST_SECONDS = 0.1
local READY_TIMEOUT_SECONDS = 12
local READY_POLL_SECONDS = 0.05

export type Entry = {
	assetId: string,
	priority: number,
	focusTime: number,
	duration: number,
	chunkCount: number,
	samples: { [number]: number },
	chunkState: { [number]: "loading" | "loaded" },
	loadedCount: number,
	failed: boolean,
	version: number,
	player: AudioPlayer?,
	preparing: boolean,
	activeJobs: number,
}

local Waveforms = {}

Waveforms.SamplesPerSecond = SAMPLES_PER_SECOND
Waveforms.DeckPriority = 0
Waveforms.LibraryPriority = 1

local entries: { [string]: Entry } = {}
local activeJobs = 0
local container: Folder? = nil

local function playerContainer(): Folder
	if container then
		return container
	end
	local folder = Instance.new("Folder")
	folder.Name = "WaveformPlayers"
	folder.Parent = script
	container = folder
	return folder
end

local function isComplete(entry: Entry): boolean
	return entry.failed or (entry.chunkCount > 0 and entry.loadedCount >= entry.chunkCount)
end

local function releasePlayer(entry: Entry)
	if entry.player and entry.activeJobs == 0 and isComplete(entry) then
		entry.player:Destroy()
		entry.player = nil
	end
end

local function nextChunk(entry: Entry): number?
	local focus = math.clamp(math.floor(entry.focusTime / CHUNK_SECONDS), 0, entry.chunkCount - 1)
	for distance = 0, entry.chunkCount do
		for _, chunk in { focus + distance, focus - distance } do
			if chunk >= 0 and chunk < entry.chunkCount and entry.chunkState[chunk] == nil then
				return chunk
			end
		end
	end
	return nil
end

local function pickJob(): (Entry?, number?)
	local best: Entry? = nil
	for _, entry in entries do
		if isComplete(entry) or entry.preparing then
			continue
		end
		local ready = entry.player ~= nil and entry.chunkCount > 0
		if ready and nextChunk(entry) == nil then
			continue
		end
		if
			best == nil
			or entry.priority < best.priority
			or (entry.priority == best.priority and entry.player ~= nil and best.player == nil)
		then
			best = entry
		end
	end
	if best and best.player and best.chunkCount > 0 then
		return best, nextChunk(best)
	end
	return best, nil
end

local pump: () -> ()

local function prepare(entry: Entry)
	entry.preparing = true
	local player = Instance.new("AudioPlayer")
	player.Name = "Waveform"
	player.AssetId = entry.assetId
	player.Parent = playerContainer()
	local started = os.clock()
	while (not player.IsReady or player.TimeLength <= 0) and os.clock() - started < READY_TIMEOUT_SECONDS do
		task.wait(READY_POLL_SECONDS)
	end
	entry.preparing = false
	if not player.IsReady or player.TimeLength <= 0 then
		player:Destroy()
		entry.failed = true
		entry.version += 1
		return
	end
	entry.player = player
	entry.duration = player.TimeLength
	entry.chunkCount = math.ceil(player.TimeLength / CHUNK_SECONDS)
	entry.version += 1
end

local function loadChunk(entry: Entry, chunk: number)
	local player = entry.player
	if not player then
		return
	end
	entry.chunkState[chunk] = "loading"
	entry.activeJobs += 1
	local startTime = chunk * CHUNK_SECONDS
	local length = math.min(CHUNK_SECONDS, entry.duration - startTime)
	local ok, result = pcall(function()
		return player:GetWaveformAsync(
			NumberRange.new(startTime, startTime + length),
			math.max(1, math.ceil(length * SAMPLES_PER_SECOND))
		)
	end)
	entry.activeJobs -= 1
	entry.chunkState[chunk] = "loaded"
	entry.loadedCount += 1
	if ok and type(result) == "table" then
		local base = chunk * CHUNK_SECONDS * SAMPLES_PER_SECOND
		for index, value in result do
			entry.samples[base + index] = value
		end
	end
	entry.version += 1
	releasePlayer(entry)
end

pump = function()
	while activeJobs < MAX_ACTIVE_JOBS do
		local entry, chunk = pickJob()
		if not entry then
			return
		end
		activeJobs += 1
		task.spawn(function()
			if chunk then
				loadChunk(entry, chunk)
			else
				prepare(entry)
			end
			task.wait(REST_SECONDS)
			activeJobs -= 1
			pump()
		end)
	end
end

function Waveforms.request(assetId: string, priority: number, focusTime: number)
	if assetId == "" then
		return
	end
	local entry = entries[assetId]
	if not entry then
		entry = {
			assetId = assetId,
			priority = priority,
			focusTime = focusTime,
			duration = 0,
			chunkCount = 0,
			samples = {},
			chunkState = {},
			loadedCount = 0,
			failed = false,
			version = 0,
			player = nil,
			preparing = false,
			activeJobs = 0,
		}
		entries[assetId] = entry
	else
		entry.priority = math.min(entry.priority, priority)
		if priority <= entry.priority then
			entry.focusTime = focusTime
		end
	end
	pump()
end

function Waveforms.get(assetId: string): Entry?
	return entries[assetId]
end

function Waveforms.isComplete(entry: Entry): boolean
	return isComplete(entry)
end

return Waveforms
