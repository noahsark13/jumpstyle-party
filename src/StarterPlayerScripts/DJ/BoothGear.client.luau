local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DJConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ"))

local Config = DJConfig.Gear

local GEAR_TAG = "BoothGear"
local STILL = 1e-4
local FULL_TURN = 2 * math.pi

type Piece = {
	part: BasePart,
	home: CFrame,
	fromPivot: CFrame,
	size: Vector3,
	control: string,
	deck: number,
	value: number,
	lift: number,
	placed: boolean,
}

local stateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_StateSync")

local pieces: { [Instance]: Piece } = {}
local targets: { { [string]: number } } = { {}, {} }
local playing = { false, false }
local tempos = { 1, 1 }
local spin = { 0, 0 }
local spinSpeed = { 0, 0 }
local meters = { 0, 0 }
local analyzers: { AudioAnalyzer } = {}

local function ease(dt: number, seconds: number): number
	return 1 - math.exp(-dt / seconds)
end

local function eqValue(decibels: number, isKilled: boolean, range: number): number
	return if isKilled then -1 else math.clamp(decibels / range, -1, 1)
end

local function armDegrees(deck): number
	if not deck.isPlaying then
		return Config.ArmRestDegrees
	end
	local progress = if deck.duration then math.clamp(deck.timePosition / deck.duration, 0, 1) else 0
	return Config.ArmEndDegrees * progress
end

local function readState(packet)
	local simple = packet.simple
	local master = if simple then 10 ^ (simple.volume / 20) else 1
	local eqRange = if simple then DJConfig.Simple.ToneRangeDb else DJConfig.Deck.EqRangeDb
	for index, deck in { packet.deck1, packet.deck2 } do
		playing[index] = deck.isPlaying
		tempos[index] = deck.tempo
		targets[index] = {
			eqLo = eqValue(deck.eqLo, deck.loKilled, eqRange),
			eqMid = eqValue(deck.eqMid, deck.midKilled, eqRange),
			eqHi = eqValue(deck.eqHi, deck.hiKilled, eqRange),
			filter = deck.filter,
			volume = math.clamp(deck.volume * master / DJConfig.Deck.MaxVolume, 0, 1) - 0.5,
			tempo = math.clamp((deck.tempo - 1) / DJConfig.Deck.TempoRange, -1, 1) / 2,
			cross = packet.xfPos - 0.5,
			arm = armDegrees(deck),
			fxReverb = if packet.deck1.fxReverb or packet.deck2.fxReverb then 1 else -1,
			fxEcho = if packet.deck1.fxEcho or packet.deck2.fxEcho then 1 else -1,
			fxDistortion = if packet.deck1.fxDistortion or packet.deck2.fxDistortion then 1 else -1,
		}
	end
end

local function slide(travel: number): (number) -> CFrame
	return function(value)
		return CFrame.new(0, 0, value * travel)
	end
end

local function turn(value: number): CFrame
	return CFrame.Angles(0, -math.rad(value * Config.KnobTurnDegrees), 0)
end

local poses: { [string]: (number) -> CFrame } = {
	eqLo = turn,
	eqMid = turn,
	eqHi = turn,
	filter = turn,
	fxReverb = turn,
	fxEcho = turn,
	fxDistortion = turn,
	volume = slide(Config.ChannelTravel),
	cross = slide(Config.CrossfaderTravel),
	tempo = slide(Config.TempoTravel),
}

local function place(piece: Piece, pose: CFrame, parts: { BasePart }, frames: { CFrame })
	piece.placed = true
	table.insert(parts, piece.part)
	table.insert(frames, piece.home * pose * piece.fromPivot)
end

local function stepArm(piece: Piece, dt: number, parts, frames)
	local target = targets[piece.deck].arm
	if not target then
		return
	end
	local isAway = not playing[piece.deck] or math.abs(piece.value - target) > Config.ArmLandDegrees
	local lift = if isAway then 1 else 0
	if piece.placed and math.abs(target - piece.value) < STILL and math.abs(lift - piece.lift) < STILL then
		return
	end
	local step = ease(dt, Config.ArmSeconds)
	piece.value += (target - piece.value) * step
	piece.lift += (lift - piece.lift) * step
	local swing = CFrame.Angles(0, math.rad(piece.value), 0)
	place(piece, swing * CFrame.Angles(math.rad(piece.lift * Config.ArmLiftDegrees), 0, 0), parts, frames)
