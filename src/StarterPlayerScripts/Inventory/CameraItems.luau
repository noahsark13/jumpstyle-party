local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CameraShelf = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("CameraShelf"))
local Inventory = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Inventory"))

local player = Players.LocalPlayer
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Photo_Action")

local CameraItems = {}

function CameraItems.items(): { any }
	local items = {}
	for _, camera in CameraShelf.owned() do
		local info = CameraShelf.describe(camera.look)
		table.insert(items, {
			key = `Camera/{camera.id}`,
			tab = "Cameras",
			short = info.short,
			name = info.name,
			about = info.about,
			accent = info.accent,
			isOn = camera.out,
			state = if camera.out then Inventory.OnText else Inventory.OffText,
			note = if camera.shots then string.format(Inventory.ShotsText, camera.shots) else nil,
			stamp = "",
			draw = info.show,
			show = info.show,
			toggle = function()
				actionRemote:FireServer("Carry", camera.id)
			end,
		})
	end
	return items
end

function CameraItems.start(changed: () -> ())
	player:GetAttributeChangedSignal("Cameras"):Connect(changed)
end

return CameraItems
