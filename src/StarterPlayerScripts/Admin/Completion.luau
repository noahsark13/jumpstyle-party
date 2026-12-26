--!strict
local Players = game:GetService("Players")

export type Option = { label: string, note: string, fill: string }
type Command = { name: string, aliases: { string }?, args: { string }, about: string }
export type Menu = { commands: { Command }, places: { { id: string, name: string } }, items: { string } }

local ARG_WORDS = { who = "who", one = "who", where = "player or place", amount = "amount", item = "item" }

local Completion = {}

local function add(options: { Option }, label: string, note: string, before: string, after: string)
	table.insert(options, { label = label, note = note, fill = before .. label .. after })
end

local function commandNamed(menu: Menu, word: string): Command?
	for _, command in menu.commands do
		if command.name == word or (command.aliases and table.find(command.aliases, word)) then
			return command
		end
	end
	return nil
end

function Completion.usage(command: Command): string
	local words = {}
	for _, arg in command.args do
		table.insert(words, `<{ARG_WORDS[arg]}>`)
	end
	return table.concat(words, " ")
end

local function addPlayers(options: { Option }, before: string, after: string)
	for _, player in Players:GetPlayers() do
		add(options, player.Name, player.DisplayName, before, after)
	end
end

local function choicesFor(menu: Menu, arg: string, before: string, after: string): { Option }
	local options: { Option } = {}
	if arg == "who" then
		add(options, "me", "You", before, after)
		add(options, "all", "Everyone here", before, after)
		add(options, "others", "Everyone but you", before, after)
	end
	if arg == "where" then
		for _, place in menu.places do
			add(options, place.id, place.name, before, after)
		end
	elseif arg == "item" then
		for _, item in menu.items do
			add(options, item, "", before, after)
		end
	end
	if arg == "who" or arg == "one" or arg == "where" then
		addPlayers(options, before, after)
	end
	return options
end

local function matching(options: { Option }, typed: string): { Option }
	local query = string.lower(typed)
	if query == "" then
		return options
	end
	local starts, holds = {}, {}
	for _, option in options do
		local inLabel = string.find(string.lower(option.label), query, 1, true)
		local inNote = string.find(string.lower(option.note), query, 1, true)
		if inLabel == 1 or inNote == 1 then
			table.insert(starts, option)
		elseif inLabel or inNote then
			table.insert(holds, option)
		end
	end
	return table.move(holds, 1, #holds, #starts + 1, starts)
end

function Completion.read(menu: Menu, text: string): { Option }
	local word, gap, rest = string.match(text, "^%s*(%S*)(%s*)(.*)$")
	if not word or not gap or not rest then
		return {}
	elseif gap == "" then
		local options: { Option } = {}
		for _, command in menu.commands do
			if
				string.sub(command.name, 1, #word) == string.lower(word)
				or commandNamed(menu, string.lower(word)) == command
			then
				local uses = Completion.usage(command)
				local note = if uses == "" then command.about else `{uses}   {command.about}`
				add(options, command.name, note, "", if #command.args > 0 then " " else "")
			end
		end
		return options
	end
	local command = commandNamed(menu, string.lower(word))
	local first = command and command.args[1]
	if not command or not first then
		return {}
	end
	local second = command.args[2]
	local who, space, last = string.match(rest, "^(%S*)(%s*)(.*)$")
	if not second then
		return matching(choicesFor(menu, first, word .. " ", ""), rest)
	elseif space == "" then
		return matching(choicesFor(menu, first, word .. " ", " "), rest)
	end
	return matching(choicesFor(menu, second, `{word} {who} `, ""), last :: string)
end

return Completion
