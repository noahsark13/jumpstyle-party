--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lighting"))
local LightingTypes = require(script.Parent:WaitForChild("LightingTypes"))

local PALETTE_ATTRIBUTE = "PaletteIndex"
local LIFT_STEP = 0.04

export type Listener = (Color3) -> ()

local ClubAccent = {}

local listeners: { [Listener]: boolean } = {}
local lightingEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_Lighting")

local function luminance(color: Color3): number
	return 0.2126 * color.R ^ 2.2 + 0.7152 * color.G ^ 2.2 + 0.0722 * color.B ^ 2.2
end

local function readable(color: Color3): Color3
	local lifted = color
	local lift = 0
	while luminance(lifted) < Config.Accent.MinLuminance and lift < 1 do
		lift += LIFT_STEP
		lifted = color:Lerp(Color3.new(1, 1, 1), lift)
	end
	return lifted
end

local function paletteAccent(): Color3
	local index = lightingEvent:GetAttribute(PALETTE_ATTRIBUTE)
	local palette = LightingTypes.Palettes[index or LightingTypes.defaultControls().paletteIndex]
	return readable(palette.colors[1])
end

local current = paletteAccent()
local fade: RBXScriptConnection? = nil

local function announce()
	for listener in listeners do
		listener(current)
	end
end

local function fadeTo(target: Color3)
	if fade then
		fade:Disconnect()
	end
	local from = current
	local elapsed = 0
	fade = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		local alpha = math.min(elapsed / Config.Fade.PaletteSeconds, 1)
		current = from:Lerp(target, alpha)
		announce()
		if alpha >= 1 and fade then
			fade:Disconnect()
			fade = nil
		end
	end)
end

lightingEvent:GetAttributeChangedSignal(PALETTE_ATTRIBUTE):Connect(function()
	fadeTo(paletteAccent())
end)

function ClubAccent.get(): Color3
	return current
end

function ClubAccent.listen(listener: Listener): () -> ()
	listeners[listener] = true
	listener(current)
	return function()
		listeners[listener] = nil
	end
end

return ClubAccent
