local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BeatClock = require(script.Parent.Parent:WaitForChild("Dancing"):WaitForChild("BeatClock"))
local ClubAccent = require(ReplicatedStorage:WaitForChild("Lighting"):WaitForChild("ClubAccent"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Projections"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))

local LOGO_TAG = "ProjectedLogo"
local BLACK = Color3.new()
local WHITE = Color3.new(1, 1, 1)

type Copy = { image: ImageLabel, across: number, down: number }
type LogoView = {
	part: BasePart,
	image: ImageLabel,
	transparency: number,
	shine: ImageLabel,
	sweep: UIGradient,
	copies: { Copy },
	haze: Beam,
	light: SpotLight,
	lens: BasePart,
}

local logos: { [Instance]: LogoView } = {}

local function wave(now: number, seconds: number): number
	return math.sin(now * 2 * math.pi / seconds)
end

local function addLogo(gui: Instance)
	local part = gui.Parent
	if logos[gui] or not part or not part:IsA("BasePart") or not gui:IsDescendantOf(Workspace) then
		return
	end
	local model = part.Parent :: Instance
	local throw = model:WaitForChild("Throw")
	local image = gui:WaitForChild("Logo") :: ImageLabel
	local shine = gui:WaitForChild("Shine") :: ImageLabel
	local view: LogoView = {
		part = part,
		image = image,
		transparency = image.ImageTransparency,
		shine = shine,
		sweep = shine:WaitForChild("Sweep") :: UIGradient,
		copies = {},
		haze = throw:WaitForChild("Haze") :: Beam,
		light = throw:WaitForChild("SpotLight") :: SpotLight,
		lens = model:WaitForChild("lens") :: BasePart,
	}
	for _, child in gui:GetChildren() do
		local angle = child:GetAttribute("Angle")
		if angle and child:IsA("ImageLabel") then
			table.insert(view.copies, {
				image = child,
				across = math.cos(math.rad(angle)),
				down = math.sin(math.rad(angle)),
			})
		end
	end
	if gui:IsDescendantOf(Workspace) then
		logos[gui] = view
	end
end

local function colorAt(now: number): Color3
	local hue, saturation, value = ClubAccent.get():ToHSV()
	local swung = (hue + Config.Color.HueSwing * wave(now, Config.Color.SwingSeconds)) % 1
	return Color3.fromHSV(swung, saturation, value):Lerp(WHITE, Config.Color.Whiten)
end

local function paint(view: LogoView, color: Color3)
	view.image.ImageColor3 = color
	view.shine.ImageColor3 = color:Lerp(WHITE, Config.Color.ShineWhiten)
	for _, copy in view.copies do
		copy.image.ImageColor3 = color
	end
	view.haze.Color = ColorSequence.new(color)
	view.light.Color = color
	view.lens.Color = BLACK:Lerp(color, Config.Color.LensLevel)
end

local function move(view: LogoView, now: number, glow: number)
	local sway = Config.Sway
	local across = sway.Across * wave(now, sway.AcrossSeconds)
	local down = sway.Down * wave(now, sway.DownSeconds)
	local tilt = sway.TiltDegrees * wave(now, sway.TiltSeconds)
	local position = UDim2.fromScale(0.5 + across, 0.5 + down)
	local blur = 0.5 + 0.5 * wave(now, Config.Focus.Seconds)
	local spread = math.lerp(Config.Focus.SharpPixels, Config.Focus.SoftPixels, blur)

	view.image.Position = position
	view.image.Rotation = tilt
	view.image.ImageTransparency = view.transparency + Config.Focus.SoftFade * blur - Config.BeatGlow * glow
	for _, copy in view.copies do
		copy.image.Position = position + UDim2.fromOffset(copy.across * spread, copy.down * spread)
		copy.image.Rotation = tilt
	end

	view.shine.Position = position
	view.shine.Rotation = tilt
	local crossed = math.min((now % Config.Sweep.EverySeconds) / Config.Sweep.CrossSeconds, 1)
	view.sweep.Offset = Vector2.new(crossed * 2 - 1, 0)
end

CollectionService:GetInstanceAddedSignal(LOGO_TAG):Connect(addLogo)
CollectionService:GetInstanceRemovedSignal(LOGO_TAG):Connect(function(gui)
	logos[gui] = nil
end)
for _, gui in CollectionService:GetTagged(LOGO_TAG) do
	task.spawn(addLogo, gui)
end

RunService.PreRender:Connect(function()
	local now = Workspace:GetServerTimeNow() % 86400
	local still = GuiService.ReducedMotionEnabled
	local bpm, beat = BeatClock.read()
	local glow = if bpm and PlayerSettings.get("FlashingLights") then (1 - beat % 1) ^ 2 else 0
	local eye = Workspace.CurrentCamera.CFrame.Position
	for _, view in logos do
		if (view.part.Position - eye).Magnitude <= Config.Reach then
			paint(view, colorAt(now))
			if not still then
				move(view, now, glow)
			end
		end
	end
end)
