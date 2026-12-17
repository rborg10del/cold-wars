--[[
	Main (LocalScript, StarterPlayer.StarterPlayerScripts.Client.Main)

	Client bootstrap. Loads every ModuleScript whose name ends in "Controller"
	anywhere under StarterPlayerScripts.Client (Controllers/, Weapons/, ...) via
	the shared Loader, then runs Init and Start on each. Do not add game logic here.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Loader = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"):WaitForChild("Loader"))

Loader.load({ script.Parent }, { "Controller" })

print("[ColdWars] client started")
