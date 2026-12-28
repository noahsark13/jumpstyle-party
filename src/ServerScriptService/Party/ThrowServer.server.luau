local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.Throwables)
local Party = require(ReplicatedStorage.Config.Party)
local Profiles = require(ServerScriptService.Profiles.Profiles)

local STANDARD_ROOT_HEIGHT = 2
local HIT_STAT = "ThrowHits"

type Flight = {
	id: number,
	player: Player,
	at: Vector3,
	velocity: Vector3,
	age: number,
	ignored: { Instance },
}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local throwRemote = remotes:WaitForChild("Party_Throw") :: RemoteEvent
local flightRemote = remotes:WaitForChild("Party_Flight") :: RemoteEvent

local flights: { [number]: Flight } = {}
local threwAt: { [Player]: number } = {}
local lastId = 0

local function kindOf(character: Model): string?
	local tool = character:FindFirstChildOfClass("Tool")
	local info = tool and Party.Items[tool:GetAttribute("PartyItem")]
	return if info and info.Make == "Throwable" then info.Kind else nil
end

local function isReal(point: any): boolean
	return typeof(point) == "Vector3" and point == point and point.Magnitude < 1e6
end

local function wearer(part: Instance): Player?
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		local player = Players:GetPlayerFromCharacter(model)
		if player then
			return player
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

local function cast(flight: Flight, from: Vector3, step: Vector3): (RaycastResult?, Player?)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = flight.ignored
	for _ = 1, Config.MostPierced do
		local hit = Workspace:Spherecast(from, Config.Radius, step, params) or Workspace:Raycast(from, step, params)
		if not hit then
			return nil, nil
		end
		local part = hit.Instance
		if part:IsA("Terrain") or part.Transparency < Config.SeeThrough then
			return hit, wearer(part)
		end
		table.insert(flight.ignored, part)
		params:AddToFilter(part)
	end
	return nil, nil
end

local function land(flight: Flight, hit: RaycastResult, victim: Player?)
	flights[flight.id] = nil
	local part = hit.Instance
	flightRemote:FireAllClients("Hit", flight.id, {
		part = part,
		spot = part.CFrame:PointToObjectSpace(hit.Position),
		facing = part.CFrame:VectorToObjectSpace(hit.Normal),
		at = hit.Position,
		normal = hit.Normal,
		onBody = victim ~= nil,
	})
	if victim and victim ~= flight.player and flight.player.Parent then
		Profiles.add(flight.player, HIT_STAT, 1)
	end
end

local function move(flight: Flight, dt: number)
	flight.age += dt
	local step = flight.velocity * dt - Vector3.yAxis * Config.Gravity * dt * dt / 2
	local hit, victim = cast(flight, flight.at, step)
	if hit then
		land(flight, hit, victim)
		return
	end
	flight.at += step
	flight.velocity -= Vector3.yAxis * Config.Gravity * dt
	if flight.age > Config.LongestFlight then
		flights[flight.id] = nil
		flightRemote:FireAllClients("Gone", flight.id)
	end
end

local function release(player: Player, target: Vector3, kind: string)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") or player:GetAttribute("Down") then
		return
	end
	local from = root.CFrame * (Config.From * (root.Size.Y / STANDARD_ROOT_HEIGHT))
	local away = target - from
	if away.Magnitude < 1 then
		away = root.CFrame.LookVector * Config.Reach
	elseif away.Magnitude > Config.Reach then
		away = away.Unit * Config.Reach
	end
	local seconds = away.Magnitude / Config.Speed
	local velocity = away / seconds + Vector3.yAxis * Config.Gravity * seconds / 2
	lastId += 1
	local flight: Flight =
		{ id = lastId, player = player, at = from, velocity = velocity, age = 0, ignored = { character } }
	flights[flight.id] = flight
	flightRemote:FireAllClients("Fly", flight.id, { kind = kind, from = from, velocity = velocity })
	local hit, victim = cast(flight, root.Position, from - root.Position)
	if hit then
		land(flight, hit, victim)
	end
end

throwRemote.OnServerEvent:Connect(function(player: Player, target: any)
	local character = player.Character
	local kind = character and kindOf(character)
	local now = os.clock()
	if not kind or not isReal(target) or now - (threwAt[player] or -math.huge) < Config.Gap then
		return
	elseif player:GetAttribute("Down") or player:GetAttribute("Carrying") then
		return
	end
	threwAt[player] = now
	flightRemote:FireAllClients("Swing", player)
	task.wait(Config.ReleaseSeconds)
	release(player, target, kind)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	threwAt[player] = nil
end)

RunService.Heartbeat:Connect(function(dt)
	for _, flight in table.clone(flights) do
		move(flight, dt)
	end
end)
