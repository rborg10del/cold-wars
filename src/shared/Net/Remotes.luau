--!strict
--[[
	Remotes (ModuleScript, ReplicatedStorage.Shared.Net.Remotes)

	Single place that owns every RemoteEvent / RemoteFunction / UnreliableRemoteEvent.
	The server creates them on first use inside ReplicatedStorage.Remotes; clients wait
	for them. Never create remotes anywhere else.

	Usage:
		local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
		local ev = Remotes.event(Remotes.Names.StanceChanged)
		local un = Remotes.unreliable(Remotes.Names.LeanUpdate)
		local fn = Remotes.func(Remotes.Names.RequestTeam)

	Add new names to `Names` below so every system shares one list.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local IS_SERVER = RunService:IsServer()
local FOLDER_NAME = "Remotes"

local Remotes = {}

Remotes.Names = {
	-- Movement
	StanceChanged = "StanceChanged", -- client -> server: (stance: string)
	LeanUpdate = "LeanUpdate", -- unreliable client -> server: (lean: number -1..1)
	LookUpdate = "LookUpdate", -- unreliable client -> server: (pitch: number)
	-- Teams / match
	RequestTeam = "RequestTeam", -- RemoteFunction client -> server: (team: string?) -> (ok, team)
	MatchState = "MatchState", -- server -> client: (state table)
	Notify = "Notify", -- server -> client: (kind, payload)
}

local function getFolder(): Folder
	if IS_SERVER then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = FOLDER_NAME
			folder.Parent = ReplicatedStorage
		end
		return folder :: Folder
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

local function get(name: string, className: string): Instance
	local folder = getFolder()
	local existing = folder:FindFirstChild(name)
	if existing then
		assert(existing.ClassName == className, `[Remotes] '{name}' exists as {existing.ClassName}, wanted {className}`)
		return existing
	end
	if IS_SERVER then
		local remote = Instance.new(className)
		remote.Name = name
		remote.Parent = folder
		return remote
	end
	local remote = folder:WaitForChild(name, 30)
	assert(remote, `[Remotes] timed out waiting for remote '{name}'`)
	return remote
end

function Remotes.event(name: string): RemoteEvent
	return get(name, "RemoteEvent") :: RemoteEvent
end

function Remotes.unreliable(name: string): UnreliableRemoteEvent
	return get(name, "UnreliableRemoteEvent") :: UnreliableRemoteEvent
end

function Remotes.func(name: string): RemoteFunction
	return get(name, "RemoteFunction") :: RemoteFunction
end

return Remotes
