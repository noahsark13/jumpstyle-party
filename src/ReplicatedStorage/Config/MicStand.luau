return {
	Tag = "MicCorner",
	CheckSeconds = 0.2,
	Gain = 2,
	QuietAttribute = "MusicQuiet",
	Compressor = {
		Threshold = -18,
		Ratio = 4,
		Attack = 0.01,
		Release = 0.2,
		MakeupGain = 4,
	},
	Reverb = {
		DecayTime = 1.6,
		DryLevel = 0,
		WetLevel = -14,
	},
	Falloff = {
		[0] = 1,
		[14] = 1,
		[30] = 0.6,
		[50] = 0,
	},
	Light = {
		Off = Color3.fromRGB(12, 34, 16),
		On = Color3.fromRGB(70, 255, 110),
	},
}
