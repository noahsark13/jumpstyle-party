local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Gate = require(Config:WaitForChild("Bar")).Gate
local Shop = require(Config:WaitForChild("Shop"))

local BARTENDER_ATTRIBUTE = "Bartender"

local BottlePrice = {}

function BottlePrice.hasDiscount(player: Player): boolean
	return Gate.BartenderPassId ~= 0 and player:GetAttribute(BARTENDER_ATTRIBUTE) == true
end

function BottlePrice.of(player: Player, price: number): number
	return if BottlePrice.hasDiscount(player) then math.ceil(price * Shop.Bartender.PriceShare) else price
end

return BottlePrice
