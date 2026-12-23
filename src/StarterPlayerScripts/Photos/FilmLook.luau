local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos")).Film

local FilmLook = {}

local function add(class: string, properties: { [string]: any }): Instance
	local effect = Instance.new(class) :: any
	effect.Name = "PhotoFilm"
	for property, value in properties do
		effect[property] = value
	end
	effect.Parent = Lighting
	return effect
end

function FilmLook.start(): () -> ()
	local effects = {
		add("BloomEffect", Config.bloom),
		add("BlurEffect", Config.blur),
		add("ColorCorrectionEffect", Config.colour),
	}
	return function()
		for _, effect in effects do
			effect:Destroy()
		end
	end
end

return FilmLook
