local rgb = Color3.fromRGB

local GOLD, PEACH, ROSE, LILAC = rgb(255, 206, 104), rgb(255, 168, 132), rgb(255, 132, 188), rgb(224, 150, 255)

return {
	Name = "Champagne glow",
	Tiers = {
		Corvelle = { power = 0.3, seconds = 75, blurb = "A little sparkle", colors = { GOLD, PEACH } },
		BellastreRose = { power = 0.38, seconds = 80, blurb = "Everything's rosy", colors = { ROSE, PEACH } },
		Orvande = { power = 0.46, seconds = 90, blurb = "Golden hour", colors = { GOLD, PEACH, ROSE } },
		BellastreReserve = { power = 0.6, seconds = 105, blurb = "Lit up gold", colors = { GOLD, ROSE, PEACH } },
		Vesprain = { power = 0.76, seconds = 120, blurb = "The room shimmers", colors = { GOLD, PEACH, ROSE } },
		CorvellePrestige = {
			power = 1,
			seconds = 180,
			blurb = "Pink and gold everywhere",
			colors = { GOLD, PEACH, ROSE, LILAC, ROSE },
		},
	},
	FirstSip = 0.3,
	FullOunces = 3.5,
	FadeSeconds = 12,
	View = {
		riseRate = 0.9,
		colorSeconds = 5,
		tint = 0.3,
		brightness = 0,
		saturation = 0.25,
		contrast = 0.06,
		bloom = 0.55,
		beatSwell = 0.45,
		edge = 0.6,
		sparks = 70,
		bubbles = 12,
		floatDegrees = 1.4,
		floatStuds = 0.14,
		floatSeconds = 6.5,
		surgeSeconds = 1.4,
		surgeGain = 4,
		surgeBloom = 0.5,
		surgeBrightness = 0.03,
	},
	SwaySoftening = 0.75,
	Aura = { startsAt = 0.35, light = 1.1, sparks = 18, checkSeconds = 0.2 },
}
