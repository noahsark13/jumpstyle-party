local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Cash = require(ServerScriptService.Cash.Cash)
local Config = require(ReplicatedStorage.Config.Wear)
local Design = require(ReplicatedStorage.Wear.Design)
local Grants = require(ServerScriptService.Shop.Grants)
local LoadGate = require(ServerScriptService.Profiles.LoadGate)
local PlayerText = require(ServerScriptService.Profiles.PlayerText)
local Profiles = require(ServerScriptService.Profiles.Profiles)
local Purchases = require(ServerScriptService.Shop.Purchases)
local TipNews = require(ServerScriptService.Profiles.TipNews)

local LOAD_STEP = 0.5
local Messages = Config.Messages

type Closet = {
	wear: Profiles.Wear,
	approved: { [any]: boolean },
	waiting: { [string]: any },
	busy: boolean,
	actedAt: number,
}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local requestRemote = remotes:WaitForChild("Wear_Request")
local changedRemote = remotes:WaitForChild("Wear_Changed")

local closets: { [Player]: Closet } = {}

local function isAllowed(player: Player, text: string): (boolean, string?)
	if text == "" then
		return true, nil
	elseif not PlayerText.mayWrite(player) then
		return false, Messages.NoText
	end
	local joined = string.gsub(text, " ", "")
	for _, reading in if joined == text then { text } else { text, joined } do
		local filtered, problem = PlayerText.clean(player, reading, utf8.len(reading) :: number)
		if filtered ~= reading then
			return false, if filtered then Messages.Blocked else problem or Messages.Blocked
		end
	end
	return true, nil
end

local function wornAt(closet: Closet, at: string): { any }
	local worn = {}
	for _, piece in closet.wear.pieces do
		if piece.at == at then
			table.insert(worn, piece)
		end
	end
	return worn
end