end

local function stepMeter(piece: Piece)
	local lit = math.round(meters[piece.deck] * Config.MeterSteps)
	if piece.placed and lit == piece.value then
		return
	end
	piece.placed = true
	piece.value = lit
	local part, size = piece.part, piece.size
	local covered = size.Z * (1 - lit / Config.MeterSteps)
	part.Transparency = if covered > 0 then 0 else 1
	if covered > 0 then
		part.Size = Vector3.new(size.X, size.Y, covered)
		part.CFrame = piece.home * CFrame.new(0, 0, size.Z - covered / 2)
	end
end

local function stepControl(piece: Piece, dt: number, parts, frames)
	local target = targets[piece.deck][piece.control]
	if not target or (piece.placed and math.abs(target - piece.value) < STILL) then
		return
	end
	piece.value += (target - piece.value) * ease(dt, Config.ControlSeconds)
	place(piece, poses[piece.control](piece.value), parts, frames)
end

local function stepSpin(dt: number)
	for index in spin do
		local target = if playing[index] then tempos[index] else 0
		spinSpeed[index] += (target - spinSpeed[index]) * ease(dt, Config.SpinUpSeconds)
		spin[index] = (spin[index] - math.rad(Config.SpinDegreesPerSecond) * spinSpeed[index] * dt) % FULL_TURN
	end
end

local function stepMeters(dt: number)
	for index, analyzer in analyzers do
		local decibels = 20 * math.log10(math.max(analyzer.RmsLevel, 1e-6))
		local range = Config.MeterCeilingDb - Config.MeterFloorDb
		local target = math.clamp((decibels - Config.MeterFloorDb) / range, 0, 1)
		local seconds = if target > meters[index] then Config.MeterRiseSeconds else Config.MeterFallSeconds
		meters[index] += (target - meters[index]) * ease(dt, seconds)
	end
end

local function step(dt: number)
	local _, first = next(pieces)
	if not first then
		return
	end
	if (Workspace.CurrentCamera.CFrame.Position - first.home.Position).Magnitude > Config.Range then
		return
	end
	stepSpin(dt)
	stepMeters(dt)
	local parts: { BasePart }, frames: { CFrame } = {}, {}
	for _, piece in pieces do
		if piece.control == "spin" then
			if spinSpeed[piece.deck] > STILL then
				place(piece, CFrame.Angles(0, spin[piece.deck], 0), parts, frames)
			end
		elseif piece.control == "arm" then
			stepArm(piece, dt, parts, frames)
		elseif piece.control == "meter" then
			stepMeter(piece)
		else
			stepControl(piece, dt, parts, frames)
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function addPiece(instance: Instance)
	if pieces[instance] or not instance:IsA("BasePart") or not instance:IsDescendantOf(Workspace) then
		return
	end
	pieces[instance] = {
		part = instance,
		home = instance:GetAttribute("Home") :: CFrame,
		fromPivot = instance.PivotOffset:Inverse(),
		size = instance:GetAttribute("FullSize") :: Vector3,
		control = instance:GetAttribute("Control") :: string,
		deck = instance:GetAttribute("Deck") :: number,
		value = 0,
		lift = 0,
		placed = false,
	}
end

local function removePiece(instance: Instance)
	pieces[instance] = nil
end

local function listenToDecks()
	local audioFolder = Workspace:WaitForChild("DJAudio")
	for index in meters do
		local source = audioFolder:WaitForChild("Deck" .. index .. "_Pitch")
		local analyzer = Instance.new("AudioAnalyzer")
		analyzer.Name = "Deck" .. index .. "Meter"
		analyzer.SpectrumEnabled = false
		analyzer.Parent = audioFolder
		local wire = Instance.new("Wire")
		wire.SourceInstance = source
		wire.TargetInstance = analyzer
		wire.Parent = analyzer
		analyzers[index] = analyzer
	end
end

for _, instance in CollectionService:GetTagged(GEAR_TAG) do
	addPiece(instance)
end
CollectionService:GetInstanceAddedSignal(GEAR_TAG):Connect(addPiece)
CollectionService:GetInstanceRemovedSignal(GEAR_TAG):Connect(removePiece)

stateSync.OnClientEvent:Connect(readState)
RunService.PreRender:Connect(step)
listenToDecks()
