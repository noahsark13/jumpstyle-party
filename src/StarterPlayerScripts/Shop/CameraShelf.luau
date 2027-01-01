local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Inventory"))
local ItemView = require(script.Parent.ItemView)
local Party = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party"))
local PhotoLooks = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PhotoLooks"))
local Photos = require(ReplicatedStorage.Config:WaitForChild("Photos"))
local ShopConfig = require(ReplicatedStorage.Config:WaitForChild("Shop"))

local TALL = 1.2
local FROM = Vector3.new(-0.28, 0.2, -1)

local player = Players.LocalPlayer
local props = ReplicatedStorage:WaitForChild("PhotoProps")
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Photo_Action")

local CameraShelf = {}

export type Owned = { id: number, look: string?, shots: number?, out: boolean }

function CameraShelf.owned(): { Owned }
	local text = player:GetAttribute("Cameras")
	return if text then HttpService:JSONDecode(text) else {}
end

local function hasPermanent(): boolean
	for _, camera in CameraShelf.owned() do
		if not camera.look then
			return true
		end
	end
	return false
end

local function nextCamera(look: string?): Owned?
	local worn = nil
	for _, camera in CameraShelf.owned() do
		if camera.look == look then
			if not camera.out then
				return camera
			end
			worn = camera
		end
	end
	return worn
end

local function addEquip(item, look: string?)
	item.equipText = function(): string?
		local camera = nextCamera(look)
		if not camera then
			return nil
		end
		return if camera.out then Inventory.UnequipText else Inventory.EquipText
	end
	item.equip = function()
		local camera = nextCamera(look)
		if camera then
			actionRemote:FireServer("Carry", camera.id)
		end
	end
	item.staysOpen = true
	return item
end

local function show(view: ViewportFrame, name: string, sleeve: { [string]: Color3 }?): ItemView.Shot
	local model = props:WaitForChild(name):Clone()
	for part, colour in sleeve or {} do
		model:WaitForChild(part).Color = colour
	end
	model:PivotTo(CFrame.identity)
	model.Parent = view
	return ItemView.frame(view, TALL, Vector3.zero, FROM)
end

function CameraShelf.describe(id: string?)
	if not id then
		return {
			short = Photos.Permanent.Name,
			name = Photos.Permanent.Name,
			about = `{Photos.Permanent.About}\n{Party.KeepText}`,
			accent = ShopConfig.Accents.Permanent,
			show = function(view: ViewportFrame): ItemView.Shot
				return show(view, "Camera")
			end,
		}
	end
	local look = PhotoLooks.Looks[id]
	return {
		short = look.Name,
		name = `{look.Name} Camera`,
		about = look.About,
		accent = look.Swatch,
		show = function(view: ViewportFrame): ItemView.Shot
			return show(view, "DisposableCamera", look.Sleeve)
		end,
	}
end

local function disposable(id: string)
	local info = CameraShelf.describe(id)
	return addEquip({
		id = id,
		short = info.short,
		name = info.name,
		about = `{info.about}\n{Photos.Disposable.Shots} photos`,
		accent = info.accent,
		price = function(): number
			return Photos.Disposable.Price
		end,
		fullPrice = Photos.Disposable.Price,
		product = "Camera",
		show = info.show,
		blocked = function(): string?
			return if hasPermanent() then "You Have This Film" else nil
		end,
		buy = function()
			actionRemote:FireServer("Buy", id)
		end,
		buyRobux = function()
			actionRemote:FireServer("BuyRobux", id)
		end,
	}, id)
end

local function permanentItem()
	local info = CameraShelf.describe()
	return addEquip({
		id = "Permanent",
		short = info.short,
		name = info.name,
		about = info.about,
		accent = info.accent,
		pass = "Camera",
		show = info.show,
		owned = function(): string?
			return if hasPermanent() then "Owned" else nil
		end,
		blocked = function(): string?
			return if hasPermanent() then "Owned" else nil
		end,
		buyRobux = function()
			actionRemote:FireServer("BuyPass")
		end,
	})
end

function CameraShelf.items()
	local items = { permanentItem() }
	for _, id in PhotoLooks.Disposable do
		table.insert(items, disposable(id))
	end
	return items
end

return CameraShelf
