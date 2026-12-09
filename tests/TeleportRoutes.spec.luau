local routes = require("../src/ServerScriptService/TeleportRoutes")

assert(routes.LobbyToIngame[136560705552695] == 128905652652516)
assert(routes.IngameToLobby[128905652652516] == 136560705552695)
assert(routes.LobbyToIngame[85058233035590] == 134226738632937)
assert(routes.IngameToLobby[134226738632937] == 85058233035590)
assert(routes.LobbyToIngame[128905652652516] == nil)
assert(routes.IngameToLobby[136560705552695] == nil)
assert(routes.LobbyToIngame[0] == nil and routes.IngameToLobby[0] == nil)

print("Teleport route checks passed")
