local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemView = require(script.Parent.ItemView)
local PhotoLooks = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PhotoLooks"))
local Photos = require(ReplicatedStorage.Config:WaitForChild("Photos"))
local ShopConfig = require(ReplicatedStorage.Config:WaitForChild("Shop"))

local TALL = 1.2
local FROM = Vector3.new(-0.28, 0.2, -1)

local player = Players.LocalPlayer
local props = ReplicatedStorage:WaitForChild("PhotoProps")
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Photo_Action")

local CameraShelf = {}

local function carried(): (boolean, number)
	local permanent, count = false, 0
	for _, holder in { player.Character, player:FindFirstChildOfClass("Backpack") } do
		for _, tool in holder:GetChildren() do
			if tool:GetAttribute("PhotoItem") == "Camera" then
				if tool:GetAttribute("Look") then
					count += 1
				else
					permanent = true
				end
			end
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

local function disposable(id: string)
	local look = PhotoLooks.Looks[id]
	return {
		id = id,
		short = look.Name,
		name = `{look.Name} Camera`,
		about = `{look.About}. {Photos.Disposable.Shots} photos on it`,
		accent = look.Swatch,
		price = function(): number
			return Photos.Disposable.Price
		end,
		fullPrice = Photos.Disposable.Price,
		product = "Camera",
		show = function(view: ViewportFrame): ItemView.Shot
			return show(view, "DisposableCamera", look.Sleeve)
		end,
		blocked = function(): string?
			local permanent, count = carried()
			if permanent then
				return "You have this film"
			elseif count >= Photos.Disposable.MostCarried then
				return "Your bag is full"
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
	return {
		id = "Permanent",
		short = Photos.Permanent.Name,
		name = Photos.Permanent.Name,
		about = `Yours to keep. Never runs out, with all {#PhotoLooks.Disposable + #PhotoLooks.PassOnly} films on it`,
		accent = ShopConfig.Accents.Permanent,
		pass = "Camera",
		show = function(view: ViewportFrame): ItemView.Shot
			return show(view, "Camera")
		end,
		blocked = function(): string?
			return if carried() then "In your bag" else nil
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
