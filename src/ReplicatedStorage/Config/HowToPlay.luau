local Pit = require(script.Parent.PitGames)
local Tables = require(script.Parent.TableGames)

local Pool, Pong, Darts = Pit.Pool, Pit.Pong, Pit.Darts
local Eights, TicTacToe, FourInARow = Tables.Eights, Tables.TicTacToe, Tables.FourInARow

return {
	ReadingAttribute = "ReadingRules",
	Margin = 16,
	Games = {
		Pool = {
			Title = Pit.Games.Pool.Name,
			Goal = "Sink all your balls, then the 8, before the other player does.",
			Rows = {
				{
					Head = "Shoot",
					Text = "Aim with the mouse. Hold and drag back for power, let go to shoot.",
					Touch = "Tap where you want to aim. Then drag for power and let go to shoot.",
				},
				{
					Head = "Solids or stripes",
					Text = "The first ball sunk after the break decides it. Solids are 1 to 7, stripes are 9 to 15.",
				},
				{ Head = "Go again", Text = "Sink one of yours and you keep shooting." },
				{
					Head = "Fouls",
					Text = "Don't sink the white ball, miss everything, or hit the wrong ball first. The other player gets to put the white ball anywhere.",
				},
				{ Head = "The 8", Text = "Always last. Sink it early, or on a foul, and you lose." },
				{
					Head = "Clock",
					Text = `{Pool.TurnSeconds} seconds a shot. Run out {Pool.MissedTurns} times in a row and you lose.`,
				},
			},
		},
		Pong = {
			Title = Pit.Games.Pong.Name,
			Goal = "Sink a ball in every cup on the other side.",
			Rows = {
				{
					Head = "Throw",
					Text = "Point where you want it and click. The power bar moves by itself, and where it is when you click sets how far the ball goes.",
					Touch = "Drag to aim and let go to throw. The power bar moves by itself, and where it is when you let go sets how far the ball goes.",
				},
				{
					Head = "Turns",
					Text = `{Pong.ThrowsPerTurn} throws a turn. With a partner you throw one each. Sink both and you go again.`,
				},
				{ Head = "Bounces", Text = "Bouncing it off the table into a cup counts too." },
				{
					Head = "Re-rack",
					Text = `Press Re-rack on your throw to pull their cups back together. {Pong.ReracksPerTeam} a game for each side.`,
				},
				{
					Head = "Drinks",
					Text = "Lose a cup and your side drinks it. The drunker you are, the harder it is to aim. Pass out and you lose.",
				},
				{ Head = "Clock", Text = `{Pong.TurnSeconds} seconds a throw.` },
			},
		},
		Darts = {
			Title = Pit.Games.Darts.Name,
			Goal = "Be first to finish. How you get there depends on the mode the host picks.",
			Rows = {
				{
					Head = "Throw",
					Text = "Move the mouse to aim. Hold to shrink the ring, let go to throw. The dart lands somewhere inside the ring.",
					Touch = "Drag to aim. Holding shrinks the ring, letting go throws. The dart lands somewhere inside the ring.",
				},
				{
					Head = "Stay steady",
					Text = "Small nudges while you hold open the ring a little, quick moves blow it wide open. Hold too long and your hand starts to drift.",
				},
				{
					Head = "Your mouse",
					Text = "Right-click to get your mouse back, click to aim again.",
					Touch = "Drag anywhere to aim.",
				},
				{
					Head = "301 and 501",
					Text = "Count down to exactly 0. Go past it and your turn ends, and you're back to the score you started it with.",
				},
				{
					Head = "Around the Clock",
					Text = "Hit 1 to 20 in order, then the bull. A double moves you 2 numbers, a triple 3.",
				},
				{
					Head = "The board",
					Text = "The thin outer ring is double, the thin inner ring is triple. The bull is 50, the ring round it 25.",
				},
				{
					Head = "Turns",
					Text = `{Darts.DartsPerTurn} darts each, {Darts.TurnSeconds} seconds a dart. After {Darts.MaxRounds} rounds ({Darts.ClockRounds} in Around the Clock) the best score wins.`,
				},
			},
		},
		Questions = {
			Title = Tables.Games.Questions.Name,
			Goal = "Nobody wins. It's just something to talk about.",
			Rows = {
				{
					Head = "Ask",
					Text = "Click the floating card, then pick Love, Personal, Fun or Dares. Anyone at the table can.",
					Touch = "Tap the floating card, then pick Love, Personal, Fun or Dares. Anyone at the table can.",
				},
				{ Head = "Answer", Text = "Go round the table, or pick who has to answer." },
				{ Head = "Skip", Text = "Don't like one? Ask for another." },
				{ Head = "Stop", Text = "Open Questions at the bottom of the screen and press Stop Asking." },
			},
		},
		Bottle = {
			Title = Tables.Games.Bottle.Name,
			Goal = "Spin it and see who it picks.",
			Rows = {
				{
					Head = "Spin",
					Text = "Click the bottle. Anyone at the table can.",
					Touch = "Tap the bottle. Anyone at the table can.",
				},
				{ Head = "Who it picks", Text = "Anyone sitting at the table, and that includes you." },
				{ Head = "Then what", Text = "That's up to your table. Agree on the rules before the first spin." },
				{ Head = "Stop", Text = "Open Spin the Bottle at the bottom of the screen and press Put It Away." },
			},
		},
		TicTacToe = {
			Title = Tables.Games.TicTacToe.Name,
			Goal = "Get three in a row before the other player does.",
			Rows = {
				{
					Head = "Your turn",
					Text = "Click an empty square on the floating board.",
					Touch = "Tap an empty square on the floating board.",
				},
				{ Head = "Three in a row", Text = "Across, down or corner to corner." },
				{
					Head = "Winner stays on",
					Text = "The loser goes to the back of the line and the next person plays. Two players just go again.",
				},
				{ Head = "Clock", Text = `{TicTacToe.TurnSeconds} seconds a turn. Run out and you lose the round.` },
			},
		},
		FourInARow = {
			Title = Tables.Games.FourInARow.Name,
			Goal = "Line up four of your discs before the other player does.",
			Rows = {
				{
					Head = "Your turn",
					Text = "Click a column on the floating board. Your disc drops to the lowest empty spot.",
					Touch = "Tap a column on the floating board. Your disc drops to the lowest empty spot.",
				},
				{ Head = "Four in a row", Text = "Across, up and down or diagonal." },
				{
					Head = "Winner stays on",
					Text = "The loser goes to the back of the line and the next person plays. Two players just go again.",
				},
				{ Head = "Clock", Text = `{FourInARow.TurnSeconds} seconds a turn. Run out and you lose the round.` },
			},
		},
		Eights = {
			Title = Tables.Games.Eights.Name,
			Goal = `Be first to get rid of all your cards. Everyone starts with {Eights.HandSize}.`,
			Rows = {
				{ Head = "Play", Text = "Match the color or the number on the pile, or play a Wild." },
				{
					Head = "Nothing fits",
					Text = "Draw until you get a card that does. Then play it or keep it.",
				},
				{
					Head = "Skip and Reverse",
					Text = "Skip makes the next player miss a turn. Reverse turns the order round. With two players, both give you another turn.",
				},
				{
					Head = "+2 and +4",
					Text = "+2: the next player draws 2 and still plays. +4: you pick the color, they draw 4 and lose their turn.",
				},
				{ Head = "Wild", Text = "Goes on anything, and you pick the next color." },
				{
					Head = "Last card!",
					Text = `Press it when you're down to one. If someone catches you first, you draw {Eights.CatchPenalty}.`,
				},
				{ Head = "Clock", Text = `{Eights.TurnSeconds} seconds a turn.` },
			},
		},
	},
}
