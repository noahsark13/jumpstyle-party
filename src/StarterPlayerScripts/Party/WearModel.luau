local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local BeatClock = require(script.Parent.Parent:WaitForChild("Dancing"):WaitForChild("BeatClock"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Wear"))
local Design = require(ReplicatedStorage:WaitForChild("Wear"):WaitForChild("Design"))
local Frames = require(ReplicatedStorage.Wear:WaitForChild("Frames"))

local Fit = Config.Fit
local STANDARD_ROOT_HEIGHT = 2
local BEAD_SLOTS = 4
local CHARM_STEPS = 3
local GAP_BEAD_STEP = 0.5
local BLACK = Color3.new()
local WHITE = Color3.new(1, 1, 1)

export type Fitting = { limb: BasePart?, base: CFrame, scale: Vector3 }
type Glow = { tube: BasePart, colors: { Color3 }, style: string }
export type Worn = { model: Model, glows: { Glow }, inWorld: boolean }

local props = ReplicatedStorage:WaitForChild("WearProps")

local WearModel = {}

local function shade(color: Color3, share: number): Color3
	return BLACK:Lerp(color, share)
end

local function addPart(worn: Worn, fitting: Fitting, name: string, place: CFrame, size: Vector3): BasePart
	local part = props:WaitForChild(name):Clone()
	local offset = fitting.base * place
	part.Size = size
	part.CFrame = if fitting.limb then fitting.limb.CFrame * offset else offset
	if fitting.limb and fitting.limb:IsDescendantOf(Workspace) then
		local weld = Instance.new("Weld")
		weld.Part0 = fitting.limb
		weld.Part1 = part
		weld.C0 = offset
		weld.Parent = part
		part.Anchored = false
	end
	part.Parent = worn.model
	return part
end

local function addShape(worn: Worn, fitting: Fitting, name: string): BasePart
	local template = props:WaitForChild(name)
	local offset = template:GetAttribute("Offset") * fitting.scale
	return addPart(worn, fitting, name, CFrame.new(offset), template.Size * fitting.scale)
end

local function vectorsAt(shape: string, step: number): (Vector3, Vector3, Vector3)
	local rows = Frames[shape]
	local low = math.min(math.floor(step), #rows - 2)
	local first, second = rows[low + 1], rows[low + 2]
	local function read(at: number): Vector3
		local from = Vector3.new(first[at], first[at + 1], first[at + 2])
		return from:Lerp(Vector3.new(second[at], second[at + 1], second[at + 2]), step - low)
	end
	return read(1), read(4).Unit, read(7).Unit
end

local function spotFor(shape: string, step: number, scale: Vector3): (CFrame, Vector3)
	local spot, along, rise = vectorsAt(shape, math.abs(step))
	local side = if step < 0 then -1 else 1
	local position = Vector3.new(spot.X * side, spot.Y, spot.Z) * scale
	local right = Vector3.new(-along.X, -along.Y * side, -along.Z * side) * scale
	local up = Vector3.new(rise.X * side, rise.Y, rise.Z) * scale
	local across = right.Unit
	local upright = (up - across * across:Dot(up)).Unit
	return CFrame.fromMatrix(position, across, upright), Vector3.new(right.Magnitude, up.Magnitude, scale.Z)
end

local cells: { [string]: Vector2 } = {}
for index, letter in Design.letters(Config.Sheet.Order) do
	local side = Config.Sheet.Side
	cells[letter] = Vector2.new((index - 1) % side, (index - 1) // side) / side
end

local function slotColor(colors: { Color3 }, slot: number): Color3
	if #colors == 3 and slot == BEAD_SLOTS then
		return colors[2]
	end
	return colors[(slot - 1) % #colors + 1]
end

local function addGapBeads(worn: Worn, fitting: Fitting, shape: string, step: number, colors: { Color3 })
	for index, shift in { -GAP_BEAD_STEP, GAP_BEAD_STEP } do
		local place, stretch = spotFor(shape, step + shift, fitting.scale)
		local bead = addPart(worn, fitting, "Bead", place, props:WaitForChild("Bead").Size * stretch)
		bead.Color = slotColor(colors, index)
	end
end

local function addLetters(
	worn: Worn,
	fitting: Fitting,
	shape: string,
	design: Design.Design,
	colors: { Color3 },
	withInk: boolean
): number
	local letters = Design.letters(design.text)
	local cube = Config.Cubes[design.cube]
	local count = #letters
	for index, letter in letters do
		local step = 2 * (index - 1) - (count - 1)
		if letter == " " then
			addGapBeads(worn, fitting, shape, step, colors)
			continue
		end
		local place, stretch = spotFor(shape, step, fitting.scale)
		local block = addPart(worn, fitting, "Cube", place, Vector3.one * Fit.cube * stretch)
		block.Color = if cube.Lit and worn.inWorld then shade(cube.Color, Config.Glow.letterBright) else cube.Color
		block.Material = if cube.Lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
		local ink = block:FindFirstChild("Print") :: Decal
		ink.UVScale = Vector2.one / Config.Sheet.Side
		ink.UVOffset = cells[letter]
		ink.Color3 = cube.Ink
		ink.Transparency = if withInk then 0 else 1
	end
	local charm = Config.Charms[design.charm]
	if not charm.Color then
		return 2 * count
	end
	local reach = count + CHARM_STEPS / 2
	for _, step in if count == 0 then { 0 } else { -reach, reach } do
		local place, stretch = spotFor(shape, step, fitting.scale)
		local name = "Charm" .. design.charm
		addPart(worn, fitting, name, place, props:WaitForChild(name).Size * Fit.charm * stretch).Color = charm.Color
	end
	return if count == 0 then CHARM_STEPS else 2 * (count + CHARM_STEPS)
end

local function addPiece(worn: Worn, fitting: Fitting, shape: string, design: Design.Design, withInk: boolean)
	local colors = Design.colorsOf(design)
	if Config.Kinds[design.kind].Make == "Glow" then
		addShape(worn, fitting, "Clip" .. shape)
		local tube = addShape(worn, fitting, "Tube" .. shape)
		tube.Color = if worn.inWorld then shade(colors[1], Config.Glow.bright) else colors[1]
		if #colors > 1 or design.style ~= "Steady" then
			table.insert(worn.glows, { tube = tube, colors = colors, style = design.style })
		end
		return
	end
	local room = addLetters(worn, fitting, shape, design, colors, withInk)
	for slot = 1, BEAD_SLOTS do
		addShape(worn, fitting, `Beads{shape}_{string.format("%02d", room)}_{slot}`).Color = slotColor(colors, slot)
	end
end

local function heightOf(character: Model): number
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root then root.Size.Y / STANDARD_ROOT_HEIGHT else 1
end

local function wristFit(character: Model, side: string, index: number): Fitting?
	local limb = character:FindFirstChild(side .. "LowerArm") :: BasePart?
	local elbow = limb and limb:FindFirstChild(side .. "ElbowRigAttachment") :: Attachment?
	local wrist = limb and limb:FindFirstChild(side .. "WristRigAttachment") :: Attachment?
	if not limb or not elbow or not wrist then
		return nil
	end
	local along = elbow.Position - wrist.Position
	local up = along.Unit
	local size = limb.Size
	local level = math.sqrt(math.max(0, 1 - up.Y * up.Y))
	local function thickness(extent: number, lean: number): number
		local share = math.abs(lean) / math.abs(up.Y)
		return (extent - share * size.Y) / (math.sqrt(1 - lean * lean) - share * level)
	end
	local thick = math.min(size.X, size.Z)
	if math.abs(up.Y) > 0.6 then
		thick =
			math.clamp((thickness(size.X, up.X) + thickness(size.Z, up.Z)) / 2, thick * 0.4, math.max(size.X, size.Z))
	end
	local scale = math.max(Fit.smallestWrist * heightOf(character), thick)
	local right = (Vector3.xAxis - up * up.X).Unit
	local distance = Fit.wristAt * along.Magnitude - (index - 1) * Fit.wristGap * scale
	local tilt = Fit.tilts[index]
	local base = CFrame.fromMatrix(elbow.Position - up * distance, right, up)
	return {
		limb = limb,
		base = base * CFrame.Angles(math.rad(tilt.X), 0, math.rad(tilt.Y)),
		scale = Vector3.one * scale,
	}
end

local function neckFit(character: Model): Fitting?
	local torso = character:FindFirstChild("UpperTorso") :: BasePart?
	local shoulder = torso and torso:FindFirstChild("RightShoulderRigAttachment") :: Attachment?
	if not torso or not shoulder then
		return nil
	end
	local height = heightOf(character)
	local top = torso.Size.Y / 2
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local breadth = shoulder.Position.X / (if root then root.Size.X / 2 else 1)
	local sloped = (top - shoulder.Position.Y - Fit.slope * height) * Fit.slopeDrop
	local narrow = (Fit.broadShoulder - breadth) * Fit.narrowDrop * height
	local drop = math.max(0, sloped, narrow)
	return {
		limb = torso,
		base = CFrame.new(0, top - drop, 0),
		scale = Vector3.new(torso.Size.X / Fit.torso.X, height, torso.Size.Z / Fit.torso.Z),
	}
end

local function empty(inWorld: boolean): Worn
	local model = Instance.new("Model")
	model.Name = "Wearing"
	return { model = model, glows = {}, inWorld = inWorld }
end

function WearModel.dress(character: Model, designs: { Design.Design }, withInk: boolean): Worn
	local worn = empty(character:IsDescendantOf(Workspace))
	local onWrist = { Left = 0, Right = 0 }
	for _, design in designs do
		local fitting
		if Config.Kinds[design.kind].Place == "Wrist" then
			local index = onWrist[design.at] + 1
			if index <= #Fit.tilts then
				onWrist[design.at] = index
				fitting = wristFit(character, design.at, index)
			end
		else
			fitting = neckFit(character)
		end
		if fitting then
			addPiece(worn, fitting, if onWrist[design.at] then "Wrist" else design.at, design, withInk)
		end
	end
	return worn
end

function WearModel.loose(design: Design.Design): Worn
	local worn = empty(false)
	local shape = if Config.Kinds[design.kind].Place == "Wrist" then "Wrist" else "Middle"
	addPiece(worn, { limb = nil, base = CFrame.identity, scale = Vector3.one }, shape, design, true)
	return worn
end

local function swell(count: number): number
	local Pulse = Config.Pulse
	local phase = (count + Pulse.rise) % 1
	local tail = math.exp(-Pulse.fall)
	if phase < Pulse.rise then
		local share = phase / Pulse.rise
		return tail + (1 - tail) * share * share * (3 - 2 * share)
	end
	return math.exp(-(phase - Pulse.rise) / (1 - Pulse.rise) * Pulse.fall)
end

function WearModel.glow(worn: Worn)
	local now = Workspace:GetServerTimeNow()
	local bpm, beats = BeatClock.read()
	local bright = if worn.inWorld then Config.Glow.bright else 1
	for _, glow in worn.glows do
		local first = glow.colors[1]
		local second = glow.colors[2] or first
		if glow.style == "Pulse" then
			local Pulse = Config.Pulse
			local count = if bpm then beats else now / Pulse.idleSeconds
			local hit = swell(count)
			local blend = 0.5 - 0.5 * math.cos(count / Pulse.colorBeats * 2 * math.pi)
			local color = first:Lerp(second, blend):Lerp(WHITE, hit * Pulse.white)
			local level = Pulse.rest + (Pulse.peak - Pulse.rest) * hit
			glow.tube.Color = shade(color, math.min(1, level * bright))
		else
			local wave = 0.5 - 0.5 * math.cos(now / Config.Glow.fadeSeconds * math.pi)
			local fadeTo = if glow.colors[2] then second else shade(first, Config.Glow.dimmest)
			glow.tube.Color = shade(if glow.style == "Fade" then first:Lerp(fadeTo, wave) else first, bright)
		end
	end
end

return WearModel
