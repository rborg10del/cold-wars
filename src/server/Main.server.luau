--[[
	Main (Script, ServerScriptService.Server.Main)

	Server bootstrap. Loads every ModuleScript whose name ends in "Service"
	anywhere under ServerScriptService.Server (Services/, Combat/, ...) via the
	shared Loader, then runs Init and Start on each. Do not add game logic here.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Loader = require(ReplicatedStorage.Shared.Util.Loader)

Loader.load({ script.Parent }, { "Service" })

print("[ColdWars] server started")
