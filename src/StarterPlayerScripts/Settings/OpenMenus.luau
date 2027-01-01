local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("MenuMouse"))

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local OpenMenus = {}

function OpenMenus.isAnyOpen(except: string?): boolean
	for guiName, panels in Config.Panels do
		local gui = playerGui:FindFirstChild(guiName)
		if gui and gui.Enabled and guiName ~= except then
			for _, name in panels do
				local panel = gui:FindFirstChild(name)
				if panel and panel.Visible then
					return true
				end
			end
		end
	end
	return false
end

return OpenMenus
