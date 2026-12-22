local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Intro")).StreetLighting

local StreetLighting = {}

function StreetLighting.start()
	local club = {
		ClockTime = Lighting.ClockTime,
		Brightness = Lighting.Brightness,
		Ambient = Lighting.Ambient,
		OutdoorAmbient = Lighting.OutdoorAmbient,
	}
	local air = Instance.new("Atmosphere")
	air.Name = "StreetAir"
	for name, value in Config.Air do
		air[name] = value
	end
	local applied = 0

	local function apply(outdoors: number)
		if outdoors == applied then
			return
		end
		applied = outdoors
		Lighting.ClockTime = if outdoors > 0 then Config.ClockTime else club.ClockTime
		Lighting.Brightness = math.lerp(club.Brightness, Config.Brightness, outdoors)
		Lighting.Ambient = club.Ambient:Lerp(Config.Ambient, outdoors)
		Lighting.OutdoorAmbient = club.OutdoorAmbient:Lerp(Config.OutdoorAmbient, outdoors)
		air.Density = Config.Air.Density * outdoors
		air.Haze = Config.Air.Haze * outdoors
		air.Parent = if outdoors > 0 then Lighting else nil
	end

	local function stop()
		apply(0)
		air:Destroy()
	end

	return { apply = apply, stop = stop }
end

return StreetLighting
