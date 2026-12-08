--!strict

return {
	Name = "cash",
	Description = "Adds Ingame Cash to a player. Defaults to yourself.",
	Group = "Studio",
	Args = {
		{ Type = "integer", Name = "amount", Description = "Cash to add, from 1 to 1,000,000." },
		{ Type = "player", Name = "target", Description = "Player to receive Cash.", Optional = true },
	},
}
