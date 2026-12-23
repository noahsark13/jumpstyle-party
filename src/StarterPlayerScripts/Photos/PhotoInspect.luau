local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos")).Inspect
local PhotoBack = require(script.Parent.PhotoBack)
local PhotoPaper = require(script.Parent.PhotoPaper)

local BIND_NAME = "PhotoInspect"
local ACTION_NAME = "PhotoInspectInput"
local PANEL_GAP = 16
local FRONT = CFrame.Angles(0, math.pi, 0)
local BACK = CFrame.identity

export type Options = {
	back: { PhotoBack.Box },
	from: CFrame?,
	writing: boolean?,
	onPress: ((InputObject) -> boolean)?,
	onTap: ((Vector2?) -> ())?,
}

local PhotoInspect = {}

local template = ReplicatedStorage:WaitForChild("PhotoProps"):WaitForChild("Inspect")
local focus = Lighting:WaitForChild("PhotoFocus")
local grab =
	Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("PhotoGui"):WaitForChild("Viewer"):WaitForChild("Grab")

local model: Model? = nil
local turned = FRONT
local spin = Vector2.zero
local stick = Vector2.zero
local target: CFrame? = nil
local dragging: InputObject? = nil
local lastPoint = Vector2.zero
local lastMoveAt = 0
local zoom = 1
local shownZoom = 1
local pinchedFrom: number? = nil
local openedAt = 0
local startAt = CFrame.identity
local flipOnArrival = false
local onPress: ((InputObject) -> boolean)? = nil
local onTap: ((Vector2?) -> ())? = nil
local downAt = 0
local travelled = 0

local function rotate(by: Vector2)
	turned = (CFrame.Angles(by.Y, by.X, 0) * turned):Orthonormalize()
end

local function setZoom(wanted: number)
	zoom = math.clamp(wanted, Config.LeastZoom, Config.MostZoom)
end

local function viewSize(camera: Camera): (number, number)
	local tall = 2 * Config.Distance * math.tan(math.rad(camera.FieldOfView / 2))
	return tall * camera.ViewportSize.X / camera.ViewportSize.Y, tall
end

local function cardHeight(wide: number, tall: number): number
	return math.min(tall * Config.Fill, wide * Config.FillWide)
end

local function drawSheen(card: BasePart)
	local look, up = turned.LookVector, turned.UpVector
	local offset = Vector2.new(look.X * Config.SheenTravel, up.Z * Config.SheenTravel)
	card.Front.Sheen.UIGradient.Offset = offset
	local shade = Config.EdgeBrightness + (Config.FaceBrightness - Config.EdgeBrightness) * math.abs(look.Z)
	card.Front.Brightness = shade
	card.Back.Brightness = shade
end

local function step(dt: number)
	local current = model
	if not current then
		return
	end
	if target then
		turned = turned:Lerp(target, 1 - math.exp(-dt * Config.TurnFollow))
		if select(2, turned:ToObjectSpace(target):ToAxisAngle()) < 0.01 then
			turned = target
			target = nil
		end
	elseif stick.Magnitude > Config.StickDead then
		rotate(Vector2.new(stick.X, -stick.Y) * Config.StickSpeed * dt)
	elseif not dragging then
		rotate(spin * dt)
		spin *= math.exp(-dt * Config.SpinDrag)
	end
	shownZoom += (zoom - shownZoom) * (1 - math.exp(-dt * Config.ZoomFollow))
	local camera = Workspace.CurrentCamera
	local wide, tall = viewSize(camera)
	local size = cardHeight(wide, tall) * shownZoom
	local held = camera.CFrame * CFrame.new(0, tall * Config.Lift, -Config.Distance) * turned
	local arrived = math.clamp((os.clock() - openedAt) / Config.PickUpSeconds, 0, 1)
	if flipOnArrival and arrived == 1 then
		flipOnArrival = false
		target = BACK
	end
	local eased = 1 - (1 - arrived) ^ 3
	current:ScaleTo(1 + (size - 1) * eased)
	current:PivotTo(startAt:Lerp(held, eased))
	local dim = current.Dim
	dim.Size = Vector3.new(wide * 4, tall * 4, 0.01)
	dim.CFrame = camera.CFrame * CFrame.new(0, 0, -Config.Distance * 2)
	dim.Transparency = 1 - Config.Dim * eased
	current.Lamp.CFrame = camera.CFrame * CFrame.new(Config.Lamp * tall)
	focus.FarIntensity = Config.Blur * eased
	drawSheen(current.PrimaryPart)
end

