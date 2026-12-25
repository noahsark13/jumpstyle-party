local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Looks = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PhotoLooks")).Looks

local CLASSES = { bloom = "BloomEffect", blur = "BlurEffect", colour = "ColorCorrectionEffect" }

local FilmLook = {}

local shown: string? = nil
local live: { Instance } = {}

local function add(class: string, properties: { [string]: any }): Instance
	local effect = Instance.new(class) :: any
	effect.Name = "PhotoFilm"
	for property, value in properties do
		effect[property] = value
	end
	effect.Parent = Lighting
	return effect
end

function FilmLook.show(id: string?)
	if id == shown then
		return
	end
	shown = id
	for _, effect in live do
		effect:Destroy()
	end
	table.clear(live)
	local effects = id and Looks[id].Effects
	if effects then
		for name, properties in effects do
			table.insert(live, add(CLASSES[name], properties))
		end
	end
end

return FilmLook
