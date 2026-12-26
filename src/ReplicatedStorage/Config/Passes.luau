local rgb = Color3.fromRGB

return {
	Vip = {
		PassId = 2133566601,
		Icon = "rbxassetid://89906013281413",
		Name = "VIP",
		About = "Red Lounge, backstage and a gold name tag",
		Accent = { rgb(255, 205, 104), rgb(168, 34, 62) },
		DoorText = "VIP only",
		Tag = {
			SweepSeconds = 1.6,
			SweepGap = 2.6,
			Lift = 1.6,
			OwnLift = 1,
			CheckSeconds = 0.2,
		},
	},
	DoubleCash = {
		PassId = 2133846294,
		Icon = "rbxassetid://122364653515734",
		Name = "Double Cash",
		About = "2x Cash for hanging out, dancing and DJing",
		Accent = { rgb(74, 200, 128), rgb(132, 92, 255) },
		Factor = 2,
	},
	DJ = {
		PassId = 2133710404,
		Icon = "rbxassetid://86121997785213",
		Name = "DJ",
		About = "Run the songs and lights",
		Accent = { rgb(255, 86, 178), rgb(132, 92, 255) },
	},
	Bartender = {
		Icon = "rbxassetid://75164171217581",
		Name = "Bartender",
		About = "Work the bar, half off bottles",
		Accent = { rgb(236, 150, 62), rgb(132, 92, 255) },
	},
	TipJar = {
		PassId = 2133678548,
		Icon = "rbxassetid://84072351597182",
		Name = "Tip Jar",
		About = "Get tipped in Robux. Tippers need Roblox Plus, and you get 90%",
		Accent = { rgb(132, 230, 166), rgb(168, 122, 62) },
		View = { tall = 1.45, focus = Vector3.new(0, 0.5, 0) },
	},
}
