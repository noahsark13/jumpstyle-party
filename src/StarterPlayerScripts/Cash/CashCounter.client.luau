local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Cash"))
local Money = require(ReplicatedStorage:WaitForChild("Cash"):WaitForChild("Money"))

local BALANCE_ATTRIBUTE = "Cash"
local SHOP_TAB = "Cash"
local STICKS = { [Enum.KeyCode.Thumbstick1] = true, [Enum.KeyCode.Thumbstick2] = true }
local Counter = Config.Counter
local FADE = TweenInfo.new(Counter.FadeSeconds)

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("CashGui")
local pill = gui:WaitForChild("Pill")
local balanceLabel = pill:WaitForChild("Balance")
local gain = gui:WaitForChild("Gain")
local openShop = player.PlayerGui:WaitForChild("ShopMenu"):WaitForChild("OpenAt") :: BindableEvent
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local changedRemote = remotes:WaitForChild("Cash_Changed") :: RemoteEvent
local activeRemote = remotes:WaitForChild("Cash_Active") :: RemoteEvent

local shown: number? = nil
local rolling: RBXScriptConnection? = nil
local gainId = 0
local toldActiveAt = -math.huge

local function showPill()
	pill.Visible = type(player:GetAttribute(BALANCE_ATTRIBUTE)) == "number" and not player:GetAttribute("BoothView")
end

local function place()
	local side = if gui.AbsoluteSize.X >= Counter.TopRowFrom then "TopRow" else "Below"
	pill.Position = pill:GetAttribute(side)
	gain.Position = gain:GetAttribute(side)
end

local function roll()
	local balance = player:GetAttribute(BALANCE_ATTRIBUTE)
	if type(balance) ~= "number" then
		return
	end
	showPill()
	if rolling then
		rolling:Disconnect()
		rolling = nil
	end
	local from = shown or balance
	local started = os.clock()
	local function step()
		local share = math.min(1, (os.clock() - started) / Counter.RollSeconds)
		shown = from + (balance - from) * TweenService:GetValue(share, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		balanceLabel.Text = Money.plain(math.round(shown :: number))
		if share >= 1 and rolling then
			rolling:Disconnect()
			rolling = nil
		end
	end
	rolling = RunService.RenderStepped:Connect(step)
	step()
end

local function showGain(amount: number, reason: string?)
	gainId += 1
	local id = gainId
	while not gui.Enabled do
		gui:GetPropertyChangedSignal("Enabled"):Wait()
	end
	if id ~= gainId then
		return
	end
	local signed = `{if amount < 0 then "-" else "+"}{Money.format(math.abs(amount))}`
	gain.Text = if reason then `{signed}  {reason}` else signed
	gain.TextColor3 = if amount < 0 then Counter.SpendColor else Counter.GainColor
	gain.TextTransparency = 1
	gain.Visible = true
	TweenService:Create(gain, FADE, { TextTransparency = 0 }):Play()
	task.wait(Counter.GainSeconds)
	if id ~= gainId then
		return
	end
	local fade = TweenService:Create(gain, FADE, { TextTransparency = 1 })
	fade:Play()
	fade.Completed:Wait()
	if id == gainId then
		gain.Visible = false
	end
end

local function noteActive()
	local now = os.clock()
	if now - toldActiveAt >= Config.ActiveGapSeconds then
		toldActiveAt = now
		activeRemote:FireServer()
	end
end

pill.Activated:Connect(function()
	openShop:Fire(SHOP_TAB)
end)
changedRemote.OnClientEvent:Connect(showGain)
player:GetAttributeChangedSignal(BALANCE_ATTRIBUTE):Connect(roll)
player:GetAttributeChangedSignal("BoothView"):Connect(showPill)
UserInputService.InputBegan:Connect(noteActive)
UserInputService.InputChanged:Connect(function(input)
	if not STICKS[input.KeyCode] or input.Position.Magnitude >= Config.StickLeast then
		noteActive()
	end
end)

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)

place()
noteActive()
roll()
