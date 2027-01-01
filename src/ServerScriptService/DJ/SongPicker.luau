--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.DJ).AutoDJ.Pick

local DOUBLE_TIME = 1.5
local JOINERS = { " & ", " x ", " feat%. " }

type Track = { id: string, name: string, bpm: number?, key: string? }

local SongPicker = {}

local random = Random.new()
local artistsByTrack: { [Track]: { [string]: boolean } } = {}

local function artistsOf(track: Track): { [string]: boolean }
	local known = artistsByTrack[track]
	if known then
		return known
	end
	local name = string.lower(track.name)
	local credit = string.match(name, "^(.-) %- ") or name
	local guest = string.match(name, "%(feat%. ([^)]+)%)")
	local listed = if guest then `{credit},{guest}` else credit
	for _, joiner in JOINERS do
		listed = string.gsub(listed, joiner, ",")
	end
	local artists = {}
	for _, artist in string.split(listed, ",") do
		artists[string.match(artist, "^%s*(.-)%s*$") :: string] = true
	end
	artistsByTrack[track] = artists
	return artists
end

local function shareArtist(a: Track, b: Track): boolean
	local others = artistsOf(b)
	for artist in artistsOf(a) do
		if others[artist] then
			return true
		end
	end
	return false
end

local function readKey(key: string?): (number?, string?)
	local number, letter = string.match(key or "", "^(%d+)([ABab])$")
	return tonumber(number), if letter then string.upper(letter) else nil
end

local function keyFit(a: string?, b: string?): number
	local numberA, letterA = readKey(a)
	local numberB, letterB = readKey(b)
	if not numberA or not numberB then
		return Config.UnknownFit
	end
	local apart = math.abs(numberA - numberB)
	apart = math.min(apart, 12 - apart)
	if apart == 0 then
		return if letterA == letterB then 1 else 0.8
	elseif letterA == letterB and apart <= 2 then
		return if apart == 1 then 0.8 else 0.4
	end
	return 0.1
end

local function tempoFit(a: number?, b: number?): number
	if not a or not b or a <= 0 or b <= 0 then
		return Config.UnknownFit
	end
	local high, low = math.max(a, b), math.min(a, b)
	while high / low > DOUBLE_TIME do
		high /= 2
	end
	return math.clamp(1 - math.abs(high - low) / Config.WidestBpmGap, 0, 1)
end

local function weigh(track: Track, playing: Track?, lately: { Track }): number
	local weight = 1
	if playing then
		local fit = tempoFit(track.bpm, playing.bpm) * Config.TempoShare
			+ keyFit(track.key, playing.key) * (1 - Config.TempoShare)
		weight = math.max(fit, Config.LeastFit) ^ Config.Strictness
	end
	for _, other in lately do
		if shareArtist(track, other) then
			return weight * Config.SameArtist
		end
	end
	return weight
end

function SongPicker.pick(library: { Track }, choices: { number }, playing: Track?, lately: { Track }): number?
	local weights, total = {}, 0
	for place, index in choices do
		local weight = weigh(library[index], playing, lately)
		weights[place] = weight
		total += weight
	end
	local mark = random:NextNumber() * total
	for place, index in choices do
		mark -= weights[place]
		if mark <= 0 then
			return index
		end
	end
	return choices[#choices]
end

return SongPicker
