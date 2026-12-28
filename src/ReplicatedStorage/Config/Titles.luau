local rgb = Color3.fromRGB

return {
	Order = { "Vip", "Group" },
	ActionGap = 0.2,
	Items = {
		Vip = {
			Name = "VIP",
			Attribute = "Vip",
			Accent = { rgb(255, 205, 104), rgb(168, 34, 62) },
		},
		Group = {
			Name = "Insider",
			Attribute = "GroupMember",
			Accent = { rgb(178, 140, 255), rgb(255, 110, 190) },
		},
	},
	Preview = { Wide = 0.8, Tall = 0.32 },
}
