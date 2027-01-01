local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Configs = ReplicatedStorage:WaitForChild("Config")
local Bar = require(Configs:WaitForChild("Bar"))
local Passes = require(Configs:WaitForChild("Passes"))
local Photos = require(Configs:WaitForChild("Photos"))
local Shop = require(Configs:WaitForChild("Shop"))

local SYMBOL = "\u{E002}"
local PASSES = {
	Bartender = Bar.Gate.BartenderPassId,
	Camera = Photos.Permanent.PassId,
	Vip = Passes.Vip.PassId,
	DJ = Passes.DJ.PassId,
	DoubleCash = Passes.DoubleCash.PassId,
	TipJar = Passes.TipJar.PassId,
}

local RobuxPrices = {}

local products: { [string]: number } = {}
local passes: { [string]: number } = {}
local watchers: { () -> () } = {}

local function fetch(into: { [string]: number }, key: string, id: number, kind: Enum.InfoType, onChanged: () -> ())
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfoAsync(id, kind)
	end)
	if not ok then
		warn(`[Shop] Price for {key} failed: {info}`)
	elseif info.PriceInRobux then
		into[key] = info.PriceInRobux
		onChanged()
	end
end

function RobuxPrices.format(amount: number): string
	return `{SYMBOL} {amount}`
end

function RobuxPrices.product(key: string): number?
	return products[key]
end

function RobuxPrices.pass(key: string): number?
	return passes[key]
end

function RobuxPrices.watch(onChanged: () -> ())
	table.insert(watchers, onChanged)
end

function RobuxPrices.start(onChanged: () -> ())
	RobuxPrices.watch(onChanged)
	local function tellAll()
		for _, watcher in watchers do
			watcher()
		end
	end
	for key, product in Shop.Products do
		if product.Id ~= 0 then
			task.spawn(fetch, products, key, product.Id, Enum.InfoType.Product, tellAll)
		elseif RunService:IsStudio() then
			products[key] = product.Planned
		end
	end
	for key, id in PASSES do
		if id ~= 0 then
			task.spawn(fetch, passes, key, id, Enum.InfoType.GamePass, tellAll)
		elseif RunService:IsStudio() then
			passes[key] = Shop.PlannedPasses[key]
		end
	end
	tellAll()
end

return RobuxPrices
