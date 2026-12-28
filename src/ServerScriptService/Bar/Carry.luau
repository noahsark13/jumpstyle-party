--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Body = require(ReplicatedStorage.Config.DrunkBody)
local Doors = require(ReplicatedStorage.Config.Doors)
local Keys = require(ReplicatedStorage.Doors.Keys)
local Ragdoll = require(script.Parent.Ragdoll)

local Config = Body.Carry
local FLAT = Vector3.new(1, 0, 1)

type Load = {
	carrier: Player,
	victim: Player,
	weld: Weld,
	startedAt: number,
	wriggles: number,
	wriggledAt: number,
	doorLimit: number,
}

local Carry = {}

local byCarrier: { [Player]: Load } = {}
local byVictim: { [Player]: Load } = {}
local sockets: { [BallSocketConstraint]: number } = {}
local changed: ((Player, Player, boolean) -> ())? = nil

local club = Workspace:WaitForChild("Club")
local passDoors = {
	{ door = club:WaitForChild("VipRedLounge"):WaitForChild("Door"), pass = "Vip" },
	{ door = club:WaitForChild("Entry"):WaitForChild("BackstageDoor"), pass = "Backstage" },
	{ door = club:WaitForChild("Bar"):WaitForChild("BarGate"), pass = "Bartender" },
}
if Doors.HasOffices then
	local office = club:WaitForChild("Entry"):WaitForChild("Office")
	table.insert(passDoors, { door = office:WaitForChild("StaffDoor"), pass = "Staff" })
	table.insert(passDoors, { door = office:WaitForChild("OfficeDoor"), pass = "Office" })
end

