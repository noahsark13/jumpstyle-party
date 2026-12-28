--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KeysFor = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Doors")).Keys

local Keys = {}

function Keys.fits(player: Player, door: string): boolean
	for _, key in KeysFor[door] do
		if player:GetAttribute(key) == true then
			return true
		end
	end
	return false
end

function Keys.changed(player: Player, door: string, act: () -> ())
	for _, key in KeysFor[door] do
		player:GetAttributeChangedSignal(key):Connect(act)
	end
end

return Keys
