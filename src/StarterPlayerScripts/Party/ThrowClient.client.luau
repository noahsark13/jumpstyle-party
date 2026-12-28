local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Throwables"))
local GameSpots = require(script.Parent:WaitForChild("GameSpots"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))
local Party = require(ReplicatedStorage.Config:WaitForChild("Party"))
local Splats = require(script.Parent:WaitForChild("Splats"))
local Throwables = require(script.Parent:WaitForChild("Throwables"))

type Flight = { kind: string, model: Model, at: Vector3, velocity: Vector3, age: number }

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local throwRemote = remotes:WaitForChild("Party_Throw") :: RemoteEvent
local flightRemote = remotes:WaitForChild("Party_Flight") :: RemoteEvent
local props = ReplicatedStorage:WaitForChild("PartyProps"):WaitForChild("Throw")

local flights: { [number]: Flight } = {}
local threwAt = -math.huge

local function aimRay(): Ray
	if Headset.on() then
		return Headset.pointer()
	end
	local camera = Workspace.CurrentCamera
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		return camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	end
	return camera:ScreenPointToRay(mouse.X, mouse.Y)
end

local function aim(): Vector3
	local ray = aimRay()
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { player.Character :: Instance, Workspace.CurrentCamera }
	local reach = ray.Direction.Unit * Config.Reach
	for _ = 1, Config.MostPierced do
		local hit = Workspace:Raycast(ray.Origin, reach, params)
		if not hit then
			break
		elseif hit.Instance:IsA("Terrain") or hit.Instance.Transparency < Config.SeeThrough then
			return hit.Position
		end
		params:AddToFilter(hit.Instance)
	end
	return ray.Origin + reach
end

local function throw()
	local now = os.clock()
	if now - threwAt < Config.Gap or player:GetAttribute("Down") or not MenuKit.isReady() then
		return
	end
	threwAt = now
	throwRemote:FireServer(aim())
	Throwables.swing(player)
end

local function watch(character: Model)
	local function check(tool: Instance)
		local info = tool:IsA("Tool") and Party.Items[tool:GetAttribute("PartyItem")]
		if info and info.Make == "Throwable" then
			local used = tool.Activated:Connect(throw)
			tool.AncestryChanged:Once(function()
				used:Disconnect()
			end)
		end
	end
	character.ChildAdded:Connect(check)
	for _, child in character:GetChildren() do
		check(child)
	end
end

local Events = {}

function Events.Swing(who: Player)
	if who ~= player then
		Throwables.swing(who)
	end
end

function Events.Fly(id: number, info)
	local model = props[Config.Kinds[info.kind].Prop]:Clone()
	model:PivotTo(CFrame.new(info.from))
	model.Parent = if GameSpots.isPlaying() then nil else Workspace.CurrentCamera
	flights[id] = { kind = info.kind, model = model, at = info.from, velocity = info.velocity, age = 0 }
	Splats.sound(info.from, Config.Whoosh.Id, Config.Whoosh.Volume, Config.Whoosh.Pitch)
end

function Events.Gone(id: number)
	local flight = flights[id]
	flights[id] = nil
	if flight then
		flight.model:Destroy()
	end
end

function Events.Hit(id: number, hit)
	local flight = flights[id]
	if flight then
		Events.Gone(id)
		Splats.add(flight.kind, hit)
	end
end

flightRemote.OnClientEvent:Connect(function(event: string, ...)
	Events[event](...)
end)

RunService.PreRender:Connect(function(dt)
	for id, flight in flights do
		flight.age += dt
		if flight.age > Config.LongestFlight + Config.LateSeconds then
			Events.Gone(id)
			continue
		end
		flight.at += flight.velocity * dt - Vector3.yAxis * Config.Gravity * dt * dt / 2
		flight.velocity -= Vector3.yAxis * Config.Gravity * dt
		local turn = Config.Spin * flight.age
		flight.model:PivotTo(CFrame.lookAlong(flight.at, flight.velocity) * CFrame.Angles(turn.X, turn.Y, turn.Z))
	end
	Splats.step(dt)
end)

player.CharacterAdded:Connect(watch)
if player.Character then
	watch(player.Character)
end
