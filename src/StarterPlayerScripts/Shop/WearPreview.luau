local Players = game:GetService("Players")

local ItemView = require(script.Parent.ItemView)
local WearModel = require(script.Parent.Parent:WaitForChild("Party"):WaitForChild("WearModel"))

local REMOVED = { "LuaSourceContainer", "Tool", "LayerCollector", "ParticleEmitter", "Sound", "ForceField", "Light" }
local CHAIN = {
	{ "HumanoidRootPart", "LowerTorso", "Root" },
	{ "LowerTorso", "UpperTorso", "Waist" },
	{ "UpperTorso", "Head", "Neck" },
	{ "UpperTorso", "LeftUpperArm", "LeftShoulder" },
	{ "LeftUpperArm", "LeftLowerArm", "LeftElbow" },
	{ "LeftLowerArm", "LeftHand", "LeftWrist" },
	{ "UpperTorso", "RightUpperArm", "RightShoulder" },
	{ "RightUpperArm", "RightLowerArm", "RightElbow" },
	{ "RightLowerArm", "RightHand", "RightWrist" },
	{ "LowerTorso", "LeftUpperLeg", "LeftHip" },
	{ "LeftUpperLeg", "LeftLowerLeg", "LeftKnee" },
	{ "LeftLowerLeg", "LeftFoot", "LeftAnkle" },
	{ "LowerTorso", "RightUpperLeg", "RightHip" },
	{ "RightUpperLeg", "RightLowerLeg", "RightKnee" },
	{ "RightLowerLeg", "RightFoot", "RightAnkle" },
}
local WRIST_TALL = 1.7
local NECK_TALL = 2.7
local STANDARD_ROOT_HEIGHT = 2
local NECK_FROM = Vector3.new(0, 0.16, -1)

local player = Players.LocalPlayer

local WearPreview = {}

local rig: Model? = nil
local worn: WearModel.Worn? = nil

local function isRemoved(instance: Instance): boolean
	for _, class in REMOVED do
		if instance:IsA(class) then
			return true
		end
	end
	return false
end

local function stand(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	root.CFrame = CFrame.identity
	for _, link in CHAIN do
		local from, to = model:FindFirstChild(link[1]) :: BasePart, model:FindFirstChild(link[2]) :: BasePart
		local name = link[3] .. "RigAttachment"
		local first = from and from:FindFirstChild(name) :: Attachment
		local second = to and to:FindFirstChild(name) :: Attachment
		if first and second then
			to.CFrame = from.CFrame * first.CFrame * second.CFrame:Inverse()
		end
	end
	for _, accessory in model:GetChildren() do
		local handle = accessory:IsA("Accessory") and accessory:FindFirstChild("Handle")
		local joint = handle and handle:FindFirstChild("AccessoryWeld")
		if joint and joint:IsA("JointInstance") and joint.Part1 then
			handle.CFrame = joint.Part1.CFrame * joint.C1 * joint.C0:Inverse()
		elseif handle then
			local own = handle:FindFirstChildOfClass("Attachment")
			for _, part in if own then model:GetChildren() else {} do
				local match = part:IsA("BasePart") and part:FindFirstChild(own.Name)
				if match then
					handle.CFrame = part.CFrame * match.CFrame * own.CFrame:Inverse()
					break
				end
			end
		end
	end
end

local function copyPlayer(): Model?
	local character = player.Character
	if not character or not character:FindFirstChild("HumanoidRootPart") then
		return nil
	end
	local wasArchivable = character.Archivable
	character.Archivable = true
	local model = character:Clone()
	character.Archivable = wasArchivable
	local old = model:FindFirstChild("Wearing")
	if old then
		old:Destroy()
	end
	for _, instance in model:GetDescendants() do
		if isRemoved(instance) then
			instance:Destroy()
		elseif instance:IsA("BasePart") then
			instance.Anchored = true
		elseif instance:IsA("Humanoid") then
			instance.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			instance.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end
	stand(model)
	return model
end

function WearPreview.reset()
	rig = nil
	worn = nil
end

function WearPreview.show(view: ViewportFrame, designs: { any }, at: string): ItemView.Shot?
	local model = rig
	if not model or not model:IsDescendantOf(view) then
		view:ClearAllChildren()
		model = copyPlayer()
		if not model then
			return nil
		end
		local world = Instance.new("WorldModel")
		world.Parent = view
		model.Parent = world
		rig = model
		worn = nil
	end
	if worn then
		worn.model:Destroy()
	end
	if view.CurrentCamera then
		view.CurrentCamera:Destroy()
	end
	local dressed = WearModel.dress(model, designs, true)
	dressed.model.Parent = model.Parent
	worn = dressed
	local height = model.HumanoidRootPart.Size.Y / STANDARD_ROOT_HEIGHT
	local limb = model:FindFirstChild(at .. "LowerArm") :: BasePart?
	if limb then
		local side = if at == "Left" then -1 else 1
		return ItemView.frame(view, WRIST_TALL * height, limb.Position, Vector3.new(side * 0.45, 0.25, -1))
	end
	local torso = model:FindFirstChild("UpperTorso") :: BasePart
	return ItemView.frame(view, NECK_TALL * height, torso.Position + Vector3.yAxis * torso.Size.Y * 0.4, NECK_FROM)
end

function WearPreview.loose(view: ViewportFrame, design: any)
	view:ClearAllChildren()
	local model = WearModel.loose(design).model
	model.Parent = view
	local box, size = model:GetBoundingBox()
	ItemView.frame(view, math.max(size.X, size.Y) * 1.15, box.Position, Vector3.new(0, 0.5, -1))
end

function WearPreview.glow()
	if worn then
		WearModel.glow(worn)
	end
end

return WearPreview
