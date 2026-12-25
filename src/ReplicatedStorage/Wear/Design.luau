local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Wear"))

local HEART = "♥"
local MOST_BYTES = 80
local EXTRAS_PRODUCT = "Plus"

export type Design = {
	kind: string,
	colors: { string },
	text: string,
	cube: string,
	charm: string,
	style: string,
	at: string,
}

local Design = {}

local function colorOf(make: string, id: any): Color3?
	for _, choice in Config.Colors[make] do
		if choice.Id == id then
			return choice.Color
		end
	end
	return nil
end

local function pick(choices, id: any): string?
	return if type(id) == "string" and table.find(choices.Order, id) then id else nil
end

function Design.letters(text: string): { string }
	local letters = {}
	for _, code in utf8.codes(text) do
		table.insert(letters, utf8.char(code))
	end
	return letters
end

function Design.tidyText(raw: string, most: number): string
	if #raw > MOST_BYTES or not utf8.len(raw) then
		return ""
	end
	local text = string.gsub(string.upper(raw), "<3", HEART)
	local kept = {}
	for _, letter in Design.letters(text) do
		if (string.match(letter, "^[A-Z0-9! ]$") or letter == HEART) and #kept < most then
			table.insert(kept, letter)
		end
	end
	return table.concat(kept)
end

function Design.trim(text: string): string
	return (string.gsub(string.gsub(text, "%s+", " "), "^%s*(.-)%s*$", "%1"))
end

function Design.starter(kind: string): Design
	local design = table.clone(Config.Defaults[kind]) :: any
	design.colors = table.clone(design.colors)
	design.kind = kind
	return design
end

function Design.clean(raw: any): Design?
	if type(raw) ~= "table" or type(raw.kind) ~= "string" or type(raw.colors) ~= "table" then
		return nil
	end
	local kind = Config.Kinds[raw.kind]
	if not kind then
		return nil
	end
	local colors = {}
	for index = 1, Config.MostColors[kind.Make] do
		local id = raw.colors[index]
		if id ~= nil then
			if not colorOf(kind.Make, id) then
				return nil
			end
			table.insert(colors, id)
		end
	end
	local cube, charm, style =
		pick(Config.Cubes, raw.cube), pick(Config.Charms, raw.charm), pick(Config.Styles, raw.style)
	local at = if raw.at == "" then "" else pick(Config.Places[kind.Place], raw.at)
	if #colors == 0 or not cube or not charm or not style or not at or type(raw.text) ~= "string" then
		return nil
	end
	local text = if kind.Letters then Design.trim(Design.tidyText(raw.text, kind.Letters)) else ""
	return { kind = raw.kind, colors = colors, text = text, cube = cube, charm = charm, style = style, at = at }
end

function Design.colorsOf(design: Design): { Color3 }
	local make = Config.Kinds[design.kind].Make
	local colors = {}
	for _, id in design.colors do
		table.insert(colors, colorOf(make, id) :: Color3)
	end
	return colors
end

function Design.extrasIn(design: Design): { string }
	local choices = if Config.Kinds[design.kind].Make == "Kandi"
		then { Config.Cubes[design.cube], Config.Charms[design.charm] }
		else { Config.Styles[design.style] }
	local extras = {}
	for _, choice in choices do
		if choice.Extra then
			table.insert(extras, choice.Extra)
		end
	end
	return extras
end

function Design.extrasPrice(design: Design): number
	local price = 0
	for _, extra in Design.extrasIn(design) do
		price += Config.Extras[extra].Price
	end
	return price
end

function Design.price(design: Design): number
	return Config.Kinds[design.kind].Price + Design.extrasPrice(design)
end

function Design.withExtras(kind: string): string
	return kind .. EXTRAS_PRODUCT
end

function Design.product(design: Design): string
	return if Design.extrasPrice(design) > 0 then Design.withExtras(design.kind) else design.kind
end

function Design.same(first: Design, second: Design): boolean
	return first.kind == second.kind
		and first.text == second.text
		and first.cube == second.cube
		and first.charm == second.charm
		and first.style == second.style
		and table.concat(first.colors, ",") == table.concat(second.colors, ",")
end

return Design
