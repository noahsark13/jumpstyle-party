local LightingTypes = {}

LightingTypes.FixtureType = {
	Spotlight = "Spotlight",
	Wash = "Wash",
	Beam = "Beam",
	Laser = "Laser",
	Strobe = "Strobe",
	Smoke = "Smoke",
	Bubbles = "Bubbles",
	Confetti = "Confetti",
	Floor = "Floor",
	Screen = "Screen",
	Flash = "Flash",
	Blinder = "Blinder",
}

LightingTypes.Moving = {
	Spotlight = true,
	Beam = true,
	Laser = true,
	Wash = false,
	Strobe = false,
	Smoke = false,
	Bubbles = false,
	Floor = false,
	Screen = false,
	Flash = false,
	Blinder = false,
}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

LightingTypes.Palettes = {
	{
		name = "Peak Time",
		colors = { rgb(255, 40, 40), rgb(255, 120, 0), rgb(255, 230, 0), rgb(255, 40, 160) },
	},
	{
		name = "Sunset Chill",
		colors = { rgb(255, 120, 40), rgb(255, 60, 120), rgb(150, 40, 200), rgb(60, 80, 220) },
	},
	{
		name = "Laser Storm",
		colors = { rgb(0, 255, 120), rgb(0, 200, 255), rgb(120, 0, 255), rgb(255, 0, 200) },
	},
	{
		name = "Deep Blue",
		colors = { rgb(20, 60, 200), rgb(0, 140, 220), rgb(0, 200, 180), rgb(60, 40, 180) },
	},
	{
		name = "Mono White",
		colors = { rgb(255, 255, 255), rgb(220, 230, 255) },
	},
	{
		name = "Red Alert",
		colors = { rgb(255, 0, 30), rgb(255, 255, 255), rgb(190, 0, 10) },
	},
	{
		name = "Acid",
		colors = { rgb(170, 255, 0), rgb(255, 240, 0), rgb(0, 255, 140) },
	},
	{
		name = "UV",
		colors = { rgb(110, 0, 255), rgb(200, 0, 255), rgb(40, 0, 200), rgb(255, 0, 200) },
	},
	{
		name = "Ice",
		colors = { rgb(255, 255, 255), rgb(150, 220, 255), rgb(0, 190, 255), rgb(170, 170, 255) },
	},
	{
		name = "Miami",
		colors = { rgb(255, 40, 170), rgb(0, 230, 255), rgb(255, 150, 40), rgb(150, 60, 255) },
	},
	{
		name = "Gold",
		colors = { rgb(255, 200, 60), rgb(255, 130, 20), rgb(255, 240, 200), rgb(255, 90, 0) },
	},
	{
		name = "Rainbow",
		colors = {
			rgb(255, 0, 0),
			rgb(255, 140, 0),
			rgb(255, 240, 0),
			rgb(0, 255, 60),
			rgb(0, 200, 255),
			rgb(60, 0, 255),
			rgb(255, 0, 200),
		},
	},
}

LightingTypes.FixtureDefaults = {
	Reactive = true,
	Movable = true,
	Group = "",
	GroupActive = false,
}

function LightingTypes.attr(instance, name)
	local value = instance:GetAttribute(name)
	if value == nil then
		return LightingTypes.FixtureDefaults[name]
	end
	return value
end

function LightingTypes.defaultLaser()
	return {
		pattern = "fan",
		spread = 0.6,
		beamWidth = 0.18,
	}
end

function LightingTypes.defaultControls()
	return {
		paletteIndex = 5,
		energy = 0.8,
		speed = 1.0,
		bpmSync = true,
		unison = false,

		beamSpread = 1,
		haze = 1.5,
		flash = false,

		panMin = -0.7,
		panMax = 0.7,
		tiltMin = -0.5,
		tiltMax = 0.5,

		lightsOff = false,
		blackout = false,

		strobe = false,
		smoke = false,
		bubbles = false,

		groups = {},

		build = false,
		buildStart = 0,
		dropAt = 0,

		laser = LightingTypes.defaultLaser(),
	}
end

LightingTypes.LaserPatterns = {
	fan = function(i, n, spread)
		local t = (n > 1) and (i / (n - 1)) or 0.5
		local yaw = (t - 0.5) * 2 * spread
		return yaw, 0
	end,

	cone = function(i, n, spread)
		local angle = (n > 0) and (i / n * 2 * math.pi) or 0
		return math.cos(angle) * spread, math.sin(angle) * spread
	end,

	random = function(_i, _n, _spread)
		return 0, 0
	end,

	single = function(_i, _n, _spread)
		return 0, 0
	end,
}

return LightingTypes
