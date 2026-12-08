--!strict

return {
	Name = "setpower",
	Description = "Sets a player's battery percentage. Defaults to yourself.",
	Group = "Studio",
	Args = {
		{ Type = "integer", Name = "percent", Description = "Battery percentage from 0 to 100." },
		{ Type = "player", Name = "target", Description = "Player whose battery to set.", Optional = true },
	},
}
