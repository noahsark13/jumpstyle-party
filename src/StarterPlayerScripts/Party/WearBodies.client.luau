local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Wear"))
local WearModel = require(script.Parent:WaitForChild("WearModel"))

local Show = Config.Show
local NEEDED = {
	{ part = "HumanoidRootPart", joints = {} },
	{ part = "UpperTorso", joints = { "RightShoulderRigAttachment" } },
	{ part = "LeftLowerArm", joints = { "LeftElbowRigAttachment", "LeftWristRigAttachment" } },
	{ part = "RightLowerArm", joints = { "RightElbowRigAttachment", "RightWristRigAttachment" } },
}

type Limb = { part: BasePart, size: Vector3, joints: number }
type Body = { character: Model, wearing: string, limbs: { Limb }, inked: boolean, worn: WearModel.Worn, pieces: number }

local bodies: { [Player]: Body } = {}
local checkedAt = -math.huge

local function forget(player: Player)
	local body = bodies[player]
	if body then
		bodies[player] = nil
		body.worn.model:Destroy()
	end
end

local function measure(character: Model): { Limb }?
	local limbs = {}
	for _, need in NEEDED do
		local part = character:FindFirstChild(need.part)
		if not part or not part:IsA("BasePart") then
			return nil
		end
		local joints = 0
		for _, joint in need.joints do
			if part:FindFirstChild(joint) then
				joints += 1
			end
		end
		table.insert(limbs, { part = part, size = part.Size, joints = joints })
	end
	return limbs
end

local function matches(body: Body, character: Model, wearing: string, limbs: { Limb }, inked: boolean): boolean
	if body.character ~= character or body.wearing ~= wearing or body.inked ~= inked or not body.worn.model.Parent then
		return false
	end
	for index, limb in limbs do
		local before = body.limbs[index]
		if before.part ~= limb.part or before.size ~= limb.size or before.joints ~= limb.joints then
			return false
		end
	end
	return #body.worn.model:GetChildren() == body.pieces
end

local function dress(player: Player, inked: boolean): boolean
	local character = player.Character
	local wearing = player:GetAttribute("Wearing")
	local limbs = character and measure(character)
	if not character or not limbs then
		forget(player)
		return false
	end
	local body = bodies[player]
	if body and matches(body, character, wearing, limbs, inked) then
		return false
	end
	forget(player)
	local worn = WearModel.dress(character, HttpService:JSONDecode(wearing), inked)
	worn.model.Parent = character
	bodies[player] = {
		character = character,
		wearing = wearing,
		limbs = limbs,
		inked = inked,
		worn = worn,
		pieces = #worn.model:GetChildren(),
	}
	return true
end

local function check()
	local eye = Workspace.CurrentCamera.CFrame.Position
	local near = {}
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local distance = if root then (root.Position - eye).Magnitude else math.huge
		local reach = Show.distance + if bodies[player] then Show.hysteresis else 0
		if player:GetAttribute("Wearing") and distance < reach then
			table.insert(near, { player = player, distance = distance })
		else
			forget(player)
		end
	end
	table.sort(near, function(a, b)
		return a.distance < b.distance
	end)
	local dressed = 0
	for index, entry in near do
		if index > Show.most then
			forget(entry.player)
			continue
		end
		local body = bodies[entry.player]
		local reach = Show.letterDistance + if body and body.inked then Show.hysteresis else 0
		if
			dressed < Show.dressedAtOnce and dress(entry.player, index <= Show.mostLetters and entry.distance < reach)
		then
			dressed += 1
		end
	end
end

RunService.PreRender:Connect(function()
	if os.clock() - checkedAt >= Show.checkSeconds then
		checkedAt = os.clock()
		check()
	end
	for _, body in bodies do
		WearModel.glow(body.worn)
	end
end)
Players.PlayerRemoving:Connect(forget)
