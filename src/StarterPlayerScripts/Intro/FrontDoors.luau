local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Intro"))

local ENTERED_AT = "EnteredAt"

local player = Players.LocalPlayer

local FrontDoors = {}

local leaves = {}
local wanted = { own = 0, guests = 0 }
local shown = 0
local sound: Sound? = nil
local lamps: { Light } = {}

local function setLamps(on: boolean)
	for _, lamp in lamps do
		lamp.Enabled = on
	end
end

local function apply()
	local open = math.max(wanted.own, wanted.guests)
	if open == shown then
		return
	end
	if (open > 0) ~= (shown > 0) then
		setLamps(open > 0)
	end
	shown = open
	for _, leaf in leaves do
		leaf.model:PivotTo(leaf.closed * CFrame.Angles(0, math.rad(leaf.degrees * open), 0))
	end
end

function FrontDoors.bind(street: Model)
	for name, turn in { FrontLeafA = 1, FrontLeafB = -1 } do
		local model = street:WaitForChild(name) :: Model
		table.insert(
			leaves,
			{ model = model, closed = model:GetPivot(), degrees = Config.FrontDoors.OpenDegrees * turn }
		)
	end
	local entry = Config.Sounds.FrontDoors
	local heard = Instance.new("Sound")
	heard.Name = "FrontDoors"
	heard.SoundId = entry.id
	heard.Volume = entry.volume
	heard.PlaybackSpeed = entry.speed
	heard.RollOffMaxDistance = Config.Guests.HeardWithin
	heard.Parent = leaves[1].model:FindFirstChildWhichIsA("BasePart", true)
	sound = heard
end

function FrontDoors.dimWhenClosed(lights: Instance)
	for _, instance in lights:GetDescendants() do
		if instance:IsA("Light") then
			table.insert(lamps, instance)
		end
	end
	setLamps(shown > 0)
end

function FrontDoors.set(open: number)
	wanted.own = open
	apply()
end

function FrontDoors.welcomeGuests()
	if #leaves == 0 then
		return
	end
	local arrivals: { [Player]: number } = {}
	local amount = 0

	local function watch(guest: Player)
		if guest ~= player then
			guest:GetAttributeChangedSignal(ENTERED_AT):Connect(function()
				arrivals[guest] = os.clock()
				if shown == 0 and sound then
					sound:Play()
				end
			end)
		end
	end

	local function isEntering(guest: Player, since: number): boolean
		local root = guest.Character and guest.Character.PrimaryPart
		local age = os.clock() - since
		return root ~= nil
			and age < Config.Guests.HoldSeconds
			and (age < Config.Guests.OpenSeconds or root.Position.Z < Config.Guests.ClearAtZ)
	end

	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(guest)
		arrivals[guest] = nil
	end)
	for _, guest in Players:GetPlayers() do
		watch(guest)
	end

	RunService.PreRender:Connect(function(deltaTime: number)
		for guest, since in arrivals do
			if not isEntering(guest, since) then
				arrivals[guest] = nil
			end
		end
		local target = if next(arrivals) then 1 else 0
		if amount == target then
			return
		end
		local step = if target == 1
			then deltaTime / Config.Guests.OpenSeconds
			else -deltaTime / Config.FrontDoors.CloseSeconds
		amount = math.clamp(amount + step, 0, 1)
		wanted.guests = TweenService:GetValue(amount, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		apply()
	end)
end

return FrontDoors
