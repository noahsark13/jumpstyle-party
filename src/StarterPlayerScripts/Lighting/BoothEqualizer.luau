local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lighting")).Equalizer

local SPECTRUM_MAX_HZ = 24000
local SILENT_AMPLITUDE = 1e-6

local BoothEqualizer = {}

local analyzer: AudioAnalyzer? = nil

local function connectAnalyzer()
	local audioFolder = Workspace:WaitForChild("DJAudio")
	local bus = audioFolder:WaitForChild("DJ_MasterBus")
	local created = Instance.new("AudioAnalyzer")
	created.Name = "BoothAnalyzer"
	created.SpectrumEnabled = true
	created.Parent = audioFolder
	local wire = Instance.new("Wire")
	wire.SourceInstance = bus
	wire.TargetInstance = created
	wire.Parent = created
	analyzer = created
end

local function newBands(count: number)
	local bands = {}
	local ratio = Config.HighHz / Config.LowHz
	for index = 1, count do
		bands[index] = {
			fromHz = Config.LowHz * ratio ^ ((index - 1) / count),
			toHz = Config.LowHz * ratio ^ (index / count),
			reference = Config.QuietDb,
			level = 0,
			cap = 0,
			capHeld = 0,
		}
	end
	return bands
end

function BoothEqualizer.bind(fixture, model: Model)
	local cells = {}
	local columns, rows = 0, 0
	for _, descendant in model:GetDescendants() do
		local column = descendant:GetAttribute("Col")
		local row = descendant:GetAttribute("Row")
		if descendant:IsA("BasePart") and type(column) == "number" and type(row) == "number" then
			table.insert(cells, { part = descendant, column = column, row = row, dark = false })
			columns = math.max(columns, column)
			rows = math.max(rows, row)
		end
	end
	if #cells == 0 then
		return
	end

	local middle = (columns + 1) / 2
	for _, cell in cells do
		cell.band = math.floor(math.abs(cell.column - middle)) + 1
	end
	fixture.cells = cells
	fixture.rows = rows
	fixture.bands = newBands(math.floor(middle))
	fixture.trim = model:FindFirstChild("Trim")
	fixture.sinceDraw = 0

	if not analyzer then
		task.spawn(connectAnalyzer)
	end
end

local function bandDecibels(band, spectrum: { number }): number
	local hzPerBin = SPECTRUM_MAX_HZ / #spectrum
	local first = math.clamp(math.floor(band.fromHz / hzPerBin) + 1, 1, #spectrum)
	local last = math.clamp(math.ceil(band.toHz / hzPerBin), first, #spectrum)
	local loudest = SILENT_AMPLITUDE
	for bin = first, last do
		loudest = math.max(loudest, spectrum[bin])
	end
	return 20 * math.log10(loudest)
end

local function stepBands(fixture, pulse: number, dt: number)
	local spectrum = if analyzer then analyzer:GetSpectrum() else {}
	local heard = #spectrum > 0
	for index, band in fixture.bands do
		local target
		if heard then
			local decibels = bandDecibels(band, spectrum)
			band.reference = math.max(decibels, band.reference - Config.ReferenceFallDbPerSecond * dt, Config.QuietDb)
			target = math.clamp(1 - (band.reference - decibels) / Config.RangeDb, 0, 1)
		else
			target = pulse * (1 - (index - 1) / #fixture.bands * Config.UnheardSlope)
		end
		local seconds = if target > band.level then Config.RiseSeconds else Config.FallSeconds
		band.level += (target - band.level) * (1 - math.exp(-dt / seconds))

		if band.level >= band.cap then
			band.cap = band.level
			band.capHeld = 0
		else
			band.capHeld += dt
			if band.capHeld > Config.CapHoldSeconds then
				band.cap = math.max(band.level, band.cap - Config.CapFallPerSecond * dt)
			end
		end
	end
end

function BoothEqualizer.render(fixture, params, paletteColor: (number, number) -> Color3)
	if not fixture.cells then
		return
	end
	fixture.sinceDraw += params.dt
	if fixture.sinceDraw < Config.DrawInterval then
		return
	end
	local dt = fixture.sinceDraw
	fixture.sinceDraw = 0

	local pulse = (1 - params.beats % 1) ^ 2
	stepBands(fixture, pulse, dt)

	local output = 0
	if not params.outputOff then
		output = if params.strobeActive then math.clamp(params.inten, 0, 1) else math.clamp(params.fade, 0, 1)
	end
	local brightness = output * (Config.SteadyLevel + (Config.BeatLevel - Config.SteadyLevel) * pulse)

	local low, high = {}, {}
	for index in fixture.bands do
		low[index] = paletteColor(params.colorPhase, (index - 1) * Config.ColorStep)
		high[index] = paletteColor(params.colorPhase, (index - 1) * Config.ColorStep + Config.TopColorOffset)
	end

	local rows = fixture.rows
	for _, cell in fixture.cells do
		local band = fixture.bands[cell.band]
		local lit = math.clamp(band.level * rows - (cell.row - 1), 0, 1)
		if math.ceil(band.cap * rows) == cell.row then
			lit = math.max(lit, Config.CapLevel)
		end
		if cell.row == 1 then
			lit = math.max(lit, Config.IdleLevel)
		end
		lit *= brightness
		if lit < Config.DarkBelow then
			if not cell.dark then
				cell.dark = true
				cell.part.Color = Config.OffColor
			end
		else
			cell.dark = false
			local color = low[cell.band]:Lerp(high[cell.band], (cell.row - 1) / (rows - 1))
			cell.part.Color = Config.OffColor:Lerp(color, lit)
		end
	end

	if fixture.trim then
		fixture.trim.Color = Config.OffColor:Lerp(low[1], brightness * Config.TrimLevel)
	end
	if fixture.light then
		fixture.light.Color = low[1]
		fixture.light.Brightness = output * fixture.bands[1].level * Config.GlowBrightness
	end
end

return BoothEqualizer
