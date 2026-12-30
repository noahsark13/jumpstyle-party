local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

local function carried(): (boolean, number)
	local permanent, count = false, 0
	for _, camera in CameraShelf.owned() do
		if camera.look then
			count += 1
		else
			permanent = true
		end
	end
	return permanent, count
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
	return {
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
			local permanent, count = carried()
			if permanent then
				return "You have this film"
			elseif count >= Photos.Disposable.MostCarried then
				return `{Photos.Disposable.MostCarried} is the most you can own`
			end
			return nil
		end,
		buy = function()
			actionRemote:FireServer("Buy", id)
		end,
		buyRobux = function()
			actionRemote:FireServer("BuyRobux", id)
		end,
	}
end

local function permanentItem()
	local info = CameraShelf.describe()
	return {
		id = "Permanent",
		short = info.short,
		name = info.name,
		about = info.about,
		accent = info.accent,
		pass = "Camera",
		show = info.show,
		owned = function(): string?
			return if carried() then "Owned" else nil
		end,
		blocked = function(): string?
			return if carried() then "Owned" else nil
		end,
		buyRobux = function()
			actionRemote:FireServer("BuyPass")
		end,
	}
end

function CameraShelf.items()
	local items = { permanentItem() }
	for _, id in PhotoLooks.Disposable do
		table.insert(items, disposable(id))
	end
	return items
end

return CameraShelf
