local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Inventory"))
local Titles = require(ReplicatedStorage.Config:WaitForChild("Titles"))

local TITLE = "Title"

local player = Players.LocalPlayer
local tag = ReplicatedStorage:WaitForChild("PartyProps"):WaitForChild("NameTag")
local toggleRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Title_Toggle") :: RemoteEvent

local TitleItems = {}

local function itemFor(id: string)
	local info = Titles.Items[id]
	local isOn = player:GetAttribute(TITLE) == id
	local function show(view: ViewportFrame)
		local label = tag[id]:Clone()
		label.AnchorPoint = Vector2.one / 2
		label.Position = UDim2.fromScale(0.5, 0.5)
		label.Size = UDim2.fromScale(Titles.Preview.Wide, Titles.Preview.Tall)
		label.Visible = true
		label.Parent = view
		return nil
	end
	return {
		key = `Title{id}`,
		tab = "Titles",
		short = info.Name,
		name = info.Name,
		about = "",
		accent = info.Accent,
		isOn = isOn,
		state = if isOn then Inventory.OnText else Inventory.OffText,
		stamp = "",
		draw = show,
		show = show,
		toggle = function()
			toggleRemote:FireServer(id)
		end,
	}
end

function TitleItems.items(): { any }
	local items = {}
	for _, id in Titles.Order do
		if player:GetAttribute(Titles.Items[id].Attribute) then
			table.insert(items, itemFor(id))
		end
	end
	return items
end

function TitleItems.start(changed: () -> ())
	player:GetAttributeChangedSignal(TITLE):Connect(changed)
	for _, id in Titles.Order do
		player:GetAttributeChangedSignal(Titles.Items[id].Attribute):Connect(changed)
	end
end

return TitleItems
