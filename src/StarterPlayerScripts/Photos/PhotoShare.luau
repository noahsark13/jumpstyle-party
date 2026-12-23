local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))
local PhotoInspect = require(script.Parent.PhotoInspect)
local PhotoNotice = require(script.Parent.PhotoNotice)

local SENDING_TEXT = "..."
local SENT_TEXT = "Sent"

local player = Players.LocalPlayer
local panel = player:WaitForChild("PlayerGui"):WaitForChild("PhotoGui"):WaitForChild("Viewer"):WaitForChild("People")
local list = panel:WaitForChild("List")
local empty = panel:WaitForChild("Empty")
local template = panel:WaitForChild("Row")
local request = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Photo_Request")

local PhotoShare = {}

local sharing: string? = nil
local rows: { [Player]: GuiButton } = {}

local function count()
	empty.Visible = next(rows) == nil
	list.Visible = not empty.Visible
end

local function send(other: Player, row: GuiButton)
	local id = sharing
	if not id or row.State.Text ~= "" then
		return
	end
	row.State.Text = SENDING_TEXT
	local ok, answer = pcall(request.InvokeServer, request, "Share", id, other.UserId)
	local sent = ok and answer.ok
	row.State.Text = if sent then SENT_TEXT else ""
	PhotoNotice.say(if ok then answer.message else Config.Text.shareFailed)
end

local function add(other: Player)
	if other == player or rows[other] then
		return
	end
	local row = template:Clone()
	row.Name = other.Name
	row.Title.Text = other.DisplayName
	row.Handle.Text = `@{other.Name}`
	row.Avatar.Image = `rbxthumb://type=AvatarHeadShot&id={other.UserId}&w=48&h=48`
	row.State.Text = ""
	row.Visible = true
	row.Activated:Connect(function()
		send(other, row)
	end)
	row.Parent = list
	rows[other] = row
end

local function remove(other: Player)
	if rows[other] then
		rows[other]:Destroy()
		rows[other] = nil
	end
end

function PhotoShare.isOpen(): boolean
	return sharing ~= nil
end

function PhotoShare.close()
	sharing = nil
	panel.Visible = false
	for other in table.clone(rows) do
		remove(other)
	end
end

function PhotoShare.open(id: string)
	PhotoShare.close()
	sharing = id
	for _, other in Players:GetPlayers() do
		add(other)
	end
	count()
	PhotoInspect.placeBeside(panel)
	panel.Visible = true
end

Players.PlayerAdded:Connect(function(other)
	if sharing then
		add(other)
		count()
	end
end)
Players.PlayerRemoving:Connect(function(other)
	remove(other)
	count()
end)

PhotoShare.close()

return PhotoShare
