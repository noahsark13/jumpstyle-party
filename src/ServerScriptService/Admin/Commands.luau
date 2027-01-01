--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Cash = require(ServerScriptService.Cash.Cash)
local Config = require(script.Parent.AdminConfig)
local Drunkenness = require(ServerScriptService.Bar.Drunkenness)
local Finder = require(script.Parent.Finder)
local Money = require(ReplicatedStorage.Cash.Money)
local Mover = require(script.Parent.Mover)
local Profiles = require(ServerScriptService.Profiles.Profiles)

export type Reply = { ok: boolean, message: string, client: string? }

local GUEST = "OfficeGuest"
local PASSES_OFF = "PassesOff"

local Commands = {}

local function reply(ok: boolean, message: string): Reply
	return { ok = ok, message = message }
end

local function named(targets: { Player }): string
	return if #targets == 1 then targets[1].DisplayName else `{#targets} players`
end

local function each(targets: { Player }, act: (Player, number) -> string?, done: string): Reply
	local moved = {}
	local problem: string? = nil
	for index, target in targets do
		local trouble = act(target, index)
		if trouble then
			problem = problem or trouble
		else
			table.insert(moved, target)
		end
	end
	if #moved == 0 then
		return reply(false, problem or "Nothing happened")
	end
	local note = if problem then `. {#targets - #moved} skipped: {problem}` else ""
	return reply(true, string.format(done, named(moved)) .. note)
end

local function send(targets: { Player }, where: string): Reply
	local place = Finder.place(where)
	if place then
		return each(targets, function(target, index)
			return Mover.toPlace(target, place, index)
		end, `%s went to: {place.name}`)
	end
	local host, problem = Finder.player(where)
	local root = host and Mover.rootOf(host)
	if not host or not root then
		return reply(false, problem or "They have no character right now")
	end
	local center = root.Position
	return each(targets, function(target, index)
		return if target == host then "that's the same player" else Mover.beside(target, center, index)
	end, `%s went to {host.DisplayName}`)
end

local Run: { [string]: (Player, { Player }, string) -> Reply } = {}

function Run.tp(admin, _, where)
	return send({ admin }, where)
end

function Run.send(_, targets, where)
	return send(targets, where)
end

function Run.bring(admin, targets)
	local root = Mover.rootOf(admin)
	if not root then
		return reply(false, "You have no character right now")
	end
	local center = root.Position
	return each(targets, function(target, index)
		return if target == admin then "you're already here" else Mover.beside(target, center, index)
	end, "Brought %s")
end

function Run.back(admin)
	local problem = Mover.back(admin)
	return reply(problem == nil, problem or "Back where you were")
end

function Run.freecam()
	return { ok = true, message = "", client = "Freecam" }
end

function Run.cash(_, targets, text)
	local amount = tonumber((string.gsub(text, "[,$]", "")))
	if not amount or amount ~= amount or amount % 1 ~= 0 or amount == 0 then
		return reply(false, `"{text}" isn't a whole amount`)
	elseif math.abs(amount) > Config.MostCash then
		return reply(false, `The most at once is {Money.format(Config.MostCash)}`)
	end
	return each(targets, function(target)
		if not Cash.adjust(target, amount, Config.CashText, "Admin", "Admin") then
			return `{target.DisplayName}'s save hasn't loaded`
		end
		task.spawn(Profiles.save, target)
		return nil
	end, if amount > 0 then `Gave %s {Money.format(amount)}` else `Took {Money.format(-amount)} from %s`)
end

function Run.give(_, targets, text)
	local item, problem = Finder.item(text)
	if not item then
		return reply(false, problem or "No such item")
	end
	return each(targets, function(target)
		local given, trouble = item.give(target, item.id)
		if not given then
			return trouble or `{target.DisplayName} couldn't take it`
		end
		task.spawn(Profiles.save, target)
		return nil
	end, `Gave %s: {item.name}`)
end

function Run.drunk(_, targets, text)
	local level = tonumber(text)
	if not level or level ~= level or level < 0 or level > 100 then
		return reply(false, `"{text}" isn't a number from 0 to 100`)
	end
	return each(targets, function(target)
		Drunkenness.setLevel(target, level)
		return nil
	end, `Set %s to {level}`)
end

function Run.sober(_, targets)
	return each(targets, function(target)
		Drunkenness.soberUp(target)
		return nil
	end, "%s sobered up")
end

function Run.guest(_, targets)
	local isAdding = false
	for _, target in targets do
		isAdding = isAdding or target:GetAttribute(GUEST) ~= true
	end
	return each(targets, function(target)
		target:SetAttribute(GUEST, if isAdding then true else nil)
		return nil
	end, if isAdding then "%s can come into your office" else "%s can't come into your office any more")
end

function Run.passes(admin)
	local kept = admin:GetAttribute(PASSES_OFF) :: string?
	if kept then
		for _, pass in string.split(kept, ",") do
			admin:SetAttribute(pass, true)
		end
		admin:SetAttribute(PASSES_OFF, nil)
		return reply(true, "Your passes are back on")
	end
	local owned = {}
	for _, pass in Config.TestPasses do
		if admin:GetAttribute(pass) then
			table.insert(owned, pass)
			admin:SetAttribute(pass, nil)
		end
	end
	if #owned == 0 then
		return reply(false, "You have no passes to turn off")
	end
	admin:SetAttribute(PASSES_OFF, table.concat(owned, ","))
	return reply(true, "Your passes are off")
end

function Run.respawn(_, targets)
	return each(targets, function(target)
		task.spawn(target.LoadCharacterAsync, target)
		return nil
	end, "Respawned %s")
end

function Run.kick(admin, targets)
	if targets[1] == admin then
		return reply(false, "You can't kick yourself")
	end
	targets[1]:Kick(Config.KickText)
	return reply(true, `Kicked {targets[1].DisplayName}`)
end

local function usage(command): string
	local words = { command.name }
	for _, arg in command.args do
		table.insert(words, `<{if arg == "one" then "who" else arg}>`)
	end
	return `Type it like this: {table.concat(words, " ")}`
end

function Commands.run(admin: Player, text: string): Reply
	local word, rest = string.match(text, "^%s*;?%s*(%S+)%s*(.-)%s*$")
	if not word or not rest then
		return reply(false, "Type a command")
	end
	local command, unclear = Finder.command(word)
	if not command then
		return reply(false, unclear or "No such command")
	end
	local first = command.args[1]
	if not first then
		return Run[command.name](admin, {}, "")
	elseif rest == "" then
		return reply(false, usage(command))
	elseif first == "where" then
		return Run[command.name](admin, {}, rest)
	elseif first == "one" then
		local player, problem = Finder.player(rest)
		return if player then Run[command.name](admin, { player }, "") else reply(false, problem or "")
	end
	local who, last = rest, ""
	if #command.args > 1 then
		who = string.match(rest, "^%S+") or rest
		last = string.match(rest, "^%S+%s+(.+)$") or ""
	end
	local targets, problem = Finder.players(admin, who)
	if targets and #command.args > 1 and last == "" then
		return reply(false, usage(command))
	elseif command.orMe and (last == "" or not targets) then
		local mine = Run[command.name](admin, { admin }, rest)
		if mine.ok or last == "" then
			return mine
		end
	end
	if not targets then
		return reply(false, problem or "")
	end
	return Run[command.name](admin, targets, last)
end

return Commands
