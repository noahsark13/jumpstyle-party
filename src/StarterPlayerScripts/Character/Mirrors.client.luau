local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Mirrors"))
local Reflection = require(script.Parent:WaitForChild("Reflection"))

local MIRROR_TAG = "Mirror"

type Subject = {
	character: Model,
	reflection: Reflection.Reflection?,
	staleAt: number?,
	connections: { RBXScriptConnection },
}
type Mirror = { pane: BasePart, folder: Folder, subjects: { [Model]: Subject } }

local mirrors: { [Instance]: Mirror } = {}
local nextPick = 0

local function faceOf(pane: BasePart): CFrame
	return pane.CFrame * CFrame.new(0, 0, -pane.Size.Z / 2)
end

local function dropSubject(mirror: Mirror, character: Model)
	local subject = mirror.subjects[character]
	if not subject then
		return
	end
	mirror.subjects[character] = nil
	for _, connection in subject.connections do
		connection:Disconnect()
	end
	if subject.reflection then
		Reflection.destroy(subject.reflection)
	end
end

local function addSubject(mirror: Mirror, character: Model)
	local subject: Subject = { character = character, reflection = nil, staleAt = 0, connections = {} }
	local function changed(instance: Instance)
		if
			instance:IsA("BasePart")
			or instance:IsA("Clothing")
			or instance:IsA("Decal")
			or instance:IsA("SurfaceAppearance")
		then
			subject.staleAt = subject.staleAt or os.clock() + Config.RebuildSeconds
		end
	end
	table.insert(subject.connections, character.DescendantAdded:Connect(changed))
	table.insert(subject.connections, character.DescendantRemoving:Connect(changed))
	mirror.subjects[character] = subject
end

local function clear(mirror: Mirror)
	for character in mirror.subjects do
		dropSubject(mirror, character)
	end
end

local function isWatched(mirror: Mirror): boolean
	local face = faceOf(mirror.pane)
	local eye = face:PointToObjectSpace(Workspace.CurrentCamera.CFrame.Position)
	return eye.Z < 0 and eye.Magnitude <= Config.ViewerReach
end

local function pick(mirror: Mirror)
	local face = faceOf(mirror.pane)
	local near = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character.PrimaryPart
		if not character or not root then
			continue
		end
		local place = face:PointToObjectSpace(root.Position)
		if place.Z < 0 and place.Magnitude <= Config.SubjectReach then
			table.insert(near, { character = character, distance = place.Magnitude })
		end
	end
	table.sort(near, function(a, b)
		return a.distance < b.distance
	end)

	local chosen = {}
	for index = 1, math.min(#near, Config.MostReflections) do
		chosen[near[index].character] = true
	end
	for character in mirror.subjects do
		if not chosen[character] then
			dropSubject(mirror, character)
		end
	end
	for character in chosen do
		if not mirror.subjects[character] then
			addSubject(mirror, character)
		end
	end
end

local function refresh(mirror: Mirror)
	local now = os.clock()
	for _, subject in mirror.subjects do
		if subject.staleAt and now >= subject.staleAt then
			subject.staleAt = nil
			if subject.reflection then
				Reflection.destroy(subject.reflection)
			end
			subject.reflection = Reflection.new(subject.character, mirror.folder)
		elseif subject.reflection then
			Reflection.matchLooks(subject.reflection)
		end
	end
end

local function addMirror(pane: Instance)
	if mirrors[pane] or not pane:IsA("BasePart") or not pane:IsDescendantOf(Workspace) then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Reflections"
	folder.Parent = Workspace
	mirrors[pane] = { pane = pane, folder = folder, subjects = {} }
end

local function removeMirror(pane: Instance)
	local mirror = mirrors[pane]
	if not mirror then
		return
	end
	mirrors[pane] = nil
	clear(mirror)
	mirror.folder:Destroy()
end

local function keepCameraInRoom()
	local camera = Workspace.CurrentCamera
	local focus = camera.Focus.Position
	for _, mirror in mirrors do
		local face = faceOf(mirror.pane)
		local eye = face:PointToObjectSpace(camera.CFrame.Position)
		local target = face:PointToObjectSpace(focus)
		if eye.Z > -Config.CameraGap and target.Z < -Config.CameraGap and target.Magnitude <= Config.ViewerReach then
			local along = (target.Z + Config.CameraGap) / (target.Z - eye.Z)
			local crossing = target:Lerp(eye, along)
			local size = mirror.pane.Size
			if math.abs(crossing.X) <= size.X / 2 and math.abs(crossing.Y) <= size.Y / 2 then
				camera.CFrame += (focus - camera.CFrame.Position) * (1 - along)
			end
		end
	end
end

RunService:BindToRenderStep("MirrorCamera", Enum.RenderPriority.Camera.Value + 1, keepCameraInRoom)

CollectionService:GetInstanceAddedSignal(MIRROR_TAG):Connect(addMirror)
CollectionService:GetInstanceRemovedSignal(MIRROR_TAG):Connect(removeMirror)
for _, pane in CollectionService:GetTagged(MIRROR_TAG) do
	addMirror(pane)
end

RunService.PreSimulation:Connect(function()
	local now = os.clock()
	local picking = now >= nextPick
	if picking then
		nextPick = now + Config.PickSeconds
	end
	for _, mirror in mirrors do
		if picking then
			if isWatched(mirror) then
				pick(mirror)
				refresh(mirror)
			else
				clear(mirror)
			end
		end
		local face = faceOf(mirror.pane)
		for _, subject in mirror.subjects do
			if subject.reflection then
				Reflection.move(subject.reflection, face)
			end
		end
	end
end)