local function partsOf(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return character, humanoid, root
end

local function setLight(character: Model, light: boolean)
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") then
			local current = part.CurrentPhysicalProperties
			part.CustomPhysicalProperties = if light
				then PhysicalProperties.new(Config.density, current.Friction, current.Elasticity)
				else nil
		end
	end
	for _, socket in character:GetDescendants() do
		if socket:IsA("BallSocketConstraint") then
			if light then
				sockets[socket] = sockets[socket] or socket.MaxFrictionTorque
				socket.MaxFrictionTorque = sockets[socket] * Config.jointFriction
			elseif sockets[socket] then
				socket.MaxFrictionTorque = sockets[socket]
				sockets[socket] = nil
			end
		end
	end
end

local function shoulderOffset(torso: BasePart, hips: BasePart): CFrame
	local across = torso.Size.X / 2 + hips.Size.X / 2 * Config.sideShare - hips.Size.X / 4
	local height = torso.Size.Y / 2 + hips.Size.Z / 2
	local over = CFrame.fromMatrix(Vector3.new(across, height, 0), -Vector3.xAxis, Vector3.zAxis, Vector3.yAxis)
	return over * CFrame.Angles(math.rad(-Config.tilt), 0, 0)
end

local function characters(): { Instance }
	local list = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

local function doorDepth(victim: Player, root: BasePart): number?
	for _, entry in passDoors do
		if Keys.fits(victim, entry.pass) then
			continue
		end
		local door = entry.door:WaitForChild("Blocker") :: BasePart
		local offset = door.CFrame:PointToObjectSpace(root.Position)
		local isThinX = door.Size.X < door.Size.Z
		local depth = math.abs(if isThinX then offset.X else offset.Z)
		local side = math.abs(if isThinX then offset.Z else offset.X)
		if depth <= Config.doorReach and side <= Config.doorReach and math.abs(offset.Y) <= door.Size.Y then
			return depth
		end
	end
	return nil
end

local function doorLimit(depth: number?): number
	return if depth then math.clamp(depth - Config.doorSlack, Config.doorLeast, Config.doorReach) else Config.doorReach
end

local function isEnteringDoor(load: Load, root: BasePart): boolean
	local depth = doorDepth(load.victim, root)
	if depth and depth <= load.doorLimit then
		return true
	end
	load.doorLimit = math.max(load.doorLimit, doorLimit(depth))
	return false
end

local function landing(load: Load, root: BasePart): CFrame
	if doorDepth(load.victim, root) then
		return root.CFrame
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = characters()
	params.RespectCanCollide = true
	local ahead = (root.CFrame.LookVector * FLAT).Unit * Config.dropAhead
	local hit = Workspace:Raycast(root.Position, ahead * 1.5, params)
	return if hit then root.CFrame else root.CFrame + ahead
end

local function holds(load: Load): boolean
	local character, humanoid, root = partsOf(load.carrier)
	local victim = partsOf(load.victim)
	return character ~= nil
		and humanoid ~= nil
		and root ~= nil
		and victim ~= nil
		and load.weld.Parent ~= nil
		and not load.carrier:GetAttribute("Down")
		and humanoid.SeatPart == nil
		and character:FindFirstChildOfClass("Tool") == nil
		and os.clock() - load.startedAt < Config.mostSeconds
		and not isEnteringDoor(load, root)
end

local function putDown(load: Load)
	byCarrier[load.carrier] = nil
	byVictim[load.victim] = nil
	load.weld:Destroy()
	load.carrier:SetAttribute("Carrying", nil)
	load.victim:SetAttribute("CarriedBy", nil)
	local character = load.victim.Character
	local _, _, root = partsOf(load.carrier)
	if character then
		setLight(character, false)
		Ragdoll.own(character, nil)
		local hips = character:FindFirstChild("LowerTorso")
		if root and hips and hips:IsA("BasePart") and (root.Position - hips.Position).Magnitude <= Config.Distance then
			local spot = landing(load, root)
			character:PivotTo(character:GetPivot() + (spot.Position - hips.Position))
		end
		for _, part in character:GetChildren() do
			if part:IsA("BasePart") then
				part.AssemblyLinearVelocity = Vector3.zero
				part.AssemblyAngularVelocity = Vector3.zero
			end
		end
		Ragdoll.solid(character, true)
		Ragdoll.own(character, load.victim)
	end
	if changed then
		changed(load.carrier, load.victim, false)
	end
end

function Carry.drop(player: Player)
	local load = byCarrier[player] or byVictim[player]
	if load then
		putDown(load)
	end
end

function Carry.isCarried(player: Player): boolean
	return byVictim[player] ~= nil
end

function Carry.isCarrying(player: Player): boolean
	return byCarrier[player] ~= nil
end

function Carry.pickUp(carrier: Player, victim: Player)
	local carrierBody, humanoid, root = partsOf(carrier)
	local victimBody, _, victimRoot = partsOf(victim)
	if not carrierBody or not humanoid or not root or not victimBody or not victimRoot then
		return
	elseif carrier == victim or byCarrier[carrier] or byVictim[victim] or carrier:GetAttribute("Down") then
		return
	elseif humanoid.SeatPart or root.Anchored or victimRoot.Anchored then
		return
	elseif (root.Position - victimRoot.Position).Magnitude > Config.Distance + Config.ReachSlack then
		return
	end
	local torso = carrierBody:FindFirstChild("UpperTorso")
	local hips = victimBody:FindFirstChild("LowerTorso")
	if not torso or not torso:IsA("BasePart") or not hips or not hips:IsA("BasePart") then
		return
	end
	humanoid:UnequipTools()
	local weld = Instance.new("Weld")
	weld.Name = "CarryWeld"
	local load: Load = {
		carrier = carrier,
		victim = victim,
		weld = weld,
		startedAt = os.clock(),
		wriggles = 0,
		wriggledAt = 0,
		doorLimit = doorLimit(doorDepth(victim, root)),
	}
	byCarrier[carrier] = load
	byVictim[victim] = load
	carrier:SetAttribute("Carrying", victim.UserId)
	victim:SetAttribute("CarriedBy", carrier.UserId)
	if changed then
		changed(carrier, victim, true)
	end
	setLight(victimBody, true)
	Ragdoll.solid(victimBody, false)
	Ragdoll.own(victimBody, nil)
	local offset = shoulderOffset(torso, hips)
	victimBody:PivotTo(torso.CFrame * offset * hips.CFrame:ToObjectSpace(victimBody:GetPivot()))
	weld.Part0 = torso
	weld.Part1 = hips
	weld.C0 = offset
	weld.Parent = hips
	Ragdoll.own(victimBody, carrier)
end

function Carry.wriggle(victim: Player)
	local load = byVictim[victim]
	local now = os.clock()
	if not load or victim:GetAttribute("PassedOut") or now - load.wriggledAt < Config.wriggleGap then
		return
	end
	load.wriggledAt = now
	load.wriggles += 1
	if load.wriggles >= Config.wriggles then
		putDown(load)
	end
end

function Carry.start(onChanged: (Player, Player, boolean) -> ())
	changed = onChanged
	Players.PlayerRemoving:Connect(Carry.drop)
	task.spawn(function()
		while true do
			task.wait(Config.tickSeconds)
			for _, load in table.clone(byCarrier) do
				if not holds(load) then
					putDown(load)
				end
			end
		end
	end)
end

return Carry
