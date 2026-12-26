local TrackNames = {}

function TrackNames.split(trackName: string): (string, string)
	local short = string.gsub(trackName, "%s*%(feat%.?[^)]*%)", "")
	local artist, title = string.match(short, "^(.-) %- (.+)$")
	if artist and title then
		return title, artist
	end
	return short, ""
end

return TrackNames
