--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.Drinking).Orders
local DrinkEffects = require(ReplicatedStorage.Bar.DrinkEffects)

local Orders = {}

local function set(player: Player, name: string?)
	player:SetAttribute("OrderedAt", if name then Workspace:GetServerTimeNow() else nil)
	player:SetAttribute("Order", name)
end

function Orders.place(player: Player, name: unknown): boolean
	if typeof(name) ~= "string" or not DrinkEffects.recipe(name) then
		return false
	elseif player:GetAttribute("Order") == name then
		set(player, nil)
		return false
	end
	set(player, name)
	return true
end

function Orders.fill(player: Player, name: string): boolean
	if player:GetAttribute("Order") ~= name then
		return false
	end
	set(player, nil)
	return true
end

function Orders.expire()
	local now = Workspace:GetServerTimeNow()
	for _, player in Players:GetPlayers() do
		local at = player:GetAttribute("OrderedAt")
		if at and now - at > Config.keepSeconds then
			set(player, nil)
		end
	end
end

return Orders
