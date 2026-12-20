return {
	Order = { "Questions", "Eights" },
	Games = {
		Questions = {
			Name = "Questions",
			About = "The table asks, everyone answers",
			MinPlayers = 2,
		},
		Eights = {
			Name = "Crazy Eights",
			About = "Match the suit or number",
			MinPlayers = 2,
		},
	},
	LobbySeconds = 15,
	PollSeconds = 0.2,
	NoticeSeconds = 4,
	ActionGap = 0.1,
	Questions = {
		Rounds = 12,
		AnswerSeconds = 20,
		RevealSeconds = 8,
	},
	Eights = {
		HandSize = 5,
		HandSizeForTwo = 7,
		PlayersPerDeck = 5,
		TurnSeconds = 25,
		MissedTurns = 2,
		ResultSeconds = 8,
	},
	Hologram = {
		Height = 2.65,
		Spread = 1.05,
		FlightSeconds = 0.55,
		FlightLift = 0.35,
		BobHeight = 0.05,
		BobSeconds = 4,
	},
}
