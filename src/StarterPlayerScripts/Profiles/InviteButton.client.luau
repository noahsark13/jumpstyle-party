local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Cash"))
local Money = require(ReplicatedStorage:WaitForChild("Cash"):WaitForChild("Money"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("InviteGui")
local button = gui:WaitForChild("Open")
local label = button:WaitForChild("Label")
local reportsButton = playerGui:WaitForChild("ReportsGui"):WaitForChild("Open")

local asking = false

local function place()
	local wide = gui.AbsoluteSize.X >= Config.Counter.TopRowFrom
	local side = if wide then "TopRow" else "Below"
	button.Size = button:GetAttribute(side)
	label.Visible = wide
	button.Bill.Visible = wide
	button.Icon.Visible = not wide
	reportsButton.Position = reportsButton:GetAttribute(side)
end

button.Activated:Connect(function()
	if asking then
		return
	end
	asking = true
	local ok, result = pcall(function()
		if not SocialService:CanSendGameInviteAsync(player) then
			return false
		end
		SocialService:PromptGameInvite(player)
		return true
	end)
	asking = false
	if not ok then
		warn(`[Invite] Couldn't open the invite window: {result}`)
	elseif not result then
		warn("[Invite] This account can't send invites here")
	end
end)

local reward = `+{Money.plain(Config.Invite.Amount)}`
label.Text = `<font color="#{Config.Counter.GainColor:ToHex()}">{reward}</font>  Invite Friends`
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
place()
