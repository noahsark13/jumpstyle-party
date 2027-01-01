local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerScripts = script.Parent.Parent
local BlockedUsers = require(PlayerScripts:WaitForChild("Profiles"):WaitForChild("BlockedUsers"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party"))
local SignPose = require(script.Parent:WaitForChild("SignPose"))
local TextLayout = require(PlayerScripts:WaitForChild("Photos"):WaitForChild("TextLayout"))

local Sign = Config.Sign
local BLACK = Color3.new()

local Signs = {}

Signs.layout = TextLayout.new(Sign.Limits)

local props = ReplicatedStorage:WaitForChild("PartyProps")

local function paint(model: Model, info: any, board: number, bright: number)
	local color = info.Boards[board]
	if info.Glows then
		for _, part in model:GetChildren() do
			local glow = part:GetAttribute("Glow")
			if glow then
				(part :: BasePart).Color = BLACK:Lerp(color, bright * glow)
			end
		end
	else
		(model:WaitForChild("Colored") :: BasePart).Color = color
	end
	for _, side in info.Sides do
		local sheet = (model:WaitForChild(side) :: any).Gui:FindFirstChild("Sheet")
		if sheet then
			sheet.BackgroundColor3 = color
		end
	end
end

local function write(model: Model, info: any, words: string?)
	for _, side in info.Sides do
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
		write(model, info, if BlockedUsers.has(player.UserId) then nil else tool:GetAttribute("Words"))
	end
	local watching = {
		tool:GetAttributeChangedSignal("Words"):Connect(draw),
		tool:GetAttributeChangedSignal("Board"):Connect(draw),
	}
	model.Destroying:Once(function()
		for _, connection in watching do
			connection:Disconnect()
		end
		if player.Character then
			SignPose.letGo(player.Character)
		end
	end)
	draw()
	return { hands = { Right = model }, hold = Sign.Holds[info.Hold], tool = tool, pose = SignPose.new() }
end

function Signs.place(sign: any, character: Model, root: BasePart, dt: number, dancing: boolean)
	local raised = sign.tool:GetAttribute("Raised") == true
	sign.hands.Right:PivotTo(SignPose.step(sign.pose, sign.hold, character, root, raised, dancing, dt))
end

function Signs.show(id: string, view: ViewportFrame)
	local info = Config.Items[id]
	local model = props:WaitForChild(info.Model):Clone()
	paint(model, info, 1, 1)
	local lean = CFrame.Angles(0, 0, math.rad(-Sign.sampleTilt))
	local middle = CFrame.new(0, info.Board.middle, 0)
	model:PivotTo(middle * lean * middle:Inverse())
	model.Parent = view
	local label = props:WaitForChild("SignSample"):Clone()
	local tall = info.View.tall
	label.Text = info.Sample
	label.TextColor3 = Sign.Limits.Inks[info.SampleInk]
	label.Rotation = Sign.sampleTilt
	label.Size = UDim2.fromScale(info.Board.wide / tall, info.Board.high / tall)
	label.Position = UDim2.fromScale(0.5, 0.5 - (info.Board.middle - info.View.focus.Y) / tall)
	label.Visible = true
	label.Parent = view
end

return Signs
