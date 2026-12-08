--!strict

return {
	Name = "junkrain",
	Description = "Drops one piece of junk above a player's position after the warning ring.",
	Group = "Studio",
	Args = {
		{ Type = "player", Name = "target", Description = "Player at the drop location. Defaults to yourself.", Optional = true },
	},
}
