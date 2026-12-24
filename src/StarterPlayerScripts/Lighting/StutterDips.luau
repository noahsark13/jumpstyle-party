export type Range = {
	LeastDips: number,
	MostDips: number,
	LeastSpacingSeconds: number,
	MostSpacingSeconds: number,
	SpacingBias: number,
	DeepestLevel: number,
	LightestLevel: number,
	LeastRecoverSeconds: number,
	MostRecoverSeconds: number,
	LastRecoverSeconds: number,
}
export type Dip = { at: number, level: number, recover: number }

local StutterDips = {}

function StutterDips.new(range: Range, random: Random, now: number): { Dip }
	local dips = {}
	local count = random:NextInteger(range.LeastDips, range.MostDips)
	local at = now
	for index = 1, count do
		dips[index] = {
			at = at,
			level = random:NextNumber(range.DeepestLevel, range.LightestLevel),
			recover = if index == count
				then range.LastRecoverSeconds
				else random:NextNumber(range.LeastRecoverSeconds, range.MostRecoverSeconds),
		}
		local spread = range.MostSpacingSeconds - range.LeastSpacingSeconds
		at += range.LeastSpacingSeconds + spread * random:NextNumber() ^ range.SpacingBias
	end
	return dips
end

function StutterDips.level(dips: { Dip }, now: number): number
	local level = 1
	for _, dip in dips do
		if now >= dip.at then
			level = math.min(level, 1 - (1 - dip.level) * math.exp(-(now - dip.at) / dip.recover))
		end
	end
	return level
end

return StutterDips
