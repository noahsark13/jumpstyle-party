local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).Deck

local djGui = script.Parent
local controls = djGui:WaitForChild("DJControls")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local actionRemote = remotes:WaitForChild("DJ_Action")
local stateSyncRemote = remotes:WaitForChild("DJ_StateSync")

local deckPlaying = { [1] = false, [2] = false }
local focusDeck = 1
local deckActions: { InputAction } = {}

local function fire(args)
	actionRemote:FireServer(args)
end

local function shiftHeld(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
end

local function bind(actionName: string, handler: () -> ())
	local action = controls:WaitForChild(actionName) :: InputAction
	table.insert(deckActions, action)
	action.Pressed:Connect(function()
		if not UserInputService:GetFocusedTextBox() then
			handler()
		end
	end)
end

stateSyncRemote.OnClientEvent:Connect(function(state)
	deckPlaying[1] = state.deck1.isPlaying
	deckPlaying[2] = state.deck2.isPlaying
end)

bind("PlayPause", function()
	local deck = if shiftHeld() then 2 else 1
	fire({ action = if deckPlaying[deck] then "Pause" else "Play", deck = deck })
end)

bind("Loop", function()
	if shiftHeld() then
		fire({ action = "ClearLoop", deck = focusDeck })
	else
		fire({ action = "SetBeatLoop", deck = focusDeck, beats = Config.HotkeyLoopBeats })
	end
end)

bind("SwitchDeck", function()
	focusDeck = if focusDeck == 1 then 2 else 1
end)

for index, beats in Config.LoopBeatOptions do
	bind("LoopLength" .. index, function()
		fire({ action = "SetBeatLoop", deck = focusDeck, beats = beats })
	end)
end

local function syncEnabled()
	controls.Enabled = djGui.Enabled
	for _, action in deckActions do
		action.Enabled = not djGui:GetAttribute("Simple")
	end
end
djGui:GetPropertyChangedSignal("Enabled"):Connect(syncEnabled)
syncEnabled()
