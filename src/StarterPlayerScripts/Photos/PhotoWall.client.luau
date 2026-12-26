local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local HiddenPhotos = require(script.Parent.HiddenPhotos)
local PhotoAlbum = require(script.Parent.PhotoAlbum)
local PhotoBack = require(script.Parent.PhotoBack)
local PhotoPaper = require(script.Parent.PhotoPaper)
local PhotoViewer = require(script.Parent.PhotoViewer)

local CHECK_SECONDS = 0.4
local BUILD_SECONDS = 0.05

local Wall = Config.Wall
local player = Players.LocalPlayer
local pinned = ReplicatedStorage:WaitForChild("PhotoWall")
local place = Workspace:WaitForChild("Club"):WaitForChild("PhotoWall")
local board = place:WaitForChild("Board")
local prompt = place:WaitForChild("Stand"):WaitForChild("Prompt")
local gui = player:WaitForChild("PlayerGui"):WaitForChild("PhotoWallGui")
local area = gui:WaitForChild("Area")
local template = gui:WaitForChild("Templates"):WaitForChild("Pinned")

local mounts: { [string]: GuiObject } = {}
local cells = {}
local cellOf: { [GuiObject]: any } = {}
local openers: { [GuiObject]: () -> () } = {}
local hovered: GuiObject? = nil

for row = 1, Wall.Rows do
	local skipped = Wall.Narrow[row] or 0
	for column = 1 + skipped, Wall.Columns - skipped do
		local random = Random.new(row * 101 + column)
		local x = (column - (Wall.Columns + 1) / 2) * Wall.Pitch.X
		local y = Wall.Lowest + (row - 1) * Wall.Pitch.Y
		table.insert(cells, {
			x = x + random:NextNumber(-Wall.Shift, Wall.Shift),
			y = y + random:NextNumber(-Wall.Shift, Wall.Shift),
			tilt = random:NextNumber(-Wall.MostTilt, Wall.MostTilt),
			rank = Vector2.new(x, y - Wall.StartHeight).Magnitude + random:NextNumber(),
		})
	end
end
table.sort(cells, function(first, second)
	return first.rank < second.rank
end)

local function isBusy(): any
	return PhotoViewer.isOpen() or player:GetAttribute("CameraUp") or player:GetAttribute("GameView")
end

local function pointed(): Vector2?
	local camera = Workspace.CurrentCamera
	local mouse = UserInputService:GetMouseLocation()
	local ray = if Headset.on() then Headset.pointer() else camera:ViewportPointToRay(mouse.X, mouse.Y)
	local from = board.CFrame:PointToObjectSpace(ray.Origin)
	local along = board.CFrame:VectorToObjectSpace(ray.Direction)
	local face = -board.Size.Z / 2
	local distance = (face - from.Z) / along.Z
	if from.Z > face or distance <= 0 or distance > Wall.ShowDistance then
		return nil
	end
	local ignore = RaycastParams.new()
	ignore.FilterDescendantsInstances = { player.Character, board }
	if Workspace:Raycast(ray.Origin, ray.Direction * (distance - Wall.ClearGap), ignore) then
		return nil
	end
	local at = from + along * distance
	return Vector2.new(-at.X, at.Y + board.Position.Y)
end

local function underPointer(): GuiObject?
	if next(mounts) == nil or isBusy() or UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		return nil
	end
	local at = pointed()
	if not at then
		return nil
	end
	local halfX = template.Size.X.Scale * board.Size.X / 2
	local halfY = template.Size.Y.Scale * board.Size.Y / 2
	local top = nil
	for button, cell in cellOf do
		local inside = math.abs(at.X - cell.x) <= halfX and math.abs(at.Y - cell.y) <= halfY
		if inside and (not top or button.LayoutOrder > top.LayoutOrder) then
			top = button
		end
	end
	return top
end

local function drawHover()
	local top = underPointer()
	if top == hovered then
		return
	end
	if hovered then
		hovered.ZIndex = hovered.LayoutOrder
		hovered.UIScale.Scale = 1
		hovered.Holder.UIStroke.Enabled = false
	end
	hovered = top
	player:SetAttribute("PhotoHover", top ~= nil)
	if top then
		top.ZIndex = Wall.Slots + 1
		top.UIScale.Scale = Wall.HoverScale
		top.Holder.UIStroke.Enabled = true
	end
end

local function remove(id: string)
	if mounts[id] then
		cellOf[mounts[id]] = nil
		openers[mounts[id]] = nil
		drawHover()
		mounts[id]:Destroy()
		mounts[id] = nil
	end
end

local function mount(item: Instance)
	local id = item.Name
	local slot = item:GetAttribute("Slot")
	local cell = cells[slot]
	if not cell then
		return
	end
	local button = template:Clone()
	button.Name = id
	button.Position = UDim2.fromScale(0.5 + cell.x / board.Size.X, 0.5 - (cell.y - board.Position.Y) / board.Size.Y)
	button.Rotation = cell.tilt
	button.ZIndex = slot
	button.LayoutOrder = slot
	cellOf[button] = cell
	openers[button] = function()
		if isBusy() then
			return
		end
		PhotoViewer.open(id, {
			kind = "Wall",
			back = if player:GetAttribute("PhotoSharing") then PhotoBack.decode(item:GetAttribute("Back")) else {},
			from = board.CFrame
				* CFrame.new(-cell.x, cell.y - board.Position.Y, -board.Size.Z / 2)
				* CFrame.Angles(0, 0, math.rad(cell.tilt)),
			mine = item:GetAttribute("By") == player.UserId or player:GetAttribute("PhotoModerator") == true,
		})
	end
	button.Activated:Connect(openers[button])
	button.Parent = area
	local function drawImage()
		local image = item:GetAttribute("Image")
		if image then
			PhotoPaper.setImage(id, image, 0)
		end
	end
	item:GetAttributeChangedSignal("Image"):Connect(drawImage)
	drawImage()
	PhotoPaper.make(id, button.Holder)
	mounts[id] = button
end

RunService.RenderStepped:Connect(drawHover)
UserInputService.InputBegan:Connect(function(input, processed)
	if input.UserInputType == Enum.UserInputType.MouseButton1 and not processed and hovered then
		openers[hovered]()
	end
end)
prompt.Triggered:Connect(function()
	PhotoAlbum.open(true)
end)
pinned.ChildRemoved:Connect(function(item)
	remove(item.Name)
end)
gui.Adornee = board

while true do
	local away = (Workspace.CurrentCamera.CFrame.Position - board.Position).Magnitude
	if away < Wall.ShowDistance then
		for _, item in pinned:GetChildren() do
			if HiddenPhotos.has(item.Name, item:GetAttribute("By")) then
				remove(item.Name)
			elseif not mounts[item.Name] then
				mount(item)
				task.wait(BUILD_SECONDS)
			end
		end
	elseif away > Wall.HideDistance then
		for id in table.clone(mounts) do
			remove(id)
		end
	end
	task.wait(CHECK_SECONDS)
end
