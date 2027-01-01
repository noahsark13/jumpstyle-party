local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Cash"))

local Money = {}

function Money.plain(amount: number): string
	local grouped = string.reverse((string.gsub(string.reverse(tostring(amount)), "(%d%d%d)", "%1,")))
	return (string.gsub(grouped, "^,", ""))
end

function Money.format(amount: number): string
	return Config.Sign .. Money.plain(amount)
end

return Money
