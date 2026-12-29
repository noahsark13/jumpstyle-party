local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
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
local WRITE_TEXT = "Save writing"
local WRITING_TEXT = "Saving..."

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
local writeButton = buttons:WaitForChild("Write")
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
local editing = false
local savedText = ""
local sendingText: string? = nil

local function hasPinned(): boolean
	for _, item in pinned:GetChildren() do
		if item:GetAttribute("By") == player.UserId then
			return true
		end
	end
	return false
end

local function canWrite(): boolean
	return editing and viewing ~= nil and not PhotoPaper.isUnsaved(viewing)
end

local function writtenText(): string
	return HttpService:JSONEncode(PhotoEditor.boxes())
end

local function isChanged(): boolean
	return canWrite() and options ~= nil and options.kind == "Album" and writtenText() ~= savedText
end

local function write(id: string, boxes: { { any } }): boolean
	local record = PhotoRecords.get(id)
	local before = record and record.back
	PhotoRecords.setBack(id, boxes)
	local ok, answer = pcall(request.InvokeServer, request, "Write", id, boxes)
	local done = ok and answer.ok
	PhotoRecords.setBack(id, if done then answer.back else before)
	PhotoNotice.say(if ok then answer.message else Config.Text.writeFailed)
	return done
end

local function edit(id: string, wanted: Options, back: GuiObject)
	local record = PhotoRecords.get(id)
	if options ~= wanted then
		return
	end
	reportable = wanted.kind == "Album" and record ~= nil and record.by ~= player.UserId
	local written = PhotoBack.read(record and record.back or {})
	if player:GetAttribute("PhotoSharing") then
		PhotoEditor.open(back, written)
		savedText = writtenText()
		editing = true
	else
		for _, box in written do
			PhotoBack.add(back, box)
		end
	end
end

function PhotoViewer.close()
	local onClose = options and options.onClose
	if viewing and isChanged() and writtenText() ~= sendingText then
		task.spawn(write, viewing, PhotoEditor.boxes())
	end
	editing = false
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
	local toPin = wanted.kind == "Pin"
	local back = PhotoInspect.open(id, {
		back = wanted.back or {},
		from = wanted.from,
		writing = toPin,
		onPress = function(input: InputObject): boolean
			return canWrite() and PhotoEditor.press(input)
		end,
		onTap = function(at: Vector2?)
			if canWrite() then
				PhotoEditor.tap(at)
			end
		end,
	})
	local album = wanted.kind == "Album"
	pinButton.Visible = toPin
	writeButton.Visible = false
	buttons.Turn.Visible = true
	buttons.Hold.Visible = album
	buttons.Bin.Visible = album or wanted.mine == true
	if wanted.kind ~= "Wall" then
		task.spawn(edit, id, wanted, back)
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
	local unwritten = sendingText ~= nil or isChanged()
	buttons.Share.Visible = album and not unsaved and not unwritten
	buttons.Hold.Visible = album and not unwritten
	buttons.Save.Visible = unsaved and options.kind ~= "Wall"
	pinButton.Visible = options.kind == "Pin" and not unsaved
	buttons.Report.Visible = reportable
	buttons.Report.Text = if os.clock() < reportUntil then SURE_TEXT else REPORT_TEXT
	buttons.Bin.Text = if os.clock() < sureUntil then SURE_TEXT elseif album then BIN_TEXT else DOWN_TEXT
	local backShown = PhotoInspect.showsBack()
	PhotoEditor.show(canWrite() and backShown)
	writeButton.Visible = unwritten
	writeButton.Text = if sendingText then WRITING_TEXT else WRITE_TEXT
	buttons.Turn.Text = if backShown then FRONT_TEXT else BACK_TEXT
	pinButton.Text = if pinning then PINNING_TEXT elseif hasPinned() then SWAP_TEXT else PIN_TEXT
end)

local function ask(action: string, id: string, back: { { any } }?): (boolean, { { any } }?)
	local ok, answer = pcall(request.InvokeServer, request, action, id, back)
	PhotoNotice.say(if ok then answer.message else Config.Text.wallFailed)
	return ok and answer.ok, if ok then answer.back else nil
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
	editing = false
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
	editing = false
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
writeButton.Activated:Connect(function()
	if not viewing or sendingText or not isChanged() then
		return
	end
	local wanted, text = options, writtenText()
	sendingText = text
	local ok = write(viewing, PhotoEditor.boxes())
	sendingText = nil
	if ok and options == wanted then
		savedText = text
	end
end)
pinButton.Activated:Connect(function()
	if not viewing or not options or pinning or not editing then
		return
	end
	local id, onPinned = viewing, options.onPinned
	pinning = true
	local ok, back = ask("Pin", id, PhotoEditor.boxes())
	pinning = false
	if ok then
		PhotoRecords.setBack(id, back)
	end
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
