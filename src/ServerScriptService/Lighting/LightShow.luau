--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Config.LightShow)
local LightingTypes = require(ReplicatedStorage.Lighting.LightingTypes)
local SongSections = require(ServerScriptService.DJ.SongSections)

type Section = { at: number, mood: string }
type Change = { key: string, value: any }
type Moment = { mood: string, phrase: number, sectionIndex: number, barsLeft: number? }

local BEATS_PER_BAR = 4
local UNMAPPED: { Section } = { { at = 0, mood = "groove" } }

local LightShow = {}

local random = Random.new()
local shownKey: string? = nil
local shownBuildBar: number? = nil
local flashing = false
local palette: string? = nil
local paletteTrack: string? = nil

local paletteIndexes: { [string]: number } = {}
for index, entry in LightingTypes.Palettes do
	paletteIndexes[entry.name] = index
end

local function between(range: { number }): number
	return random:NextNumber(range[1], range[2])
end

local function pickOne(options: { string }): string
	return options[random:NextInteger(1, #options)]
end

local function pickPalette(): string
	local fresh = {}
	for _, name in Config.Palettes do
		if name ~= palette then
			table.insert(fresh, name)
		end
	end
	return pickOne(fresh)
end

local function readMoment(sections: { Section }, position: number, barSeconds: number): Moment
	local index = 1
	for candidate, section in sections do
		if position >= section.at then
			index = candidate
		end
	end
	local section = sections[index]
	local following = sections[index + 1]
	local lookBars = if following then (following.at - section.at) / barSeconds else math.huge
	if following and following.mood == "drop" and section.mood ~= "drop" then
		local sectionBars = (following.at - section.at) / barSeconds
		local buildBars = math.min(Config.Build.Bars, sectionBars / 2)
		local barsLeft = (following.at - position) / barSeconds
		if sectionBars >= Config.Build.LeastSectionBars then
			if barsLeft <= buildBars then
				return { mood = "build", phrase = 0, sectionIndex = index, barsLeft = barsLeft }
			end
			lookBars = sectionBars - buildBars
		end
	end
	local lastPhrase = math.max(0, math.floor((lookBars - Config.LeastPhraseBars) / Config.PhraseBars))
	return {
		mood = section.mood,
		phrase = math.min(math.floor((position - section.at) / barSeconds / Config.PhraseBars), lastPhrase),
		sectionIndex = index,
	}
end

local function addRange(changes: { Change }, key: string, width: number)
	table.insert(changes, { key = key, value = { min = -width, max = width } })
end

local function addEffect(changes: { Change }, effect: string)
	for _, name in LightingTypes.Effects do
		if name ~= effect then
			table.insert(changes, { key = name, value = false })
		end
	end
	if effect ~= "none" then
		table.insert(changes, { key = effect, value = true })
	end
end

local function dropsBefore(sections: { Section }, sectionIndex: number): number
	local count = 0
	for index = 1, sectionIndex - 1 do
		if sections[index].mood == "drop" then
			count += 1
		end
	end
	return count
end

local function composeLook(sections: { Section }, moment: Moment, trackId: string, groups: { string }): { Change }
	local mood = Config.Moods[moment.mood]
	local changes: { Change } = {}
	if palette and not paletteTrack then
		paletteTrack = trackId
	elseif paletteTrack ~= trackId then
		paletteTrack = trackId
		local name = pickPalette()
		palette = name
		table.insert(changes, { key = "paletteIndex", value = paletteIndexes[name] })
	end

	local step = moment.phrase
	if moment.mood == "drop" and moment.phrase > 0 then
		step += dropsBefore(sections, moment.sectionIndex)
	end
	addEffect(changes, mood.Effects[step % #mood.Effects + 1])

	table.insert(changes, { key = "energy", value = mood.Energy })
	table.insert(changes, { key = "speed", value = between(mood.Speed) })
	table.insert(changes, { key = "beamSpread", value = between(mood.BeamSpread) })
	table.insert(changes, { key = "unison", value = random:NextNumber() < mood.UnisonChance })
	table.insert(changes, { key = "smoke", value = mood.Smoke and moment.phrase == 0 })
	table.insert(changes, { key = "bubbles", value = mood.Bubbles and moment.phrase > 0 })
	addRange(changes, "panRange", between(mood.Width))
	addRange(changes, "tiltRange", between(mood.Height))
	table.insert(changes, {
		key = "laser",
		value = { pattern = pickOne(mood.LaserPatterns), spread = between(mood.LaserSpread) },
	})
	for _, name in groups do
		if table.find(Config.FlashOnlyGroups, name) then
			local flash = table.find(Config.FlashGroupMoods, moment.mood) ~= nil
			table.insert(changes, { key = "group", value = { name = name, flash = flash } })
		else
			local on = table.find(mood.GroupsOff, name) == nil
			table.insert(changes, { key = "group", value = { name = name, on = on } })
		end
	end
	if mood.Confetti and moment.phrase == 0 then
		table.insert(changes, { key = "confetti", value = true })
	end
	return changes
end

local function addBuild(changes: { Change }, barsLeft: number)
	local bar = math.ceil(barsLeft)
	if bar ~= shownBuildBar then
		shownBuildBar = bar
		local progress = math.clamp(1 - barsLeft / Config.Build.Bars, 0, 1)
		local speed = Config.Build.SpeedStart + (Config.Build.SpeedEnd - Config.Build.SpeedStart) * progress
		table.insert(changes, { key = "speed", value = speed })
		addRange(
			changes,
			"panRange",
			Config.Build.WidthStart + (Config.Build.WidthEnd - Config.Build.WidthStart) * progress
		)
	end
	if not flashing and barsLeft <= Config.Build.FlashBars then
		flashing = true
		addEffect(changes, "flashAll")
	end
end

function LightShow.Reset(shownPalette: string)
	shownKey = nil
	shownBuildBar = nil
	flashing = false
	palette = shownPalette
	paletteTrack = nil
end

function LightShow.Next(trackId: string, position: number, songBpm: number, groups: { string }): { Change }
	local sections: { Section } = SongSections[trackId] or UNMAPPED
	local moment = readMoment(sections, position, 60 / songBpm * BEATS_PER_BAR)
	local key = table.concat({ trackId, moment.sectionIndex, moment.mood, moment.phrase }, "/")
	local changes: { Change } = {}
	if key ~= shownKey then
		shownKey = key
		shownBuildBar = nil
		flashing = false
		changes = composeLook(sections, moment, trackId, groups)
	end
	if moment.barsLeft then
		addBuild(changes, moment.barsLeft)
	end
	return changes
end

return LightShow
