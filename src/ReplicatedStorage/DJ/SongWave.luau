local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).SongWave
local SongLevels = require(script.Parent:WaitForChild("SongLevels"))
local Waveforms = require(script.Parent:WaitForChild("Waveforms"))

local BAR_IDLE = Color3.fromRGB(74, 74, 82)
local DIGITS = 2
local FULL = 99

local SongWave = {}
SongWave.__index = SongWave

function SongWave.new(frame: Frame)
	local bars = {}
	for _, bar in frame:GetChildren() do
		if bar:IsA("Frame") then
			table.insert(bars, bar)
		end
	end
	table.sort(bars, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	return setmetatable({ bars = bars, levels = {}, assetId = nil :: string?, loaded = false }, SongWave)
end

local function savedLevels(saved: string, barCount: number): { number }
	local levels = {}
	local savedCount = #saved // DIGITS
	for index = 1, barCount do
		local from = math.floor((index - 1) / barCount * savedCount) * DIGITS + 1
		levels[index] = tonumber(string.sub(saved, from, from + DIGITS - 1)) / FULL
	end
	return levels
end

function SongWave.isSaved(assetId: string): boolean
	return SongLevels[assetId] ~= nil
end

local function measureLevels(entry, barCount: number): { number }
	local levels = {}
	local total = math.ceil(entry.duration * Waveforms.SamplesPerSecond)
	local quietest, loudest = math.huge, 0
	for index = 1, barCount do
		local first = math.floor((index - 1) / barCount * total) + 1
		local last = math.floor(index / barCount * total)
		local sum, count = 0, 0
		for sample = first, last do
			local value = entry.samples[sample]
			if value then
				sum += math.abs(value)
				count += 1
			end
		end
		if count > 0 then
			local level = sum / count
			levels[index] = level
			quietest = math.min(quietest, level)
			loudest = math.max(loudest, level)
		end
	end
	local floor = quietest * Config.QuietFloor
	local range = math.max(loudest - floor, 1e-4)
	for index, level in levels do
		levels[index] = (level - floor) / range
	end
	return levels
end

function SongWave.load(self, assetId: string): boolean
	local saved = SongLevels[assetId]
	local entry = Waveforms.get(assetId)
	local loaded = saved ~= nil or (entry ~= nil and entry.duration > 0 and Waveforms.isComplete(entry))
	if assetId == self.assetId and loaded == self.loaded then
		return false
	end
	self.assetId = assetId
	self.loaded = loaded
	if saved then
		self.levels = savedLevels(saved, #self.bars)
	else
		self.levels = if loaded then measureLevels(entry, #self.bars) else {}
	end
	return true
end

function SongWave.draw(self, deckPlayer: AudioPlayer, accent: Color3)
	local changed = self:load(deckPlayer.AssetId)
	local duration = deckPlayer.TimeLength
	local progress = if duration > 0 then math.clamp(deckPlayer.TimePosition / duration, 0, 1) else 0
	local playhead = progress * #self.bars
	for index, bar in self.bars do
		bar.BackgroundColor3 = BAR_IDLE:Lerp(accent, math.clamp(playhead - index + 1, 0, 1))
		if changed then
			local level = self.levels[index] or 0
			local height = Config.RestHeight + (1 - Config.RestHeight) * level
			bar.Size = UDim2.new(bar.Size.X, UDim.new(height, 0))
		end
	end
end

return SongWave
