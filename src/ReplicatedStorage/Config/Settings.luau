return {
	Items = {
		{ key = "Music", name = "Music", kind = "slider", default = 1 },
		{ key = "Effects", name = "Sound effects", kind = "slider", default = 1 },
		{
			key = "FlashingLights",
			name = "Flashing lights",
			hint = "Off keeps the light show steady",
			kind = "switch",
			default = true,
		},
		{
			key = "CameraMovement",
			name = "Camera movement",
			hint = "Beat shake and drunk sway",
			kind = "switch",
			default = true,
		},
		{
			key = "SongBanner",
			name = "Song banner",
			hint = "The song name at the top",
			kind = "switch",
			default = true,
		},
		{ key = "IntroSeen2", kind = "flag", default = false },
	},
	SliderStep = 0.1,
	VolumeCurve = 2,
	SendDelaySeconds = 0.4,
	MaxRequestsPerSecond = 20,
}
