return {
	Sign = "$",
	PayEverySeconds = 60,
	IdleSeconds = 180,
	ActiveGapSeconds = 30,
	StickLeast = 0.3,
	PerMinute = {
		Club = 5,
		Dance = 5,
		Booth = 10,
	},
	Lumps = {
		Daily = { amount = 100, text = "First visit today" },
		Drink = { amount = 15, text = "They finished your drink", gap = 120, leastOunces = 1 },
		Win = { amount = 50, text = "Winner", gap = 180 },
	},
	Packs = {
		Order = { "CashSmall", "CashMedium", "CashLarge" },
		CashSmall = { Name = "Pocket Money", Amount = 500 },
		CashMedium = { Name = "Night Out", Amount = 1100 },
		CashLarge = { Name = "Big Spender", Amount = 3000 },
	},
	PackText = "Cash pack",
	Counter = {
		RollSeconds = 0.6,
		GainSeconds = 2.6,
		FadeSeconds = 0.3,
		GainColor = Color3.fromRGB(132, 230, 166),
		SpendColor = Color3.fromRGB(255, 140, 140),
	},
}
