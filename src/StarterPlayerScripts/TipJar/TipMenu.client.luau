local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("TipJar"))
local Tips = require(ReplicatedStorage.Config:WaitForChild("Profiles")).Tips

local ROBUX = "\u{E002}"
local HEADSHOT = "rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"
local FAILED = "Couldn't reach the server"

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("TipMenu")
local panel = gui:WaitForChild("Panel")
local amounts = panel:WaitForChild("Amounts")
local note = panel:WaitForChild("Note")
local template = gui:WaitForChild("Templates"):WaitForChild("Amount")
local requestRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Profile_Request") :: RemoteFunction

local jar: Model? = nil
local sending = false

local function close()
	jar = nil
	panel.Visible = false
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

local function say(problem: string?)
	note.Text = problem or ""
	note.Visible = problem ~= nil
	panel.Size = panel:GetAttribute(if problem then "Tall" else "Short")
end

local function open(model: Model)
	jar = model
	panel.Title.Text = string.format(Config.MenuTitle, model:GetAttribute("OwnerName"))
	panel.Picture.Image = string.format(HEADSHOT, model:GetAttribute("Owner"))
	say(nil)
	panel.Visible = true
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = amounts:FindFirstChildWhichIsA("GuiButton")
	end
end

local function send(amount: number)
	local model = jar
	if not model or sending then
		return
	end
	sending = true
	local ok, reply = pcall(function()
		return requestRemote:InvokeServer("Tip", model:GetAttribute("Owner"), amount)
	end)
	sending = false
	if jar ~= model then
		return
	elseif ok and reply.ok then
		close()
	else
		say(if ok and reply.message then reply.message else FAILED)
	end
end

for index, amount in Tips.Amounts do
	local button = template:Clone()
	button.Name = `Amount{index}`
	button.LayoutOrder = index
	button.Label.Text = `{ROBUX} {amount}`
	button.Visible = true
	button.Activated:Connect(function()
		send(amount)
	end)
	button.Parent = amounts
end

panel:WaitForChild("Close").Activated:Connect(close)
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	local model = prompt:FindFirstAncestorOfClass("Model")
	if prompt.Name ~= Config.Prompt.Name or not model or model:GetAttribute("Owner") == player.UserId then
		return
	elseif jar == model then
		close()
	else
		open(model)
	end
end)
RunService.Heartbeat:Connect(function()
	if not jar then
		return
	end
	local root = player.Character and player.Character.PrimaryPart
	local isNear = root ~= nil
		and jar.Parent ~= nil
		and (root.Position - jar:GetPivot().Position).Magnitude <= Config.LeaveDistance
	if not isNear or player:GetAttribute("GameView") or player:GetAttribute("PassedOut") then
		close()
	end
end)
