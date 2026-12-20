local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.TableGames).Questions
local QuestionList = require(script.Parent.Parent.QuestionList)

local random = Random.new()

return function(session)
	local deck = table.clone(QuestionList)
	random:Shuffle(deck)
	for round = 1, Config.Rounds do
		local question = deck[round]
		local options = question.Options
		if not options then
			options = {}
			for _, player in session.players do
				table.insert(options, player.DisplayName)
			end
		end
		session:lay("?", Config.Rounds - round, "Flip")
		local title = `Question {round} of {Config.Rounds}`
		local answers = session:ask(
			{ title = title, text = question.Text, options = options, prompt = "Pick your answer" },
			Config.AnswerSeconds
		)
		session:tell({
			title = title,
			text = question.Text,
			options = options,
			answers = answers,
			reveal = true,
			waiting = if not next(answers)
				then "Nobody answered"
				elseif round < Config.Rounds then "Next question soon"
				else "That was the last one",
		}, Config.RevealSeconds)
	end
end
