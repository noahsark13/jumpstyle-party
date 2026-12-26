--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Chug = require(ReplicatedStorage.Config.Drinking).Chug
local Drink = require(ReplicatedStorage.Config.Party).Drink
local Drunkenness = require(ServerScriptService.Bar.Drunkenness)

local HandDrinks = {}

function HandDrinks.attach(player: Player, tool: Tool, ingredient: string)
	local press = 0
	local sippedAt = -math.huge

	local function isReady(): boolean
		return tool.Parent ~= nil and tool.Parent == player.Character and not Drunkenness.isDown(player)
	end

	local function swallow(ounces: number)
		Drunkenness.drink(player, { { ingredient = ingredient, ounces = ounces } })
	end

	local function sip()
		local now = os.clock()
		if now - sippedAt < Drink.SipGap then
			return
		end
		sippedAt = now
		tool:SetAttribute("Sips", (tool:GetAttribute("Sips") :: number? or 0) + 1)
		swallow(Drink.Sip)
	end

	local function chug(own: number)
		local startedAt = os.clock()
		tool:SetAttribute("Chugging", true)
		while press == own and isReady() and os.clock() - startedAt < Drink.LongestChug do
			swallow(Drink.Chug * task.wait(Drink.ChugStep))
		end
		if press == own then
			press += 1
		end
		tool:SetAttribute("Chugging", nil)
	end

	tool.Equipped:Connect(function()
		task.wait(Drink.OpenAfter)
		if isReady() then
			tool:SetAttribute("Opened", true)
		end
	end)
	tool.Unequipped:Connect(function()
		press += 1
	end)
	tool.Activated:Connect(function()
		if not isReady() or tool:GetAttribute("Chugging") then
			return
		end
		tool:SetAttribute("Opened", true)
		press += 1
		local own = press
		task.wait(Chug.holdSeconds)
		if press == own and isReady() then
			chug(own)
		end
	end)
	tool.Deactivated:Connect(function()
		press += 1
		if isReady() and not tool:GetAttribute("Chugging") then
			sip()
		end
	end)
end

return HandDrinks
