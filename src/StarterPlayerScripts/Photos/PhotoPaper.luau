local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))
local PhotoFetch = require(script.Parent.PhotoFetch)
local PhotoRecords = require(script.Parent.PhotoRecords)

type Shot = { capture: ScreenshotCapture? }
type Paper = { id: string, takenAt: number? }

local player = Players.LocalPlayer
local PhotoPaper = {}

local template = ReplicatedStorage:WaitForChild("PhotoProps"):WaitForChild("Paper")
local shots: { [string]: Shot } = {}
local papers: { [GuiObject]: Paper } = {}
local images: { [string]: number } = {}

local changed = Instance.new("BindableEvent")

PhotoPaper.Changed = changed.Event

function PhotoPaper.remember(id: string, shot: Shot)
	shots[id] = shot
	changed:Fire()
end

function PhotoPaper.isUnsaved(id: string): boolean
	return shots[id] ~= nil and not images[id]
end

function PhotoPaper.captureOf(id: string): ScreenshotCapture?
	local shot = shots[id]
	return shot and shot.capture
end

function PhotoPaper.printOnly(paper: GuiObject, back: boolean)
	paper.BackgroundTransparency = 1
	paper.Back.BackgroundTransparency = 1
	paper.Sheet.Visible = false
	paper.Back.Sheet.Visible = false
	paper.Back.Visible = back
	if back then
		for _, part in { paper.Picture, paper.Author, paper.Day } do
			part.Visible = false
		end
	end
end

local function draw(paper: GuiObject, id: string)
	local picture = paper.Picture
	local real = picture.Real
	local capture = PhotoPaper.captureOf(id)
	local text = Config.Text.unavailable
	if capture then
		if not real.Visible then
			real.ImageContent = Content.fromObject(capture)
			real.Visible = true
		end
		text = ""
	elseif images[id] and player:GetAttribute("PhotoSharing") then
		local url = PhotoFetch.url(id)
		if url and real.Image ~= url then
			real.Image = url
		end
		real.Visible = url ~= nil
		if url and real.IsLoaded then
			PhotoFetch.noteLoaded(id)
			text = ""
		else
			text = Config.Text[if PhotoFetch.isRefused(id) then "imageRefused" else "processing"]
		end
	end
	picture.Processing.Visible = text ~= "" or not capture and not real.IsLoaded
	picture.Processing.Label.Text = text
end

local function fill(paper: GuiObject, id: string)
	local record = PhotoRecords.get(id)
	if not record or not papers[paper] then
		return
	end
	if record.image then
		PhotoPaper.setImage(id, record.image, 0)
	end
	paper.Author.Text = record.name
	paper.Back.By.Text = record.name
	paper.Day.Text = DateTime.fromUnixTimestamp(record.t):FormatLocalTime("D MMM YYYY", "en-us")
	papers[paper].takenAt = record.t
end

function PhotoPaper.setImage(id: string, image: number, delay: number)
	images[id] = image
	PhotoFetch.start(id, image, delay)
	changed:Fire()
end

function PhotoPaper.make(id: string, parent: Instance): GuiObject
	local paper = template:Clone()
	paper.Author.Text = ""
	paper.Back.By.Text = ""
	paper.Back.Visible = false
	paper.Picture.Processing.Visible = true
	paper.Picture.Processing.Label.Text = ""
	paper.Day.Text = ""
	paper.Visible = true
	papers[paper] = { id = id, takenAt = nil }
	paper.Destroying:Once(function()
		papers[paper] = nil
	end)
	paper.Parent = parent
	task.spawn(fill, paper, id)
	return paper
end

RunService.RenderStepped:Connect(function()
	local now = Workspace:GetServerTimeNow()
	for paper, info in papers do
		if not paper:IsDescendantOf(game) then
			papers[paper] = nil
		elseif info.takenAt then
			local done = math.clamp((now - info.takenAt) / Config.DevelopSeconds, 0, 1)
			paper.Picture.Film.BackgroundTransparency = done * done
			draw(paper, info.id)
		end
	end
end)

return PhotoPaper
