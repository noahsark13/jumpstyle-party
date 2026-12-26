local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Closet = require(script.Parent.Parent:WaitForChild("Party"):WaitForChild("Closet"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Wear"))
local Inventory = require(ReplicatedStorage.Config:WaitForChild("Inventory"))
local WearPreview = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("WearPreview"))

local WearItems = {}

local say: (message: string?, isBad: boolean) -> ()

local function placeOf(piece)
	return Config.Places[Config.Kinds[piece.kind].Place]
end

local function request(verb: string, subject: any, index: number?)
	local done, message = Closet.request(verb, subject, index)
	say(message, not done)
end

local function freeSpot(piece): string
	local place = placeOf(piece)
	local usual = Config.Defaults[piece.kind].at
	local spots = { usual }
	for _, at in place.Order do
		if at ~= usual then
			table.insert(spots, at)
		end
	end
	for _, at in spots do
		local count = 0
		for _, other in Closet.pieces() do
			if other.at == at then
				count += 1
			end
		end
		if count < place.Room then
			return at
		end
	end
	return usual
end

local function lookWith(piece): ({ any }, string)
	local shown = table.clone(piece)
	if shown.at == "" then
		shown.at = freeSpot(piece)
	end
	local layered = placeOf(piece).Room == 1
	local designs = { shown }
	for _, other in Closet.pieces() do
		if other ~= piece and other.at ~= "" and not (layered and other.at == shown.at) then
			table.insert(designs, other)
		end
	end
	return designs, shown.at
end

local function aboutOf(piece): string
	local lines = {}
	if piece.text ~= "" then
		table.insert(lines, string.format(Config.SaysText, piece.text))
	end
	if piece.from then
		table.insert(lines, string.format(Config.GiftFromText, piece.from))
	end
	return table.concat(lines, "\n")
end

local function keyOf(piece): string
	return table.concat({
		"Wear",
		piece.kind,
		piece.text,
		piece.cube,
		piece.charm,
		piece.style,
		table.concat(piece.colors, ","),
	}, "/")
end

local function itemFor(piece, index: number, key: string, stamp: string)
	local kind = Config.Kinds[piece.kind]
	local place = placeOf(piece)
	local isOn = piece.at ~= ""
	return {
		key = key,
		tab = "Wear",
		onBody = true,
		short = if piece.text ~= "" then piece.text else kind.Name,
		name = kind.Name,
		about = aboutOf(piece),
		accent = kind.Accent,
		isOn = isOn,
		state = if isOn then place.Names[piece.at] else Inventory.OffText,
		stamp = stamp,
		places = place,
		at = piece.at,
		draw = function(view: ViewportFrame)
			WearPreview.loose(view, piece)
		end,
		show = function(view: ViewportFrame)
			return WearPreview.show(view, lookWith(piece))
		end,
		toggle = function()
			request("Place", if isOn then "" else freeSpot(piece), index)
		end,
		place = function(at: string)
			request("Place", at, index)
		end,
		discard = function()
			request("Discard", piece, index)
		end,
	}
end

function WearItems.items(): { any }
	local pieces = Closet.pieces()
	local worn = {}
	for _, piece in pieces do
		table.insert(worn, piece.at)
	end
	local stamp = table.concat(worn, ",")
	local seen: { [string]: number } = {}
	local items = {}
	for index, piece in pieces do
		local key = keyOf(piece)
		seen[key] = (seen[key] or 0) + 1
		table.insert(items, 1, itemFor(piece, index, `{key}/{seen[key]}`, stamp))
	end
	return items
end

function WearItems.isWearing(): boolean
	for _, piece in Closet.pieces() do
		if piece.at ~= "" then
			return true
		end
	end
	return false
end

function WearItems.takeOff()
	request("TakeOff")
end

function WearItems.start(changed: () -> (), speak: (message: string?, isBad: boolean) -> ())
	say = speak
	Closet.onChanged(changed)
end

return WearItems
