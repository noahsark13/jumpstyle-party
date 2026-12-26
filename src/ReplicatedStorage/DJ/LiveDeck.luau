local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).NowPlaying

local LiveDeck = {}

local function loudness(deckState, crossfade: number): number
	return if deckState.isPlaying then deckState.volume * crossfade else 0
end

function LiveDeck.pick(state, current: number): number
	local levels = { loudness(state.deck1, 1 - state.xfPos), loudness(state.deck2, state.xfPos) }
	local other = 3 - current
	return if levels[other] > levels[current] + Config.SwitchMargin then other else current
end

return LiveDeck
