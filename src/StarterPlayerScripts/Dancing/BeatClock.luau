local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local BeatClock = {}

local bpm: number? = nil
local anchor = 0

ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_Lighting").OnClientEvent:Connect(function(packet)
	if type(packet) == "table" and packet.kind == "state" then
		bpm = packet.bpm
		anchor = packet.beatAnchor
	end
end)

function BeatClock.read(): (number?, number)
	if not bpm then
		return nil, 0
	end
	return bpm, (Workspace:GetServerTimeNow() - anchor) * bpm / 60
end

return BeatClock
