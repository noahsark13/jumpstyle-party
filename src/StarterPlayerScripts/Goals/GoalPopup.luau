local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Goals")).Popup

type Note = { kind: string, title: string, cash: string }

local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("GoalPopup")
local card = gui:WaitForChild("Card")
local info = card:WaitForChild("Info")

local HOME = UDim2.new(0.5, 0, 0, Config.Top)
local HIDDEN = UDim2.new(0.5, 0, 0, -Config.HideAbove)

local GoalPopup = {}

local waiting: { Note } = {}
local running = false

local function slide(goal: UDim2, seconds: number, style: Enum.EasingStyle, direction: Enum.EasingDirection)
	if GuiService.ReducedMotionEnabled then
		card.Position = goal
		return
	end
	local tween = TweenService:Create(card, TweenInfo.new(seconds, style, direction), { Position = goal })
	tween:Play()
	tween.Completed:Wait()
end

local function show(note: Note)
	info.Kind.Text = note.kind
	info.Title.Text = note.title
	card.Cash.Text = note.cash
	card.Position = HIDDEN
	card.Visible = true
	slide(HOME, Config.InSeconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	task.wait(Config.HoldSeconds)
	slide(HIDDEN, Config.OutSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	card.Visible = false
end

function GoalPopup.add(kind: string, title: string, cash: string)
	if #waiting >= Config.MostWaiting then
		return
	end
	table.insert(waiting, { kind = kind, title = title, cash = cash })
	if running then
		return
	end
	running = true
	while #waiting > 0 do
		while not gui.Enabled do
			gui:GetPropertyChangedSignal("Enabled"):Wait()
		end
		show(table.remove(waiting, 1) :: Note)
	end
	running = false
end

return GoalPopup
