local CardArt = {}

local WILD = "Wild"
local FOUR = "+4"
local INK = Color3.fromRGB(23, 20, 33)
local WHITE = Color3.fromRGB(250, 250, 252)

CardArt.Colors = {
	Red = Color3.fromRGB(240, 65, 75),
	Yellow = Color3.fromRGB(255, 190, 46),
	Green = Color3.fromRGB(47, 191, 113),
	Blue = Color3.fromRGB(59, 123, 255),
	Wild = Color3.fromRGB(168, 158, 255),
}

local function paint(symbol: any, value: string, color: Color3)
	local drawn = value == WILD or value == "Skip" or value == "Reverse"
	symbol.Value.Text = if drawn then "" else value
	symbol.Value.TextColor3 = color
	symbol.Skip.Visible = value == "Skip"
	symbol.Skip.UIStroke.Color = color
	symbol.Skip.Bar.BackgroundColor3 = color
	symbol.Reverse.Visible = value == "Reverse"
	for _, piece in symbol.Reverse:GetDescendants() do
		if piece:IsA("Frame") then
			piece.BackgroundColor3 = color
		end
	end
	symbol.Wild.Visible = value == WILD
end

function CardArt.draw(face: any, code: string)
	local name, value = string.match(code, "^(%a+) (.+)$")
	local color = CardArt.Colors[name]
	local wild = value == WILD or value == FOUR
	face.Edge.UIStroke.Color = color
	face.Diamond.Visible = not wild
	face.Diamond.BackgroundColor3 = color
	face.Quarters.Visible = wild
	face.Middle.Value.UIStroke.Enabled = wild
	paint(face.Middle, if value == WILD then "" else value, if wild then WHITE else INK)
	paint(face.Top, value, if wild then WHITE else color)
	paint(face.Bottom, value, if wild then WHITE else color)
end

return CardArt
