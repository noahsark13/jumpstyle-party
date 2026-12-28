return {
	HasOffices = false,
	Backstage = {
		OpenDistance = 8,
		OpenDegrees = 84,
		SwingSeconds = 0.2,
	},
	RedLounge = {
		OpenDistance = 9,
		OpenDegrees = 86,
		SwingSeconds = 0.28,
	},
	Office = {
		OpenDistance = 6,
		OpenDegrees = 84,
		SwingSeconds = 0.2,
	},
	SideOffice = {
		OpenDistance = 4.6,
		OpenDegrees = 84,
		SwingSeconds = 0.2,
	},
	Keys = {
		Vip = { "Vip" },
		Bartender = { "Bartender" },
		Backstage = { "Vip", "Staff", "OfficeGuest" },
		Staff = { "Staff", "OfficeGuest" },
		Office = { "OfficeOwner", "OfficeGuest" },
	},
	StaffRanks = {
		Staff = 25,
		OfficeOwner = 255,
	},
	Offer = {
		Reach = 2,
		LeastHeading = 0.5,
		RearmDistance = 7,
	},
	PassAreas = {
		Tag = "PassArea",
		CheckSeconds = 0.5,
		StandSeconds = 1,
	},
	Cubicle = {
		OpenDegrees = 88,
		SwingSeconds = 0.45,
		ReachSlack = 4,
		OpenText = "Open",
		CloseText = "Close",
	},
}
