local shopScripts = script.Parent.Parent:WaitForChild("Shop")
local CameraShelf = require(shopScripts:WaitForChild("CameraShelf"))
local PartyShelf = require(shopScripts:WaitForChild("PartyShelf"))
local PassShelf = require(shopScripts:WaitForChild("PassShelf"))

local HotbarPicture = {}

function HotbarPicture.draw(tool: Tool, view: ViewportFrame): boolean
	local item = tool:GetAttribute("PartyItem")
	local show
	if item then
		show = function()
			PartyShelf.show(item, view)
		end
	elseif tool:GetAttribute("TipJar") then
		show = function()
			PassShelf.showJar(view)
		end
	elseif tool:GetAttribute("PhotoItem") == "Camera" then
		show = function()
			CameraShelf.describe(tool:GetAttribute("Look")).show(view)
		end
	end
	if show then
		task.spawn(show)
	end
	return show ~= nil
end

return HotbarPicture
