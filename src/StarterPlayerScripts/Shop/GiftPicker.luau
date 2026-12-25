local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local HEADSHOT = "rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48"

local player = Players.LocalPlayer

local GiftPicker = {}

local panel: Frame
local onPicked: (Player) -> ()
local rows: { [Player]: GuiButton } = {}

local function count()
	panel.Empty.Visible = next(rows) == nil
	panel.List.Visible = not panel.Empty.Visible
end

local function add(other: Player)
	if other == player and not RunService:IsStudio() then
		return
	end
	local row = panel.Row:Clone()
	row.Name = other.Name
	row.Title.Text = other.DisplayName
	row.Handle.Text = `@{other.Name}`
	row.Avatar.Image = string.format(HEADSHOT, other.UserId)
	row.State.Text = ""
	row.Visible = true
	row.Activated:Connect(function()
		GiftPicker.close()
		onPicked(other)
	end)
	row.Parent = panel.List
	rows[other] = row
end

local function remove(other: Player)
	if rows[other] then
		rows[other]:Destroy()
		rows[other] = nil
	end
end

function GiftPicker.isOpen(): boolean
	return panel.Visible
end

function GiftPicker.close()
	panel.Visible = false
	for other in table.clone(rows) do
		remove(other)
	end
end

function GiftPicker.open()
	GiftPicker.close()
	for _, other in Players:GetPlayers() do
		add(other)
	end
	count()
	panel.Visible = true
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		local _, first = next(rows)
		GuiService.SelectedObject = first
	end
end

function GiftPicker.start(frame: Frame, picked: (Player) -> ())
	panel = frame
	onPicked = picked
	Players.PlayerAdded:Connect(function(other: Player)
		if panel.Visible then
			add(other)
			count()
		end
	end)
	Players.PlayerRemoving:Connect(function(other: Player)
		remove(other)
		count()
	end)
end

return GiftPicker
