local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.Seating).Prompt

local seats = Workspace:WaitForChild("Club"):WaitForChild("Seats")

local function sit(seat: Seat, player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character.PrimaryPart
	if not humanoid or not root or humanoid.Health <= 0 or humanoid.SeatPart or seat.Occupant then
		return
	elseif player:GetAttribute("Down") and not player:GetAttribute("Crawling") then
		return
	elseif player:GetAttribute("Carrying") then
		return
	elseif (root.Position - seat.Position).Magnitude > Config.Distance + Config.ReachSlack then
		return
	end
	seat:Sit(humanoid)
end

local function addPrompt(seat: Instance)
	if not seat:IsA("Seat") then
		return
	end
	seat.CanTouch = false
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = Config.Name
	prompt.ActionText = Config.Text
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.KeyboardKeyCode = Config.Key
	prompt.GamepadKeyCode = Config.Gamepad
	prompt.MaxActivationDistance = Config.Distance
	prompt.RequiresLineOfSight = false
	prompt.Enabled = seat.Occupant == nil
	prompt.Triggered:Connect(function(player)
		sit(seat, player)
	end)
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		prompt.Enabled = seat.Occupant == nil
	end)
	prompt.Parent = seat
end

seats.ChildAdded:Connect(addPrompt)
for _, seat in seats:GetChildren() do
	addPrompt(seat)
end