local function publish(player: Player, closet: Closet)
	local worn = {}
	for _, piece in closet.wear.pieces do
		if piece.at ~= "" then
			local shown = table.clone(piece)
			shown.from = nil
			if not closet.approved[piece] then
				shown.text = ""
			end
			table.insert(worn, shown)
		end
	end
	player:SetAttribute("Wearing", if #worn > 0 then HttpService:JSONEncode(worn) else nil)
	changedRemote:FireClient(player, closet.wear)
end

local function hasRoom(closet: Closet, piece: any, at: string): boolean
	local place = Config.Places[Config.Kinds[piece.kind].Place]
	local others = 0
	for _, other in wornAt(closet, at) do
		if other ~= piece then
			others += 1
		end
	end
	return place.Room == 1 or others < place.Room
end

local function putAt(closet: Closet, piece: any, at: string): string?
	if at ~= "" then
		if not hasRoom(closet, piece, at) then
			return Messages.WristFull
		elseif Config.Places[Config.Kinds[piece.kind].Place].Room == 1 then
			for _, other in wornAt(closet, at) do
				other.at = ""
			end
		end
	end
	piece.at = at
	return nil
end

local function grant(player: Player, closet: Closet, design: Design.Design): string
	local piece = table.clone(design) :: any
	piece.at = ""
	table.insert(closet.wear.pieces, piece)
	closet.approved[piece] = true
	putAt(closet, piece, design.at)
	publish(player, closet)
	return if piece.at ~= "" then Messages.Bought else Messages.BoughtOff
end

local function receiverFor(player: Player, to: any): (Player?, string?)
	local isGift = to ~= nil
	local receiver = if not isGift then player elseif type(to) == "number" then Players:GetPlayerByUserId(to) else nil
	local closet = receiver and closets[receiver]
	if not receiver or not closet or (isGift and receiver == player and not RunService:IsStudio()) then
		return nil, Messages.GiftGone
	elseif #closet.wear.pieces >= Config.MostOwned then
		return nil, if isGift then Messages.GiftFull else Messages.Full
	end
	return receiver, nil
end

local function give(player: Player, receiver: Player, design: Design.Design): string
	local closet = closets[receiver]
	local piece = table.clone(design) :: any
	piece.at = ""
	piece.from = player.DisplayName
	table.insert(closet.wear.pieces, piece)
	publish(receiver, closet)
	TipNews.gifted(player, receiver, Config.Kinds[design.kind].Name)
	return string.format(Messages.GiftSent, receiver.DisplayName)
end

local Verbs = {}

function Verbs.Buy(player: Player, closet: Closet, raw: any, to: any): (boolean, string?)
	local design = Design.clean(raw)
	if not design then
		return false, nil
	end
	local receiver, trouble = receiverFor(player, to)
	if not receiver then
		return false, trouble
	end
	local price = Design.price(design)
	if not Cash.canAfford(player, price) then
		return false, Messages.Broke
	end
	local allowed, problem = isAllowed(player, design.text)
	if not allowed then
		return false, problem
	end
	receiver, trouble = receiverFor(player, to)
	if not receiver then
		return false, trouble
	elseif closets[player] ~= closet or not Cash.spend(player, price) then
		return false, Messages.Broke
	end
	return true, if to ~= nil then give(player, receiver, design) else grant(player, closet, design)
end

function Verbs.BuyRobux(player: Player, closet: Closet, raw: any, to: any): (boolean, string?)
	local design = Design.clean(raw)
	if not design then
		return false, nil
	end
	local receiver, trouble = receiverFor(player, to)
	if not receiver then
		return false, trouble
	end
	local allowed, problem = isAllowed(player, design.text)
	if not allowed then
		return false, problem
	end
	local key = Design.product(design)
	local order = table.clone(design) :: any
	order.to = to
	closet.waiting[key] = order
	Purchases.prompt(player, key)
	return true, nil
end

function Verbs.Discard(player: Player, closet: Closet, raw: any, index: any): (boolean, string?)
	local design = Design.clean(raw)
	local piece = type(index) == "number" and closet.wear.pieces[index]
	if not design or not piece or not Design.same(design, piece) then
		return false, nil
	end
	table.remove(closet.wear.pieces, index)
	closet.approved[piece] = nil
	publish(player, closet)
	return true, Messages.Discarded
end

function Verbs.Place(player: Player, closet: Closet, at: any, index: any): (boolean, string?)
	local piece = type(index) == "number" and closet.wear.pieces[index]
	if not piece or type(at) ~= "string" then
		return false, nil
	elseif at ~= "" and not table.find(Config.Places[Config.Kinds[piece.kind].Place].Order, at) then
		return false, nil
	end
	local problem = putAt(closet, piece, at)
	if problem then
		return false, problem
	end
	if not closet.approved[piece] and at ~= "" then
		closet.approved[piece] = isAllowed(player, piece.text)
	end
	publish(player, closet)
	return true, nil
end

function Verbs.TakeOff(player: Player, closet: Closet): (boolean, string?)
	for _, piece in closet.wear.pieces do
		piece.at = ""
	end
	publish(player, closet)
	return true, nil
end

requestRemote.OnServerInvoke = function(player: Player, verb: any, subject: any, index: any): (boolean, string?)
	local closet = closets[player]
	local act = type(verb) == "string" and Verbs[verb]
	if not closet or not act then
		return false, Messages.Busy
	elseif closet.busy or os.clock() - closet.actedAt < Config.ActionGap then
		return false, Messages.Busy
	end
	closet.busy = true
	closet.actedAt = os.clock()
	local ok, done, message = pcall(act, player, closet, subject, index)
	closet.busy = false
	if not ok then
		warn(`[Wear] {verb} failed for {player.UserId}: {done}`)
		return false, Messages.Busy
	end
	return done, message
end

local function welcome(player: Player)
	while player.Parent and not Profiles.isLoaded(player) do
		task.wait(LOAD_STEP)
	end
	local wear = Profiles.wearOf(player)
	if not wear or closets[player] then
		return
	end
	for index = #wear.pieces, 1, -1 do
		local piece = wear.pieces[index]
		local design = Design.clean(piece)
		if design then
			local kept = design :: any
			kept.from = if type(piece.from) == "string" then piece.from else nil
			wear.pieces[index] = kept
		else
			table.remove(wear.pieces, index)
		end
	end
	local waiting = wear.waiting or {}
	wear.waiting = waiting
	local closet: Closet = { wear = wear, approved = {}, waiting = waiting, busy = false, actedAt = -math.huge }
	closets[player] = closet
	publish(player, closet)
	for _, piece in table.clone(wear.pieces) do
		if piece.at ~= "" then
			local text = piece.text
			local allowed = isAllowed(player, text)
			if piece.text == text and closets[player] == closet then
				closet.approved[piece] = allowed
			end
		end
	end
	if closets[player] == closet then
		publish(player, closet)
		LoadGate.done(player, "Wear")
	end
end

local function deliver(player: Player, key: string, kind: string): boolean
	local closet = closets[player]
	if not closet then
		return false
	end
	local order = closet.waiting[key]
	local design = Design.clean(order) or Design.starter(kind)
	local to = if type(order) == "table" then order.to else nil
	closet.waiting[key] = nil
	if to == nil then
		grant(player, closet, design)
		return true
	end
	local receiver = receiverFor(player, to)
	if receiver then
		local message = give(player, receiver, design)
		changedRemote:FireClient(player, closet.wear, message)
		task.spawn(Profiles.save, receiver)
	else
		design.at = ""
		grant(player, closet, design)
		changedRemote:FireClient(player, closet.wear, Messages.GiftKept)
	end
	return true
end

for _, kind in Config.Order do
	for _, key in { kind, Design.withExtras(kind) } do
		Purchases.onBought(key, function(player: Player): boolean
			return deliver(player, key, kind)
		end)
	end
end

for _, kind in Config.Order do
	Grants.add(kind, Config.Kinds[kind].Name, function(player: Player, id: string): (boolean, string?)
		local closet = closets[player]
		if not closet then
			return false, `{player.DisplayName}'s save hasn't loaded`
		elseif #closet.wear.pieces >= Config.MostOwned then
			return false, `{player.DisplayName} can't own any more wearables`
		end
		grant(player, closet, Design.starter(id))
		return true, nil
	end)
end

Players.PlayerAdded:Connect(welcome)
Players.PlayerRemoving:Connect(function(player: Player)
	closets[player] = nil
end)
for _, player in Players:GetPlayers() do
	task.spawn(welcome, player)
end
