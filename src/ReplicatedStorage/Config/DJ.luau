return {
	AutoDJ = {
		CrossfadeBeats = 16,
		FadeLeadBeats = 16,
		RecentTrackBlockCount = 6,
		FallbackBpm = 128,
		TempoReturnBeats = 32,
	},
	Deck = {
		DefaultVolume = 0.8,
		MaxVolume = 1.25,
		EqRangeDb = 14,
		LoopBeatOptions = { 0.5, 1, 2, 4, 8, 16 },
		HotkeyLoopBeats = 4,
		MaxCrossfadeBeats = 64,
		TempoRange = 0.2,
		NudgeAmount = 0.08,
	},
	MusicZones = {
		FadeDistance = 14,
		DistantCutoffHz = 650,
		DistantVolume = 0.75,
		SmoothingSeconds = 0.35,
	},
	NowPlaying = {
		SwitchMargin = 0.05,
		DrawInterval = 1 / 30,
		RestHeight = 0.14,
		QuietFloor = 0.55,
		TextFadeSeconds = 0.18,
		SmallScreenScale = 0.82,
	},
	Window = {
		MaxWidth = 1400,
		MaxHeight = 900,
	},
	Crates = {
		MaxCratesPerPlayer = 20,
		MaxTracksPerCrate = 200,
		MaxNameLength = 30,
		SaveDelaySeconds = 4,
		RequestSpamGuardSeconds = 0.15,
	},
}
