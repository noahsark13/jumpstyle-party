local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))
local PhotoPaper = require(script.Parent.PhotoPaper)
local PhotoUploader = require(script.Parent.PhotoUploader)
local PhotoViewer = require(script.Parent.PhotoViewer)

local PER_PAGE = Config.Album.PerPage
local PER_SPREAD = PER_PAGE * 2
local MARGIN = 24
local TILTS = { -2.5, 1.5, 2, -1.5, 1, -2, -1, 2.5 }

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("PhotoAlbum")
local book = gui:WaitForChild("Book")
local pages = { book:WaitForChild("Left"), book:WaitForChild("Right") }
local template = gui:WaitForChild("Templates"):WaitForChild("Photo")
local saveButton = book:WaitForChild("Save")
local hint = book:WaitForChild("Hint")
local openButton = gui:WaitForChild("Open")
local badge = openButton:WaitForChild("Badge")
local toggle = gui:WaitForChild("AlbumControls"):WaitForChild("Toggle")

local PhotoAlbum = {}

local ids: { string } = {}
local spread = 1
local pinning = false
local yielding = false
local shown: { [number]: string } = {}
local mounts: { [number]: GuiObject } = {}
local picked: { [string]: boolean } = {}

local function unsavedIds(onlyPicked: boolean): { string }
	local found = {}
	for _, id in ids do
		if PhotoPaper.isUnsaved(id) and (picked[id] or not onlyPicked) then
			table.insert(found, id)
		end
	end
	return found
end

local function drawPicks()
	local unsaved = #unsavedIds(false)
	local chosen = #unsavedIds(true)
	badge.Visible = unsaved > 0
	badge.Text = tostring(unsaved)
	hint.Visible = unsaved > 0
	saveButton.Visible = unsaved > 0
	saveButton.Text = if chosen > 0 then `Save {chosen}` else `Save all {unsaved}`
	for index, mount in mounts do
		local id = shown[index]
		mount.Pick.Visible = PhotoPaper.isUnsaved(id)
		mount.Pick.Tick.Visible = picked[id] == true
	end
end

local function spreadCount(): number
	return math.max(math.ceil(#ids / PER_SPREAD), 1)
end

local function clear()
	for index, mount in mounts do
		mount:Destroy()
		mounts[index] = nil
		shown[index] = nil
	end
end

local function pick(id: string)
	book.Visible = false
	PhotoViewer.open(id, {
		kind = if pinning then "Pin" else "Album",
		onClose = PhotoAlbum.show,
		onPinned = PhotoAlbum.close,
	})
end

local function mount(index: number, id: string)
	local button = template:Clone()
	button.LayoutOrder = index
	button.Holder.Rotation = TILTS[(index - 1) % #TILTS + 1]
	button.Activated:Connect(function()
		pick(id)
	end)
	button.Pick.Activated:Connect(function()
		picked[id] = not picked[id]
		drawPicks()
	end)
	button.Parent = pages[if index > PER_PAGE then 2 else 1]
	PhotoPaper.make(id, button.Holder)
	mounts[index] = button
	shown[index] = id
end

local function draw()
	spread = math.clamp(spread, 1, spreadCount())
	book.Title.Text = if pinning then "Pick a photo to pin" else "Photo album"
	book.Count.Text = `{#ids} of {Config.Album.Most}`
	book.Empty.Visible = #ids == 0
	book.Previous.Visible = spread > 1
	book.Next.Visible = spread < spreadCount()
	for index = 1, PER_SPREAD do
		local id = ids[#ids + 1 - ((spread - 1) * PER_SPREAD + index)]
		if shown[index] ~= id then
			if mounts[index] then
				mounts[index]:Destroy()
				mounts[index] = nil
				shown[index] = nil
			end
			if id then
				mount(index, id)
			end
		end
	end
	drawPicks()
end

local function fit()
	local size = Headset.room(gui)
	local wanted = book.Size
	book.UIScale.Scale = math.min(1, (size.X - MARGIN) / wanted.X.Offset, (size.Y - MARGIN) / wanted.Y.Offset)
end

function PhotoAlbum.show()
	if yielding then
		return
	end
	fit()
	gui:SetAttribute("Open", true)
	book.Visible = true
	draw()
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = mounts[1] or book.Close
	end
end

function PhotoAlbum.close()
	gui:SetAttribute("Open", false)
	book.Visible = false
	pinning = false
	clear()
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

function PhotoAlbum.open(toPin: boolean)
	if PhotoViewer.isOpen() then
		PhotoViewer.close()
	end
	pinning = toPin
	spread = 1
	PhotoAlbum.show()
end

function PhotoAlbum.setIds(list: { string })
	ids = list
	if book.Visible then
		draw()
	else
		drawPicks()
	end
end

local function turn(by: number)
	spread += by
	draw()
end

book:WaitForChild("Previous").Activated:Connect(function()
	turn(-1)
end)
book:WaitForChild("Next").Activated:Connect(function()
	turn(1)
end)
saveButton.Activated:Connect(function()
	local chosen = unsavedIds(true)
	PhotoUploader.save(if #chosen > 0 then chosen else unsavedIds(false))
end)
PhotoPaper.Changed:Connect(drawPicks)
book:WaitForChild("Close").Activated:Connect(PhotoAlbum.close)

local function isBusy(): any
	return player:GetAttribute("GameView") or player:GetAttribute("CameraUp") or player:GetAttribute("PassedOut")
end

toggle.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() or isBusy() then
		return
	elseif PhotoViewer.isOpen() then
		PhotoViewer.close()
	elseif book.Visible then
		PhotoAlbum.close()
	else
		PhotoAlbum.open(false)
	end
end)

for _, name in { "GameView", "CameraUp", "PassedOut" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		if player:GetAttribute(name) then
			if PhotoViewer.isOpen() then
				PhotoViewer.close()
			end
			PhotoAlbum.close()
		end
	end)
end

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(fit)
fit()
book.Visible = false
RunService.PreRender:Connect(function()
	openButton.Visible = MenuKit.isReady()
	if gui:GetAttribute("Open") and not book.Visible and not PhotoViewer.isOpen() then
		gui:SetAttribute("Open", false)
	end
end)
MenuKit.closeForOthers(gui, function()
	yielding = true
	if PhotoViewer.isOpen() then
		PhotoViewer.close()
	end
	PhotoAlbum.close()
	yielding = false
end)
MenuKit.dock(openButton)

return PhotoAlbum
