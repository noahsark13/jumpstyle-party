local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local StarterGui = game:GetService("StarterGui")

local HIDDEN_ATTRIBUTE = "HudHidden"

local player = Players.LocalPlayer

local HudHider = {}

function HudHider.start(keep: ScreenGui): () -> ()
	local wanted: { [ScreenGui]: boolean } = {}
	local connections: { RBXScriptConnection } = {}

	local function hide(instance: Instance)
		if not instance:IsA("ScreenGui") or instance == keep or wanted[instance] ~= nil then
			return
		end
		wanted[instance] = instance.Enabled
		instance.Enabled = false
		table.insert(
			connections,
			instance:GetPropertyChangedSignal("Enabled"):Connect(function()
				if instance.Enabled then
					wanted[instance] = true
					instance.Enabled = false
				end
			end)
		)
	end

	local playerGui = player:WaitForChild("PlayerGui")
	table.insert(connections, playerGui.ChildAdded:Connect(hide))
	for _, child in playerGui:GetChildren() do
		hide(child)
	end
	player:SetAttribute(HIDDEN_ATTRIBUTE, true)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
	ProximityPromptService.Enabled = false

	return function()
		for _, connection in connections do
			connection:Disconnect()
		end
		for gui, enabled in wanted do
			gui.Enabled = enabled
		end
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, true)
		player:SetAttribute(HIDDEN_ATTRIBUTE, nil)
		ProximityPromptService.Enabled = true
	end
end

return HudHider
