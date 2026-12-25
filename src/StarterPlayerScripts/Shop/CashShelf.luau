local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cash = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Cash"))
local Money = require(ReplicatedStorage:WaitForChild("Cash"):WaitForChild("Money"))
local RobuxPrices = require(script.Parent.RobuxPrices)
local ShopConfig = require(ReplicatedStorage.Config:WaitForChild("Shop"))

local buyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Cash_Buy")

local CashShelf = {}

local art: TextLabel

local function itemFor(id: string)
	local pack = Cash.Packs[id]
	return {
		id = id,
		short = pack.Name,
		name = pack.Name,
		about = `{Money.format(pack.Amount)} to spend on anything in the shop`,
		accent = ShopConfig.Accents.Cash,
		product = id,
		robuxLabel = "Buy for ",
		staysOpen = true,
		show = function(view: ViewportFrame)
			local label = art:Clone()
			label.Text = Money.format(pack.Amount)
			label.Visible = true
			label.Parent = view
			return nil
		end,
		buyRobux = function()
			buyRemote:FireServer(id)
		end,
	}
end

function CashShelf.start(template: TextLabel)
	art = template
end

function CashShelf.isOnSale(): boolean
	for _, id in Cash.Packs.Order do
		if RobuxPrices.product(id) then
			return true
		end
	end
	return false
end

function CashShelf.items()
	local items = {}
	for _, id in Cash.Packs.Order do
		table.insert(items, itemFor(id))
	end
	return items
end

return CashShelf
