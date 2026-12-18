local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("JuiceBar"))

local ICE_TINT = Color3.fromRGB(230, 245, 255)
local ICE_TINT_AMOUNT = 0.75
local FILL_WIDTH = 0.26
local FILL_MAX_HEIGHT = 0.38
local FILL_MIN_HEIGHT = 0.02

local tool = script.Parent
local handle = tool:WaitForChild("Handle")
local fill = handle:WaitForChild("LiquidFill")
local sipRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("JB_Sip")

local function updateVisual()
	local fraction = math.clamp(tool:GetAttribute("SipsLeft") / Config.SipsPerDrink, 0, 1)
	local color = tool:GetAttribute("DrinkColor")
	fill.Size = Vector3.new(FILL_WIDTH, math.max(FILL_MIN_HEIGHT, FILL_MAX_HEIGHT * fraction), FILL_WIDTH)
	fill.Color = color
	fill.Transparency = if fraction < 0.05 then 1 else 0.08
	for _, child in handle:GetChildren() do
		if child:IsA("BasePart") and string.sub(child.Name, 1, 3) == "Ice" then
			child.Color = color:Lerp(ICE_TINT, ICE_TINT_AMOUNT)
		end
	end
end

tool:GetAttributeChangedSignal("DrinkColor"):Connect(updateVisual)
tool:GetAttributeChangedSignal("SipsLeft"):Connect(updateVisual)
updateVisual()

local sipping = false
tool.Activated:Connect(function()
	if sipping or tool:GetAttribute("SipsLeft") <= 0 then
		return
	end
	sipping = true
	sipRemote:FireServer()
	task.wait(Config.SipCooldownSeconds)
	sipping = false
end)
