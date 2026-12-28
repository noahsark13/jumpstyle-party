local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.ClothesShop)

type Item = { Kind: string, Id: number, Sleeves: string? }

local function readTemplate(item: Item): string
	local description = Instance.new("HumanoidDescription")
	if item.Kind == "Shirt" then
		description.Shirt = item.Id
	else
		description.Pants = item.Id
	end
	local rig = Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R6)
	local clothing = rig:FindFirstChildOfClass(item.Kind)
	local template = ""
	if clothing and clothing:IsA("Shirt") then
		template = clothing.ShirtTemplate
	elseif clothing and clothing:IsA("Pants") then
		template = clothing.PantsTemplate
	end
	rig:Destroy()
	return template
end

local function loadTemplate(item: Item): string?
	for try = 1, Config.LoadTries do
		local ok, template = pcall(readTemplate, item)
		if ok and template ~= "" then
			return template
		end
		if try < Config.LoadTries then
			task.wait(Config.RetrySeconds)
		end
	end
	warn(`[ClothesShop] {item.Kind} {item.Id} did not load`)
	return nil
end

local function dress(piece: Instance, item: Item, template: string)
	for _, part in piece:GetDescendants() do
		if not part:IsA("MeshPart") then
			continue
		end
		local sleeves = part:GetAttribute("Sleeves")
		if sleeves then
			part.Transparency = if sleeves == item.Sleeves then 0 else 1
		end
		if part:GetAttribute("Print") then
			part.TextureID = template
		end
	end
end

local function fillSlot(slot: number, item: Item)
	local template = loadTemplate(item)
	if not template then
		return
	end
	for _, rack in CollectionService:GetTagged(Config.RackTag) do
		if not rack:IsDescendantOf(Workspace) then
			continue
		end
		for _, piece in rack:GetChildren() do
			if piece:GetAttribute("Slot") == slot and piece:GetAttribute("Kind") == item.Kind then
				dress(piece, item, template)
			end
		end
	end
end

for slot, item in Config.Items do
	task.spawn(fillSlot, slot, item)
end
