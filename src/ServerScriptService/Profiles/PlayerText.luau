local TextChatService = game:GetService("TextChatService")
local TextService = game:GetService("TextService")

local FILTER_FAILED = "Couldn't check that text, try again"
local FILTERED = "Roblox's text filter blocked that"

local PlayerText = {}

function PlayerText.clean(player: Player, raw: unknown, most: number): (string?, string?)
	if type(raw) ~= "string" or #raw > most * 4 then
		return nil, nil
	end
	local length = utf8.len(raw)
	if not length or length > most then
		return nil, `Keep it under {most} characters`
	end
	local text = string.gsub(string.gsub(raw, "%s+", " "), "^%s*(.-)%s*$", "%1")
	if text == "" then
		return "", nil
	end
	local ok, filtered = pcall(function()
		local result = TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		warn(`[Text] Filter failed: {filtered}`)
		return nil, FILTER_FAILED
	elseif filtered ~= text and not string.find(string.gsub(filtered, "[#%s%p]", ""), ".") then
		return nil, FILTERED
	end
	return filtered, nil
end

function PlayerText.mayWrite(player: Player): boolean
	local ok, can = pcall(function()
		return TextChatService:CanUserChatAsync(player.UserId)
	end)
	return ok and can
end

return PlayerText
