local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))

local Fetch = Config.Fetch

type Try = {
	image: number,
	url: string,
	count: number,
	nextAt: number,
	checkAt: number,
	refused: boolean,
	loaded: boolean,
}

local PhotoFetch = {}

local tries: { [string]: Try } = {}

local function log(text: string)
	if Config.Upload.Log then
		print(`[Photos] {text}`)
	end
end

local function open(try: Try)
	try.count += 1
	try.url = `rbxassetid://{try.image}{if try.count > 1 then `&try={try.count}` else ""}`
	try.checkAt = os.clock() + Fetch.CheckSeconds
end

function PhotoFetch.start(id: string, image: number, delay: number)
	local try = tries[id]
	if not try or try.image ~= image then
		tries[id] = {
			image = image,
			url = "",
			count = 0,
			nextAt = os.clock() + delay,
			checkAt = 0,
			refused = false,
			loaded = false,
		}
	end
end

function PhotoFetch.url(id: string): string?
	local try = tries[id]
	if not try then
		return nil
	end
	local now = os.clock()
	if try.url == "" then
		if now >= try.nextAt then
			open(try)
		end
	elseif not try.loaded and not try.refused and now >= try.checkAt then
		try.checkAt = now + Fetch.CheckSeconds
		if ContentProvider:GetAssetFetchStatus(try.url) == Enum.AssetFetchStatus.Failure then
			log(`{try.image} isn't ready, try {try.count}`)
			try.url = ""
			try.refused = try.count >= Fetch.MostTries
			try.nextAt = now + math.min(Fetch.FirstGap * Fetch.GapGrowth ^ (try.count - 1), Fetch.MostGap)
		end
	end
	return if try.url ~= "" and not try.refused then try.url else nil
end

function PhotoFetch.noteLoaded(id: string)
	local try = tries[id]
	if not try.loaded then
		try.loaded = true
		log(`{try.image} loaded on try {try.count}`)
	end
end

function PhotoFetch.isRefused(id: string): boolean
	local try = tries[id]
	return try ~= nil and try.refused
end

return PhotoFetch
