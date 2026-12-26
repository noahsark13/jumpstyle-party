local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Dances"))

type Look = { at: number, dancing: boolean }

local DanceSpotter = {}

local looks: { [Model]: Look } = {}

local slotById: { [string]: number } = {}
for index, slot in Config.Slots do
	slotById[tostring(slot.Id)] = index
end

function DanceSpotter.of(character: Model?): (number?, AnimationTrack?)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil, nil
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		local animation = track.Animation
		local id = animation and string.match(animation.AnimationId, "%d+")
		local index = id and slotById[id]
		if index and track.IsPlaying then
			return index, track
		end
	end
	return nil, nil
end

function DanceSpotter.isDancing(character: Model): boolean
	local now = os.clock()
	local look = looks[character]
	if not look then
		look = { at = -math.huge, dancing = false }
		looks[character] = look
		character.Destroying:Once(function()
			looks[character] = nil
		end)
	end
	if now - look.at >= Config.LookSeconds then
		look.at = now
		look.dancing = DanceSpotter.of(character) ~= nil
	end
	return look.dancing
end

return DanceSpotter