local function onAction(_, state: Enum.UserInputState, input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		setZoom(zoom * Config.ZoomStep ^ input.Position.Z)
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		local ended = state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel
		stick = if ended then Vector2.zero else Vector2.new(input.Position.X, input.Position.Y)
		target = nil
	end
	return Enum.ContextActionResult.Sink
end

function PhotoInspect.showsBack(): boolean
	return (target or turned).LookVector.Z < 0
end

function PhotoInspect.face(back: boolean)
	flipOnArrival = false
	spin = Vector2.zero
	target = if back then BACK else FRONT
end

function PhotoInspect.turnOver()
	PhotoInspect.face(not PhotoInspect.showsBack())
end

function PhotoInspect.backPoint(point: Vector2): Vector2?
	local current = model
	if not current then
		return nil
	end
	local card = current.PrimaryPart
	local ray = Workspace.CurrentCamera:ScreenPointToRay(point.X, point.Y)
	local from = card.CFrame:PointToObjectSpace(ray.Origin)
	local along = card.CFrame:VectorToObjectSpace(ray.Direction)
	if from.Z <= card.Size.Z / 2 or along.Z >= 0 then
		return nil
	end
	local at = from + along * ((card.Size.Z / 2 - from.Z) / along.Z)
	return Vector2.new(0.5 + at.X / card.Size.X, 0.5 - at.Y / card.Size.Y)
end

local function flatWidth(): number
	local camera = Workspace.CurrentCamera
	local wide, tall = viewSize(camera)
	local card = template.PrimaryPart
	return cardHeight(wide, tall) / tall * camera.ViewportSize.Y * card.Size.X / card.Size.Y
end

function PhotoInspect.placeBeside(panel: GuiObject)
	local space = panel.Parent.AbsoluteSize.X
	local beside = space / 2 + flatWidth() / 2 + PANEL_GAP
	local furthest = space - panel.AbsoluteSize.X - PANEL_GAP
	panel.Position = UDim2.new(0, math.min(beside, furthest), panel.Position.Y.Scale, 0)
end

function PhotoInspect.close()
	if not model then
		return
	end
	RunService:UnbindFromRenderStep(BIND_NAME)
	ContextActionService:UnbindAction(ACTION_NAME)
	model:Destroy()
	model = nil
	dragging = nil
	stick = Vector2.zero
	flipOnArrival = false
	onPress = nil
	onTap = nil
	focus.Enabled = false
	grab.Visible = false
end

function PhotoInspect.open(id: string, options: Options): GuiObject
	PhotoInspect.close()
	local current = template:Clone()
	local card = current.PrimaryPart
	local front = PhotoPaper.make(id, card.Front)
	local back = PhotoPaper.make(id, card.Back)
	PhotoPaper.printOnly(front, false)
	PhotoPaper.printOnly(back, true)
	model = current
	turned = FRONT
	target = nil
	spin = Vector2.zero
	zoom = 1
	shownZoom = 1
	openedAt = os.clock()
	flipOnArrival = options.writing == true
	onPress = options.onPress
	onTap = options.onTap
	local camera = Workspace.CurrentCamera
	local _, tall = viewSize(camera)
	startAt = options.from or camera.CFrame * CFrame.new(0, -tall, -Config.Distance) * FRONT
	focus.FarIntensity = 0
	focus.Enabled = true
	grab.Visible = true
	current.Parent = camera
	for _, box in options.back do
		PhotoBack.add(back.Back, box)
	end
	ContextActionService:BindActionAtPriority(
		ACTION_NAME,
		onAction,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.UserInputType.MouseWheel,
		Enum.KeyCode.Thumbstick2
	)
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Last.Value, step)
	return back.Back
end

grab.InputBegan:Connect(function(input)
	local mouse = input.UserInputType == Enum.UserInputType.MouseButton1
	if model and not dragging and (mouse or input.UserInputType == Enum.UserInputType.Touch) then
		if onPress and onPress(input) then
			spin = Vector2.zero
			return
		end
		dragging = input
		lastPoint = Vector2.new(input.Position.X, input.Position.Y)
		lastMoveAt = os.clock()
		downAt = lastMoveAt
		travelled = 0
		flipOnArrival = false
		spin = Vector2.zero
		target = nil
	end
end)

UserInputService.InputChanged:Connect(function(input)
	local held = dragging
	if not held or pinchedFrom then
		return
	end
	local mouse = held.UserInputType == Enum.UserInputType.MouseButton1
	if input ~= held and not (mouse and input.UserInputType == Enum.UserInputType.MouseMovement) then
		return
	end
	local now = os.clock()
	local point = Vector2.new(input.Position.X, input.Position.Y)
	travelled += (point - lastPoint).Magnitude
	local by = (point - lastPoint) * Config.DragSpeed
	lastPoint = point
	rotate(by)
	local speed = by / math.max(now - lastMoveAt, 1 / 240)
	spin = spin:Lerp(speed, 0.4)
	if spin.Magnitude > Config.MostSpin then
		spin = spin.Unit * Config.MostSpin
	end
	lastMoveAt = now
end)

UserInputService.InputEnded:Connect(function(input)
	if input == dragging then
		dragging = nil
		if os.clock() - lastMoveAt > Config.StillSeconds then
			spin = Vector2.zero
		end
		if onTap and not pinchedFrom and travelled < Config.TapPixels and os.clock() - downAt < Config.TapSeconds then
			spin = Vector2.zero
			onTap(PhotoInspect.backPoint(lastPoint))
		end
	end
end)

UserInputService.TouchPinch:Connect(function(_, scale, _, state)
	if not model or state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		pinchedFrom = nil
		return
	end
	pinchedFrom = pinchedFrom or zoom
	setZoom(pinchedFrom * scale)
end)

return PhotoInspect
