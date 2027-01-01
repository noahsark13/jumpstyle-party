local rgb = Color3.fromRGB

return {
	Vip = {
		PassId = 2133566601,
		Icon = "rbxassetid://89906013281413",
		Name = "VIP",
		About = "Gets you into the Red Lounge and backstage, plus a VIP title",
		Accent = { rgb(255, 205, 104), rgb(168, 34, 62) },
	},
	DoubleCash = {
		PassId = 2133846294,
		Icon = "rbxassetid://122364653515734",
		Name = "Double Cash",
		About = "Earn twice the Cash for hanging out, dancing and DJing",
		Accent = { rgb(74, 200, 128), rgb(132, 92, 255) },
		Factor = 2,
	},
	DJ = {
		PassId = 2133710404,
		Icon = "rbxassetid://86121997785213",
		Name = "DJ",
		About = "Play songs and run the lights",
		Accent = { rgb(255, 86, 178), rgb(132, 92, 255) },
	},
	Bartender = {
		Icon = "rbxassetid://75164171217581",
		Name = "Bartender",
		About = "Work behind the bar and get half off bottles",
		Accent = { rgb(236, 150, 62), rgb(132, 92, 255) },
	},
	TipJar = {
		PassId = 2133678548,
		Icon = "rbxassetid://84072351597182",
		Name = "Tip Jar",
		About = "A jar with your name on it. Set it on a table or the bar so people can walk up and tip you",
		Accent = { rgb(132, 230, 166), rgb(168, 122, 62) },
		View = { tall = 1.45, focus = Vector3.new(0, 0.5, 0) },
	},
}
