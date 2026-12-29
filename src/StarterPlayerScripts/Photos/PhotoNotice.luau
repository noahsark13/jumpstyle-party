local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))

local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("PhotoGui")
local notice = gui:WaitForChild("Notice")
local PhotoNotice = {}

local untilTime = 0

function PhotoNotice.say(text: string)
	notice.Text = text
	notice.Visible = true
	untilTime = os.clock() + Config.NoticeSeconds
end

function PhotoNotice.clear()
	notice.Visible = false
end

notice.Visible = false
RunService.Heartbeat:Connect(function(dt)
	if not gui.Enabled then
		untilTime += dt
	elseif notice.Visible and os.clock() > untilTime then
		notice.Visible = false
	end
end)

return PhotoNotice
