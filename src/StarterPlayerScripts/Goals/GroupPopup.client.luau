local GroupService = game:GetService("GroupService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Group"))
local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))

local MEMBER = "GroupMember"
local WAIT_STEP = 0.5

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("GroupReward")
local daily = playerGui:WaitForChild("DailyReward")
local panel = gui:WaitForChild("Panel")
local joinButton = panel:WaitForChild("Join")
local joinedRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Group_Joined") :: RemoteEvent

local open = false
local joining = false

local function setOpen(value: boolean)
	open = value and MenuKit.isReady()
	gui:SetAttribute("Open", open)
	panel.Visible = open
	local selected = GuiService.SelectedObject
	if open and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = joinButton
	elseif not open and selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

local function close()
	setOpen(false)
end

local function join()
	if joining then
		return
	end
	joining = true
	MenuKit.setButton(joinButton, Config.Text.Joining, false)
	local ok, status = pcall(GroupService.PromptJoinAsync, GroupService, Config.Id)
	joining = false
	MenuKit.setButton(joinButton, Config.Text.Join, true)
	if not ok then
		warn(`[Group] Join prompt failed: {status}`)
	elseif status == Enum.GroupMembershipStatus.Joined or status == Enum.GroupMembershipStatus.AlreadyMember then
		joinedRemote:FireServer()
		close()
	end
end

local function greet()
	while player:GetAttribute(MEMBER) == nil or not daily:GetAttribute("Greeted") do
		task.wait(WAIT_STEP)
	end
	task.wait(Config.OpenAfterSeconds)
	while not player:GetAttribute(MEMBER) and not open do
		if gui.Enabled and not MenuKit.isAnyOpen() then
			setOpen(true)
		end
		task.wait(WAIT_STEP)
	end
end

panel:WaitForChild("Rewards"):WaitForChild("Snowballs").Visible = Config.WinterMonths[os.date("!*t").month] == true
MenuKit.setButton(joinButton, Config.Text.Join, true)
joinButton.Activated:Connect(join)
panel:WaitForChild("Close").Activated:Connect(close)
player:GetAttributeChangedSignal(MEMBER):Connect(function()
	if player:GetAttribute(MEMBER) then
		close()
	end
end)
RunService.PreRender:Connect(function()
	if open and not MenuKit.isReady() then
		close()
	end
end)
MenuKit.closeForOthers(gui, close)
MenuKit.fitScreen(gui, panel)
task.spawn(greet)
