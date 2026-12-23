local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))
local HiddenPhotos = require(script.Parent.HiddenPhotos)
local PhotoBack = require(script.Parent.PhotoBack)
local PhotoEditor = require(script.Parent.PhotoEditor)
local PhotoInspect = require(script.Parent.PhotoInspect)
local PhotoNotice = require(script.Parent.PhotoNotice)
local PhotoPaper = require(script.Parent.PhotoPaper)
local PhotoRecords = require(script.Parent.PhotoRecords)
local PhotoShare = require(script.Parent.PhotoShare)
local PhotoUploader = require(script.Parent.PhotoUploader)
local Reports = require(ReplicatedStorage.Config:WaitForChild("Reports"))

local BIN_TEXT = "Throw away"
local DOWN_TEXT = "Take down"
local REPORT_TEXT = "Report"
local SURE_TEXT = "Really?"
local PIN_TEXT = "Pin it"
local BACK_TEXT = "Turn over"
local FRONT_TEXT = "See the photo"
local SWAP_TEXT = "Replace mine"
local PINNING_TEXT = "Pinning..."

export type Options = {
	kind: "Album" | "Pin" | "Wall",
	back: { PhotoBack.Box }?,
	mine: boolean?,
	from: CFrame?,
	onClose: (() -> ())?,
	onPinned: (() -> ())?,
}

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("PhotoGui")
local viewer = gui:WaitForChild("Viewer")
local buttons = viewer:WaitForChild("Buttons")
local pinButton = buttons:WaitForChild("Pin")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local actionRemote = remotes:WaitForChild("Photo_Action")
local request = remotes:WaitForChild("Photo_Request")
local pinned = ReplicatedStorage:WaitForChild("PhotoWall")

local PhotoViewer = {}

local viewing: string? = nil
local options: Options? = nil
local sureUntil = 0
local reportUntil = 0
local reportable = false
local pinning = false

local function hasPinned(): boolean
	for _, item in pinned:GetChildren() do
		if item:GetAttribute("By") == player.UserId then
			return true
		end
	end
	return false
end

function PhotoViewer.close()
	local onClose = options and options.onClose
	viewing = nil
	options = nil
	PhotoShare.close()
	PhotoEditor.close()
	PhotoInspect.close()
	viewer.Visible = false
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
	if onClose then
		onClose()
	end
end

function PhotoViewer.isOpen(): boolean
	return viewing ~= nil
end

function PhotoViewer.open(id: string, wanted: Options)
	if viewing then
		PhotoViewer.close()
	end
	viewing = id
	options = wanted
	sureUntil = 0
	reportUntil = 0
	reportable = wanted.kind == "Wall" and not wanted.mine
	local writing = wanted.kind == "Pin"
	local back = PhotoInspect.open(id, {
		back = wanted.back or {},
		from = wanted.from,
		writing = writing,
		onPress = if writing then PhotoEditor.press else nil,
		onTap = if writing then PhotoEditor.tap else nil,
	})
	if writing then
		PhotoEditor.open(back)
	end
	local album = wanted.kind == "Album"
	pinButton.Visible = writing
	buttons.Turn.Visible = true
	buttons.Hold.Visible = album
	buttons.Bin.Visible = album or wanted.mine == true
	if album then
		task.spawn(function()
			local record = PhotoRecords.get(id)
			if viewing == id and options == wanted then
				reportable = record ~= nil and record.by ~= player.UserId
			end
		end)
	end
	buttons.Share.Visible = false
	buttons.Save.Visible = false
	viewer.Visible = true
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = buttons.Close
	end
end

RunService.Heartbeat:Connect(function()
	if not viewing or not options then
		return
	end
	local album = options.kind == "Album"
	local unsaved = PhotoPaper.isUnsaved(viewing)
	buttons.Share.Visible = album and not unsaved
	buttons.Save.Visible = unsaved and options.kind ~= "Wall"
	pinButton.Visible = options.kind == "Pin" and not unsaved
	buttons.Report.Visible = reportable
	buttons.Report.Text = if os.clock() < reportUntil then SURE_TEXT else REPORT_TEXT
	buttons.Bin.Text = if os.clock() < sureUntil then SURE_TEXT elseif album then BIN_TEXT else DOWN_TEXT
	local backShown = PhotoInspect.showsBack()
	PhotoEditor.show(options.kind == "Pin" and backShown)
	buttons.Turn.Text = if backShown then FRONT_TEXT else BACK_TEXT
	pinButton.Text = if pinning then PINNING_TEXT elseif hasPinned() then SWAP_TEXT else PIN_TEXT
end)

local function ask(action: string, id: string, back: { { any } }?): boolean
	local ok, answer = pcall(request.InvokeServer, request, action, id, back)
	PhotoNotice.say(if ok then answer.message else Config.Text.wallFailed)
	return ok and answer.ok
end

buttons:WaitForChild("Turn").Activated:Connect(PhotoInspect.turnOver)
buttons:WaitForChild("Close").Activated:Connect(PhotoViewer.close)
buttons:WaitForChild("Share").Activated:Connect(function()
	if PhotoShare.isOpen() then
		PhotoShare.close()
	elseif viewing then
		PhotoShare.open(viewing)
	end
end)
buttons:WaitForChild("Hold").Activated:Connect(function()
	if viewing and options then
		actionRemote:FireServer("Hold", viewing)
		options.onClose = nil
		PhotoViewer.close()
	end
end)
buttons:WaitForChild("Bin").Activated:Connect(function()
	if not viewing or not options then
		return
	elseif os.clock() >= sureUntil then
		sureUntil = os.clock() + Config.SureSeconds
		return
	end
	local id = viewing
	local album = options.kind == "Album"
	PhotoViewer.close()
	if album then
		actionRemote:FireServer("Bin", id)
	else
		ask("Unpin", id)
	end
end)
buttons:WaitForChild("Report").Activated:Connect(function()
	if not viewing or not options or not reportable then
		return
	elseif os.clock() >= reportUntil then
		reportUntil = os.clock() + Config.SureSeconds
		return
	end
	local id = viewing
	local album = options.kind == "Album"
	PhotoViewer.close()
	local sent, message = HiddenPhotos.report(id)
	PhotoNotice.say(message or Reports.Text.failed)
	if sent and album then
		actionRemote:FireServer("Bin", id)
	end
end)
buttons:WaitForChild("Save").Activated:Connect(function()
	if viewing then
		PhotoUploader.save({ viewing })
	end
end)
pinButton.Activated:Connect(function()
	if not viewing or not options or pinning then
		return
	end
	local id, onPinned = viewing, options.onPinned
	pinning = true
	local ok = ask("Pin", id, PhotoEditor.boxes())
	pinning = false
	if ok and viewing == id and options then
		options.onClose = nil
		PhotoViewer.close()
		if onPinned then
			onPinned()
		end
	end
end)

viewer.Visible = false

return PhotoViewer
