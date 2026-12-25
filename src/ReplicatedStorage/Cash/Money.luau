local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Cash"))

local Money = {}

function Money.format(amount: number): string
	local grouped = string.reverse((string.gsub(string.reverse(tostring(amount)), "(%d%d%d)", "%1,")))
	return Config.Sign .. (string.gsub(grouped, "^,", ""))
end

return Money
