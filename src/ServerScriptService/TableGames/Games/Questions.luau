local QuestionList = require(script.Parent.Parent.QuestionList)

local random = Random.new()

local Questions = {}

function Questions.open(session)
	session.decks = {}
	session.marker:SetAttribute("AskId", 0)
end

function Questions.ask(session, kind: string)
	local deck = session.decks[kind]
	if not deck or #deck == 0 then
		deck = table.clone(QuestionList[kind])
		random:Shuffle(deck)
		session.decks[kind] = deck
	end
	local marker = session.marker
	marker:SetAttribute("Question", table.remove(deck))
	marker:SetAttribute("Kind", kind)
	marker:SetAttribute("AskId", marker:GetAttribute("AskId") + 1)
end

return Questions
