return {
	Bio = { MaxLength = 160 },
	Comments = {
		MaxLength = 140,
		Kept = 50,
		PerAuthor = 5,
		GapSeconds = 8,
	},
	Requests = { PerSecond = 4, Burst = 12 },
	Saving = {
		EverySeconds = 120,
		LockSeconds = 300,
		LoadAttempts = 8,
		RetrySeconds = 3,
	},
	Tips = {
		Amounts = { 10, 50, 100, 250, 500 },
		ReceiptsKept = 200,
		LoadWaitSeconds = 45,
		MatchSeconds = 120,
		Popup = {
			Top = 8,
			HideAbove = 120,
			HoldSeconds = 5,
			RushSeconds = 2.5,
			InSeconds = 0.45,
			OutSeconds = 0.3,
			MostWaiting = 6,
			SmallScreenScale = 0.85,
			GiftColor = Color3.fromRGB(255, 128, 214),
			GiftSentText = "gave a %s",
			GiftForYouText = "gave you a %s. It's in Shop, under Wear",
			Captions = {
				{ from = 500, text = "legendary tip", color = Color3.fromRGB(255, 196, 84) },
				{ from = 250, text = "huge tip", color = Color3.fromRGB(255, 128, 214) },
				{ from = 100, text = "generous tip", color = Color3.fromRGB(122, 204, 255) },
				{ from = 50, text = "nice tip", color = Color3.fromRGB(132, 230, 166) },
				{ from = 0, text = "tip", color = Color3.fromRGB(176, 176, 190) },
			},
		},
	},
	ClockSeconds = 5,
	DanceFloors = {
		{ Center = Vector3.new(700, 17, 70), Size = Vector3.new(56, 16, 88) },
		{ Center = Vector3.new(830.5, 22, 73), Size = Vector3.new(22, 16, 22) },
	},
	Pointer = {
		Range = 70,
		ClickSeconds = 0.35,
		ClickPixels = 8,
		SeeThrough = 0.9,
		MaxPierce = 6,
		Color = Color3.fromRGB(196, 180, 255),
	},
	Receipt = {
		{
			name = "CLUB",
			rows = {
				{ key = "Visits", name = "Visits", kind = "count" },
				{ key = "Seconds", name = "Time inside", kind = "time" },
				{ key = "DanceSeconds", name = "Dance floor", kind = "time" },
			},
		},
		{
			name = "BAR",
			rows = {
				{ key = "Favorite", name = "The usual", kind = "text" },
				{ key = "DrinksFinished", name = "Drinks finished", kind = "count" },
				{ key = "DrinksMade", name = "Drinks made", kind = "count" },
				{ key = "Bottles", name = "Bottles bought", kind = "count" },
				{ key = "Pops", name = "Champagne popped", kind = "count" },
				{ key = "Blackouts", name = "Blackouts", kind = "count" },
			},
		},
		{
			name = "WINS",
			rows = {
				{ key = "PoolWins", name = "Pool", kind = "count" },
				{ key = "PongWins", name = "Pong", kind = "count" },
				{ key = "DartsWins", name = "Darts", kind = "count" },
				{ key = "EightsWins", name = "Crazy Eights", kind = "count" },
				{ key = "TicTacToeWins", name = "Tic Tac Toe", kind = "count" },
			},
		},
		{
			name = "BOOTH",
			rows = {
				{ key = "BoothSeconds", name = "Time behind decks", kind = "time" },
				{ key = "Songs", name = "Songs played", kind = "count" },
			},
		},
	},
}
