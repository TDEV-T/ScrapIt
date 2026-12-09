--!strict

local placePairs = {
	{ Lobby = 85058233035590, Ingame = 134226738632937 },
	{ Lobby = 136560705552695, Ingame = 128905652652516 }, -- Dev
}

local lobbyToIngame: { [number]: number? } = {}
local ingameToLobby: { [number]: number? } = {}
for _, places in placePairs do
	lobbyToIngame[places.Lobby] = places.Ingame
	ingameToLobby[places.Ingame] = places.Lobby
end

return {
	LobbyToIngame = lobbyToIngame,
	IngameToLobby = ingameToLobby,
}
