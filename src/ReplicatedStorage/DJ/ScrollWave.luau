local AssetService = game:GetService("AssetService")

local Waveforms = require(script.Parent:WaitForChild("Waveforms"))

local PIXEL_BYTES = 4
local OPAQUE = 0xFF000000

local ScrollWave = {}
ScrollWave.WindowSeconds = 24
ScrollWave.__index = ScrollWave

local available: boolean? = nil

local function pack(color: Color3): number
	local r, g, b = math.floor(color.R * 255), math.floor(color.G * 255), math.floor(color.B * 255)
	return OPAQUE + b * 0x10000 + g * 0x100 + r
end

function ScrollWave.isAvailable(): boolean
	if available == nil then
		available = pcall(function()
			local image = AssetService:CreateEditableImage({ Size = Vector2.new(2, 2) })
			image:WritePixelsBuffer(Vector2.zero, Vector2.new(2, 2), buffer.create(2 * 2 * PIXEL_BYTES))
		end)
		if not available then
			warn(
				'[DJ] EditableImage API unavailable. Enable "Allow Mesh & Image APIs" '
					.. "in Experience Settings → Security (requires ID verification). Falling back to a basic bar."
			)
		end
	end
	return available :: boolean
end

function ScrollWave.new(label: ImageLabel, width: number, height: number, background: Color3)
	if not ScrollWave.isAvailable() then
		return nil
	end
	local image = AssetService:CreateEditableImage({ Size = Vector2.new(width, height) })
	if not image then
		return nil
	end
	label.ImageContent = Content.fromObject(image)
	local blank = buffer.create(width * height * PIXEL_BYTES)
	local fill = pack(background)
	for pixel = 0, width * height - 1 do
		buffer.writeu32(blank, pixel * PIXEL_BYTES, fill)
	end
	return setmetatable({
		image = image,
		width = width,
		height = height,
		blank = blank,
		pixels = buffer.create(width * height * PIXEL_BYTES),
	}, ScrollWave)
end

local function peakBetween(samples: { [number]: number }, first: number, last: number): number?
	local peak: number? = nil
	for index = first, last do
		local value = samples[index]
		if value then
			peak = math.max(peak or 0, math.abs(value))
		end
	end
	return peak
end

function ScrollWave.draw(self, entry, duration: number, centerTime: number, played: Color3, ahead: Color3)
	local width, height, pixels = self.width, self.height, self.pixels
	local rate = Waveforms.SamplesPerSecond
	local lastSample = math.max(1, math.ceil(duration * rate))
	local playedPixel, aheadPixel = pack(played), pack(ahead)
	buffer.copy(pixels, 0, self.blank)
	for x = 0, width - 1 do
		local left = centerTime + (x / width - 0.5) * ScrollWave.WindowSeconds
		local right = centerTime + ((x + 1) / width - 0.5) * ScrollWave.WindowSeconds
		if right >= 0 and left <= duration then
			local first = math.clamp(math.floor(left * rate) + 1, 1, lastSample)
			local last = math.clamp(math.floor(right * rate) + 1, 1, lastSample)
			local peak = peakBetween(entry.samples, first, last)
			if peak then
				local tall = math.clamp(math.floor(peak * height + 0.5), 1, height)
				local top = math.floor((height - tall) / 2)
				local pixel = if x <= width / 2 then playedPixel else aheadPixel
				for y = top, top + tall - 1 do
					buffer.writeu32(pixels, (y * width + x) * PIXEL_BYTES, pixel)
				end
			end
		end
	end
	self.image:WritePixelsBuffer(Vector2.zero, Vector2.new(width, height), pixels)
end

return ScrollWave
