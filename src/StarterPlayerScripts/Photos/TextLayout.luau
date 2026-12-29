local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

export type Box = { text: string, x: number, y: number, size: number, tilt: number, ink: number }

local PADDING = 10

local TextLayout = {}

local template = ReplicatedStorage:WaitForChild("PhotoProps"):WaitForChild("BackText")

function TextLayout.new(Config)
	local Layout = {}

	function Layout.read(list: { { any } }): { Box }
		local boxes = {}
		for _, box in list do
			table.insert(boxes, {
				text = box[1],
				x = box[2],
				y = box[3],
				size = box[4],
				tilt = box[5],
				ink = box[6],
			})
		end
		return boxes
	end

	function Layout.decode(encoded: string): { Box }
		return Layout.read(HttpService:JSONDecode(encoded))
	end

	function Layout.encode(boxes: { Box }): { { any } }
		local list = {}
		for _, box in boxes do
			if string.find(box.text, "%S") then
				table.insert(list, { box.text, box.x, box.y, box.size, box.tilt, box.ink })
			end
		end
		return list
	end

	function Layout.fit(back: GuiObject, label: TextLabel, box: Box): (number, number)
		local size = label.AbsoluteSize
		local space = back.AbsoluteSize
		if space.X <= 0 or space.Y <= 0 then
			return box.x, box.y
		end
		local cos, sin = math.abs(math.cos(math.rad(box.tilt))), math.abs(math.sin(math.rad(box.tilt)))
		local halfX = math.min((size.X * cos + size.Y * sin) / 2 / space.X, 0.5)
		local halfY = math.min((size.X * sin + size.Y * cos) / 2 / space.Y, 0.5)
		return math.clamp(box.x, halfX, 1 - halfX), math.clamp(box.y, halfY, 1 - halfY)
	end

	local function measure(label: TextLabel)
		local text, textSize = label.Text, label.TextSize
		local params = Instance.new("GetTextBoundsParams")
		params.Text = text
		params.RichText = label.RichText
		params.Font = label.FontFace
		params.Size = textSize
		params.Width = Config.DrawnWidth * Config.WidestLine - PADDING
		local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
		if ok and label.Text == text and label.TextSize == textSize then
			label.Size = UDim2.fromOffset(math.ceil(bounds.X) + PADDING, math.ceil(bounds.Y))
		end
	end

	function Layout.place(back: GuiObject, label: TextLabel, box: Box, text: string)
		if not label.Parent then
			return
		end
		label.UIScale.Scale = math.max(back.AbsoluteSize.X / Config.DrawnWidth, 0.01)
		local textSize = math.round(box.size * Config.DrawnWidth)
		if label.Text ~= text or label.TextSize ~= textSize then
			label.Text = text
			label.TextSize = textSize
			task.spawn(measure, label)
		end
		label.TextColor3 = Config.Inks[box.ink]
		label.Rotation = box.tilt
		local x, y = Layout.fit(back, label, box)
		label.Position = UDim2.fromScale(x, y)
	end

	function Layout.add(back: GuiObject, box: Box, redraw: (() -> ())?): TextLabel
		local label = template:Clone()
		label.Name = "Words"
		label.Visible = true
		label.Parent = back
		local place = redraw or function()
			Layout.place(back, label, box, box.text)
		end
		label:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
		local watching = back:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
		label.Destroying:Once(function()
			watching:Disconnect()
		end)
		place()
		return label
	end

	return Layout
end

return TextLayout
