--[[
	Main (Script, ServerScriptService.Server.Main)

	Server bootstrap. Creates all remotes (Shared/Net/Remotes), then loads every ModuleScript whose name ends in "Service"
	anywhere under ServerScriptService.Server (Services/, Combat/, ...) via the
	shared Loader, then runs Init and Start on each. Do not add game logic here.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Loader = require(ReplicatedStorage.Shared.Util.Loader)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)

-- Every remote exists before any client asks for it.
Remotes.createAll()

Loader.load({ script.Parent }, { "Service" })

print("[ColdWars] server started")
