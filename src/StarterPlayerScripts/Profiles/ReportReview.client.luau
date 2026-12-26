local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Reports"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))

local MARGIN = 24

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("ReportsGui")
local openButton = gui:WaitForChild("Open")
local badge = openButton:WaitForChild("Badge")
local panel = gui:WaitForChild("Panel")
local list = panel:WaitForChild("List")
local empty = panel:WaitForChild("Empty")
local notice = panel:WaitForChild("Notice")
local template = gui:WaitForChild("Templates"):WaitForChild("Report")
local request = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Report_Request")

local deciding = false

local function ask(action: string, key: string?): any
	local ok, answer = pcall(request.InvokeServer, request, action, key)
	return if ok then answer else { ok = false, message = Config.Text.failed }
end

local function setCount(count: number)
	badge.Text = tostring(count)
	badge.Visible = count > 0
	openButton.Visible = player:GetAttribute("PhotoModerator") == true and (count > 0 or panel.Visible)
end

local function clear()
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local draw

local function decide(action: string, key: string)
	if deciding then
		return
	end
	deciding = true
	local answer = ask(action, key)
	deciding = false
	notice.Text = answer.message or ""
	draw()
end

draw = function()
	local answer = ask("Queue")
	if not answer.ok then
		notice.Text = answer.message or ""
		return
	end
	clear()
	empty.Visible = answer.count == 0
	setCount(answer.count)
	for index, post in answer.posts do
		local row = template:Clone()
		row.LayoutOrder = index
		row.Author.Text = post.name or tostring(post.by)
		row.About.Text = `{post.kind}, reported by {post.reports}`
		row.Body.Text = post.text
		row.Body.Visible = post.text ~= ""
		row.Picture.Visible = post.image ~= nil and player:GetAttribute("PhotoSharing") == true
		if row.Picture.Visible then
			row.Picture.Image = `rbxassetid://{post.image}`
		end
		row.Choices.Keep.Activated:Connect(function()
			decide("Keep", post.key)
		end)
		row.Choices.TakeDown.Activated:Connect(function()
			decide("Remove", post.key)
		end)
		row.Parent = list
	end
end

local function close()
	panel.Visible = false
	clear()
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
	setCount(tonumber(badge.Text) or 0)
end

openButton.Activated:Connect(function()
	if panel.Visible then
		close()
		return
	end
	notice.Text = ""
	empty.Visible = false
	panel.Visible = true
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = panel.Close
	end
	draw()
end)
panel:WaitForChild("Close").Activated:Connect(close)

local function fitScreen()
	local room = (Headset.room(gui) - Vector2.new(MARGIN, MARGIN))
		/ Vector2.new(panel.Size.X.Offset, panel.Size.Y.Offset)
	panel.UIScale.Scale = math.min(1, room.X, room.Y)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()

panel.Visible = false
setCount(0)
while true do
	if player:GetAttribute("PhotoModerator") == true and not panel.Visible then
		local answer = ask("Count")
		if answer.ok and not panel.Visible then
			setCount(answer.count)
		end
	end
	task.wait(Config.RefreshSeconds)
end
