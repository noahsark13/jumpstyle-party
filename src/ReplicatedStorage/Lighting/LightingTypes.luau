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
	Equalizer = "Equalizer",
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
	Equalizer = false,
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
	GroupOrder = 0,
	GroupFlash = false,
	Standalone = false,
	MoveScale = 1,
}

function LightingTypes.attr(instance, name)
	local value = instance:GetAttribute(name)
	if value == nil then
		return LightingTypes.FixtureDefaults[name]
	end
	return value
end

function LightingTypes.rigGroups(rig)
	local found = {}
	local names = {}
	for _, model in rig:GetDescendants() do
		if model:IsA("Model") and model:GetAttribute("FixtureType") then
			local group = LightingTypes.attr(model, "Group")
			if group ~= "" then
				local entry = found[group]
				if not entry then
					entry = {
						name = group,
						order = LightingTypes.attr(model, "GroupOrder"),
						on = false,
						flash = false,
						standalone = false,
					}
					found[group] = entry
					table.insert(names, entry)
				end
				entry.order = math.min(entry.order, LightingTypes.attr(model, "GroupOrder"))
				if LightingTypes.attr(model, "GroupActive") then
					entry.on = true
				end
				if LightingTypes.attr(model, "GroupFlash") then
					entry.flash = true
				end
				if LightingTypes.attr(model, "Standalone") then
					entry.standalone = true
				end
			end
		end
	end
	table.sort(names, function(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.name < b.name
	end)
	return names
end

LightingTypes.Effects = { "strobe", "sequence", "flashAll" }

function LightingTypes.clearOtherEffects(controls, key)
	if not table.find(LightingTypes.Effects, key) then
		return
	end
	for _, effect in LightingTypes.Effects do
		if effect ~= key then
			controls[effect] = false
		end
	end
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
		sequence = false,

		panMin = -0.35,
		panMax = 0.35,
		tiltMin = -0.5,
		tiltMax = 0.5,

		auto = false,
		blackout = false,

		strobe = false,
		flashAll = false,
		smoke = false,
		smokeActive = false,
		smokeAt = 0,
		smokeFrom = 0,
		bubbles = false,

		groups = {},

		laser = LightingTypes.defaultLaser(),
	}
end

function LightingTypes.smokeLevel(controls, now, smokeConfig)
	local elapsed = math.max(0, now - controls.smokeAt)
	if controls.smokeActive then
		return 1 - (1 - controls.smokeFrom) * math.exp(-elapsed / smokeConfig.RiseSeconds)
	end
	return controls.smokeFrom * math.exp(-elapsed / smokeConfig.FadeSeconds)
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
