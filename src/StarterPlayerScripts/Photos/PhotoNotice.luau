local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))

local notice = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("PhotoGui"):WaitForChild("Notice")
local PhotoNotice = {}

local untilTime = 0

function PhotoNotice.say(text: string)
	notice.Text = text
	notice.Visible = true
	untilTime = os.clock() + Config.NoticeSeconds
end

notice.Visible = false
RunService.Heartbeat:Connect(function()
	if notice.Visible and os.clock() > untilTime then
		notice.Visible = false
	end
end)

return PhotoNotice
