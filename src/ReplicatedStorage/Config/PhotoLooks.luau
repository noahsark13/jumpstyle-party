local rgb = Color3.fromRGB

local White = rgb(236, 232, 222)
local Dark = rgb(24, 24, 26)

local function effects(bloom: { number }, blur: number, grade: { number }, tint: Color3)
	return {
		bloom = { Intensity = bloom[1], Size = bloom[2], Threshold = bloom[3] },
		blur = { Size = blur },
		colour = { Brightness = grade[1], Contrast = grade[2], Saturation = grade[3], TintColor = tint },
	}
end

local function sleeve(main: Color3, stripe: Color3, mark: Color3, print: Color3)
	return { Yellow = main, Ink_white = stripe, Ink_red = mark, Ink_black = print }
end

return {
	Starter = "Classic",
	Disposable = {
		"Classic",
		"BlackWhite",
		"Night",
		"RedRoom",
		"Toxic",
		"Blacklight",
		"Sunset",
		"DeepSea",
		"Bubblegum",
		"Faded",
	},
	PassOnly = { "Negative", "Acid", "Gold", "Clean" },
	Looks = {
		Classic = {
			Name = "Classic",
			About = "Photos come out warm and bright",
			Swatch = { rgb(240, 186, 36) },
			Sleeve = sleeve(rgb(236, 180, 20), rgb(222, 216, 202), rgb(214, 72, 36), Dark),
			Effects = effects({ 0.8, 40, 1.1 }, 5, { 0.09, 0.32, -0.12 }, rgb(255, 236, 208)),
		},
		BlackWhite = {
			Name = "Black & White",
			About = "Photos come out black and white",
			Swatch = { rgb(20, 20, 22), rgb(235, 235, 235) },
			Sleeve = sleeve(rgb(44, 44, 48), White, rgb(150, 150, 154), rgb(200, 200, 200)),
			Effects = effects({ 0.3, 30, 1.4 }, 3, { 0.09, 0.28, -1.1 }, rgb(240, 250, 255)),
		},
		Night = {
			Name = "Night",
			About = "Photos come out blue",
			Swatch = { rgb(60, 120, 245) },
			Sleeve = sleeve(rgb(34, 84, 206), White, rgb(130, 200, 255), White),
			Effects = effects({ 0.4, 30, 1.3 }, 3, { 0.03, 0.25, -0.9 }, rgb(105, 155, 255)),
		},
		RedRoom = {
			Name = "Red Room",
			About = "Photos come out red",
			Swatch = { rgb(224, 40, 48) },
			Sleeve = sleeve(rgb(190, 26, 34), White, rgb(255, 176, 60), White),
			Effects = effects({ 0.4, 36, 1.3 }, 4, { 0.05, 0.28, -0.9 }, rgb(255, 70, 60)),
		},
		Toxic = {
			Name = "Toxic",
			About = "Photos come out green",
			Swatch = { rgb(110, 220, 60) },
			Sleeve = sleeve(rgb(84, 184, 48), White, rgb(236, 226, 60), Dark),
			Effects = effects({ 0.4, 36, 1.3 }, 4, { 0.1, 0.28, -1.1 }, rgb(150, 255, 90)),
		},
		Blacklight = {
			Name = "Blacklight",
			About = "Photos come out purple",
			Swatch = { rgb(156, 76, 240) },
			Sleeve = sleeve(rgb(112, 46, 190), White, rgb(255, 96, 220), White),
			Effects = effects({ 0.6, 40, 1.2 }, 4, { 0.08, 0.28, -1.1 }, rgb(186, 96, 255)),
		},
		Sunset = {
			Name = "Sunset",
			About = "Photos come out orange",
			Swatch = { rgb(250, 130, 44) },
			Sleeve = sleeve(rgb(234, 108, 26), White, rgb(176, 30, 60), Dark),
			Effects = effects({ 0.6, 40, 1.2 }, 4, { 0.08, 0.25, -0.75 }, rgb(255, 146, 64)),
		},
		DeepSea = {
			Name = "Deep Sea",
			About = "Photos come out teal",
			Swatch = { rgb(44, 210, 200) },
			Sleeve = sleeve(rgb(18, 154, 150), White, rgb(255, 128, 96), Dark),
			Effects = effects({ 0.5, 40, 1.2 }, 4, { 0.09, 0.28, -1.1 }, rgb(56, 226, 214)),
		},
		Bubblegum = {
			Name = "Bubblegum",
			About = "Photos come out pink",
			Swatch = { rgb(255, 104, 188) },
			Sleeve = sleeve(rgb(238, 84, 164), White, rgb(130, 40, 170), Dark),
			Effects = effects({ 0.6, 40, 1.2 }, 4, { 0.1, 0.25, -1.1 }, rgb(255, 92, 186)),
		},
		Faded = {
			Name = "Faded",
			About = "Photos come out faded",
			Swatch = { rgb(232, 226, 212) },
			Sleeve = sleeve(rgb(226, 222, 212), rgb(150, 176, 184), rgb(208, 128, 108), Dark),
			Effects = effects({ 0.3, 30, 1.4 }, 5, { 0.2, -0.3, -0.55 }, rgb(250, 246, 232)),
		},
		Negative = {
			Name = "Negative",
			Swatch = { rgb(255, 196, 130), rgb(40, 70, 110) },
			Effects = effects({ 0, 1, 4 }, 0, { 0, -2, 0 }, rgb(255, 255, 255)),
		},
		Acid = {
			Name = "Acid",
			Swatch = { rgb(255, 60, 60), rgb(255, 230, 40), rgb(40, 220, 120), rgb(50, 110, 255), rgb(230, 50, 255) },
			Effects = effects({ 0.6, 36, 1.1 }, 3, { 0.04, 0.4, 1.1 }, rgb(255, 255, 255)),
		},
		Gold = {
			Name = "Gold",
			Swatch = { rgb(255, 226, 140), rgb(150, 98, 20) },
			Effects = effects({ 0.5, 40, 1.2 }, 3, { 0.09, 0.32, -1.1 }, rgb(255, 196, 84)),
		},
		Clean = {
			Name = "Clean",
			Swatch = { rgb(255, 255, 255) },
		},
	},
}
