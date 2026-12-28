local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Money = require(ReplicatedStorage:WaitForChild("Cash"):WaitForChild("Money"))

local ROBUX = "\u{E002}"

local Amounts = {}

local function grouped(amount: number): string
	local text = string.reverse((string.gsub(string.reverse(tostring(amount)), "(%d%d%d)", "%1,")))
	return (string.gsub(text, "^,", ""))
end

function Amounts.clock(seconds: number): string
	local whole = math.floor(seconds)
	local hours, minutes = whole // 3600, whole % 3600 // 60
	if hours > 0 then
		return if minutes > 0 then `{grouped(hours)}h {minutes}m` else `{grouped(hours)}h`
	elseif minutes > 0 then
		return `{minutes}m`
	end
	return `{whole}s`
end

function Amounts.format(amount: number, show: string?): string
	local whole = math.floor(amount)
	if show == "Time" then
		return Amounts.clock(whole)
	elseif show == "Cash" then
		return Money.format(whole)
	elseif show == "Robux" then
		return `{ROBUX} {grouped(whole)}`
	end
	return grouped(whole)
end

return Amounts
