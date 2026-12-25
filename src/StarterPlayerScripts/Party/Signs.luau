local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerScripts = script.Parent.Parent
local BlockedUsers = require(PlayerScripts:WaitForChild("Profiles"):WaitForChild("BlockedUsers"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party"))
local TextLayout = require(PlayerScripts:WaitForChild("Photos"):WaitForChild("TextLayout"))

local Sign = Config.Sign
local BLACK = Color3.new()
local BOARD_WIDE = 2.6
local BOARD_MIDDLE = 2

local Signs = {}

Signs.layout = TextLayout.new(Sign.Limits)

local props = ReplicatedStorage:WaitForChild("PartyProps")

local function paint(model: Model, info: any, board: number, bright: number)
	local colored = model:WaitForChild("Colored") :: BasePart
	local color = info.Boards[board]
	colored.Color = if info.Glows then BLACK:Lerp(color, bright) else color
	for _, side in { "Front", "Back" } do
		local sheet = (model:WaitForChild(side) :: any).Gui:FindFirstChild("Sheet")
		if sheet then
			sheet.BackgroundColor3 = color
		end
	end
end

local function write(model: Model, words: string?)
	for _, side in { "Front", "Back" } do
		local face = (model:WaitForChild(side) :: any).Gui.Words
		for _, label in face:GetChildren() do
			if label:IsA("TextLabel") then
				label:Destroy()
			end
		end
		for _, box in if words then Signs.layout.decode(words) else {} do
			Signs.layout.add(face, box)
		end
	end
end

function Signs.new(id: string, tool: Tool, player: Player)
	local info = Config.Items[id]
	local model = props:WaitForChild(info.Model):Clone()
	local function draw()
		paint(model, info, tool:GetAttribute("Board") or 1, Sign.bright)
		write(model, if BlockedUsers.has(player.UserId) then nil else tool:GetAttribute("Words"))
	end
	local watching = {
		tool:GetAttributeChangedSignal("Words"):Connect(draw),
		tool:GetAttributeChangedSignal("Board"):Connect(draw),
	}
	model.Destroying:Once(function()
		for _, connection in watching do
			connection:Disconnect()
		end
	end)
	draw()
	return { hands = { Right = model } }
end

function Signs.burn() end

function Signs.show(id: string, view: ViewportFrame)
	local info = Config.Items[id]
	local model = props:WaitForChild(info.Model):Clone()
	paint(model, info, 1, 1)
	local lean = CFrame.Angles(0, 0, math.rad(-Sign.sampleTilt))
	local middle = CFrame.new(0, BOARD_MIDDLE, 0)
	model:PivotTo(middle * lean * middle:Inverse())
	model.Parent = view
	local label = props:WaitForChild("SignSample"):Clone()
	local tall = info.View.tall
	label.Text = info.Sample
	label.TextColor3 = Sign.Limits.Inks[info.SampleInk]
	label.Rotation = Sign.sampleTilt
	label.Size = UDim2.fromScale(BOARD_WIDE / tall, label.Size.Y.Scale)
	label.Position = UDim2.fromScale(0.5, 0.5 - (BOARD_MIDDLE - info.View.focus.Y) / tall)
	label.Visible = true
	label.Parent = view
end

return Signs
