local KEPT_CLASSES = {
	"BasePart",
	"DataModelMesh",
	"Decal",
	"SurfaceAppearance",
	"Clothing",
	"ShirtGraphic",
	"BodyColors",
	"CharacterMesh",
	"Humanoid",
	"BaseWrap",
	"Attachment",
	"AnimationConstraint",
	"RigidConstraint",
	"JointInstance",
	"WeldConstraint",
	"Accoutrement",
	"Model",
	"Folder",
	"BackpackItem",
}
local INDEX_ATTRIBUTE = "MirrorIndex"

type Pair = { copy: BasePart, source: BasePart }
type Limb = { joint: AnimationConstraint | Motor6D, from: BasePart, to: BasePart, before: CFrame, after: CFrame }
export type Reflection = {
	model: Model,
	limbs: { Limb },
	loose: { BasePart },
	looseSources: { BasePart },
	places: { CFrame },
	looks: { Pair },
}

local Reflection = {}

local function isKept(instance: Instance): boolean
	for _, class in KEPT_CLASSES do
		if instance:IsA(class) then
			return true
		end
	end
	return false
end

local function otherSide(name: string): string
	if string.sub(name, 1, 4) == "Left" then
		return "Right" .. string.sub(name, 5)
	elseif string.sub(name, 1, 5) == "Right" then
		return "Left" .. string.sub(name, 6)
	end
	return name
end

local function partIn(character: Model, name: string): BasePart?
	local part = character:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

local function acrossMirror(place: CFrame): CFrame
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = place:GetComponents()
	return CFrame.new(x, y, -z, -r00, r01, r02, -r10, r11, r12, r20, -r21, -r22)
end

local function swapSides(place: CFrame): CFrame
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = place:GetComponents()
	return CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
end

local function copyOf(character: Model, parts: { BasePart }): Model?
	local wasArchivable = character.Archivable
	for index, part in parts do
		part:SetAttribute(INDEX_ATTRIBUTE, index)
	end
	character.Archivable = true
	local model = character:Clone()
	character.Archivable = wasArchivable
	for _, part in parts do
		part:SetAttribute(INDEX_ATTRIBUTE, nil)
	end
	return model
end

local function quieten(model: Model)
	for _, tag in model:GetTags() do
		model:RemoveTag(tag)
	end
	for _, instance in model:GetDescendants() do
		if not isKept(instance) then
			instance:Destroy()
			continue
		end
		for _, tag in instance:GetTags() do
			instance:RemoveTag(tag)
		end
		if instance:IsA("BasePart") then
			instance.Anchored = false
			instance.Massless = true
			instance.CanCollide = false
			instance.CanTouch = false
			instance.CanQuery = false
			instance.LocalTransparencyModifier = 0
		elseif instance:IsA("Decal") then
			instance.LocalTransparencyModifier = 0
		elseif instance:IsA("Humanoid") then
			instance.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			instance.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			instance.RequiresNeck = false
			instance.BreakJointsOnDeath = false
			instance.EvaluateStateMachine = false
		end
	end
end

local function limbOf(joint: Instance, character: Model): Limb?
	local part0, part1, before, after
	if joint:IsA("AnimationConstraint") and joint.Attachment0 and joint.Attachment1 then
		part0, part1 = joint.Attachment0.Parent, joint.Attachment1.Parent
		before, after = joint.Attachment0.CFrame:Inverse(), joint.Attachment1.CFrame
	elseif joint:IsA("Motor6D") and joint.Part0 and joint.Part1 then
		part0, part1 = joint.Part0, joint.Part1
		before, after = joint.C0:Inverse(), joint.C1
	else
		return nil
	end
	local from = partIn(character, otherSide(part0.Name))
	local to = partIn(character, otherSide(part1.Name))
	if not from or not to then
		return nil
	end
	return { joint = joint, from = from, to = to, before = before, after = after }
end

local function isHolding(joint: Instance, freed: { [Instance]: boolean }): boolean
	if joint:IsA("JointInstance") or joint:IsA("WeldConstraint") then
		return (joint.Part0 ~= nil and freed[joint.Part0]) or (joint.Part1 ~= nil and freed[joint.Part1])
	elseif joint:IsA("RigidConstraint") then
		local first = joint.Attachment0 and joint.Attachment0.Parent
		local second = joint.Attachment1 and joint.Attachment1.Parent
		return (first ~= nil and freed[first]) or (second ~= nil and freed[second])
	end
	return false
end

local function letGo(model: Model, freed: { [Instance]: boolean })
	for _, joint in model:GetDescendants() do
		if isHolding(joint, freed) then
			joint:Destroy()
		end
	end
end

function Reflection.new(character: Model, parent: Instance): Reflection?
	local root = character.PrimaryPart
	if not root then
		return nil
	end
	local parts = {}
	for _, instance in character:GetDescendants() do
		if instance:IsA("BasePart") and instance.Archivable then
			table.insert(parts, instance)
		end
	end
	local model = copyOf(character, parts)
	if not model then
		return nil
	end
	quieten(model)

	local limbs, jointed = {}, {}
	for _, joint in model:GetDescendants() do
		local limb = limbOf(joint, character)
		if limb then
			table.insert(limbs, limb)
			jointed[limb.from.Name] = true
			jointed[limb.to.Name] = true
		end
	end

	local loose, looseSources, places, looks = {}, {}, {}, {}
	local freed: { [Instance]: boolean } = {}
	for _, copy in model:GetDescendants() do
		local index = copy:GetAttribute(INDEX_ATTRIBUTE)
		local source = index and parts[index]
		if not source then
			continue
		end
		copy:SetAttribute(INDEX_ATTRIBUTE, nil)
		table.insert(looks, { copy = copy, source = source })
		local isBody = copy.Parent == model and jointed[copy.Name] and source ~= root
		local isWorn = copy.Parent and copy.Parent:IsA("Accoutrement")
		if not isBody and not isWorn then
			table.insert(loose, copy)
			table.insert(looseSources, source)
			table.insert(places, CFrame.identity)
			copy.Anchored = true
			if source ~= root then
				freed[copy] = true
			end
		end
	end
	letGo(model, freed)
	model.Parent = parent
	return {
		model = model,
		limbs = limbs,
		loose = loose,
		looseSources = looseSources,
		places = places,
		looks = looks,
	}
end

function Reflection.move(reflection: Reflection, face: CFrame)
	local places = reflection.places
	for index, source in reflection.looseSources do
		places[index] = face * acrossMirror(face:ToObjectSpace(source.CFrame))
	end
	workspace:BulkMoveTo(reflection.loose, places, Enum.BulkMoveMode.FireCFrameChanged)
	for _, limb in reflection.limbs do
		limb.joint.Transform = limb.before * swapSides(limb.from.CFrame:ToObjectSpace(limb.to.CFrame)) * limb.after
	end
end

function Reflection.matchLooks(reflection: Reflection)
	for _, look in reflection.looks do
		look.copy.Transparency = look.source.Transparency
		look.copy.Color = look.source.Color
	end
end

function Reflection.destroy(reflection: Reflection)
	reflection.model:Destroy()
end

return Reflection
