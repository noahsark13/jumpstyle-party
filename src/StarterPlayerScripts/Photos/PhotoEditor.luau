local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))
local PhotoBack = require(script.Parent.PhotoBack)
local PhotoInspect = require(script.Parent.PhotoInspect)
local PhotoNotice = require(script.Parent.PhotoNotice)
local TextEditor = require(script.Parent.TextEditor)

local viewer = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("PhotoGui"):WaitForChild("Viewer")

return TextEditor.new({
	limits = Config.Back,
	layout = PhotoBack,
	noteBox = viewer:WaitForChild("NoteBox"),
	tools = viewer:WaitForChild("Tools"),
	ghost = Config.Text.ghost,
	pointAt = PhotoInspect.backPoint,
	placeBeside = PhotoInspect.placeBeside,
	onFull = function()
		PhotoNotice.say(Config.Text.boxesFull)
	end,
})
