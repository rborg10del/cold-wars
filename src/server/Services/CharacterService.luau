--!strict
--[[
	CharacterService (ModuleScript, ServerScriptService.Server.Services.CharacterService)

	Owns character lifecycle (Players.CharacterAutoLoads is false):
	- Spawns players once they have a team, at MapService's safest team spawn.
	- Respawns after GameConfig.RespawnTime, unless SpawnGate says no.
	- Applies placeholder faction visuals (Characters/CharacterVisuals).
	- Tags joint base C0s for the procedural pose layer (Shared/Movement/CharacterPose).
	- Spawn protection: character attribute "SpawnProtected" = true for
	  GameConfig.SpawnProtectionTime (combat must skip damage while true).

	Character attributes set here (replicated):
		Team: string, Stance: "Stand", Lean: 0, LookPitch: 0, SpawnProtected: boolean

	API:
		CharacterService:Spawn(player)
		CharacterService:RespawnAll()
		CharacterService:EndSpawnProtection(player)   -- call when the player fires
		CharacterService.SpawnGate: ((player) -> boolean)?  -- MatchService sets this
		CharacterService.CharacterSpawned: Signal(player, character)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local MovementConfig = require(Shared.Config.MovementConfig)
local TeamConfig = require(Shared.Config.TeamConfig)
local CharacterPose = require(Shared.Movement.CharacterPose)
local Signal = require(Shared.Util.Signal)
local Loader = require(Shared.Util.Loader)

local CharacterVisuals = require(script.Parent.Parent.Characters.CharacterVisuals)

local CharacterService = {
	Priority = 20,
	CharacterSpawned = Signal.new(),
	SpawnGate = nil :: ((Player) -> boolean)?,
}

local spawning: { [Player]: boolean } = {}
local protectionToken: { [Player]: number } = {}

local function canSpawn(player: Player): boolean
	if player.Parent ~= Players then
		return false
	end
	if not TeamConfig.isFaction(player:GetAttribute("Team")) then
		return false
	end
	-- Players waiting in the lobby can always (re)spawn there.
	if not CharacterService:IsInMatch(player) then
		return true
	end
	local gate = CharacterService.SpawnGate
	if gate then
		return gate(player)
	end
	return true
end

-- True when the player is fighting in the current match (spawns on the stage map);
-- false while they wait in the persistent lobby (Player attribute "Deployed").
function CharacterService:IsInMatch(player: Player): boolean
	local match = ReplicatedStorage:FindFirstChild("Match")
	local phase = match and match:GetAttribute("Phase")
	return phase ~= nil and phase ~= "Lobby" and player:GetAttribute("Deployed") == true
end

function CharacterService:EndSpawnProtection(player: Player)
	protectionToken[player] = (protectionToken[player] or 0) + 1
	local character = player.Character
	if character then
		character:SetAttribute("SpawnProtected", false)
		local highlight = character:FindFirstChild("SpawnProtection")
		if highlight then
			highlight:Destroy()
		end
	end
end

local function startSpawnProtection(player: Player, character: Model, team: string)
	local token = (protectionToken[player] or 0) + 1
	protectionToken[player] = token
	character:SetAttribute("SpawnProtected", true)

	local highlight = Instance.new("Highlight")
	highlight.Name = "SpawnProtection"
	highlight.FillTransparency = 0.75
	highlight.OutlineTransparency = 0.2
	highlight.FillColor = TeamConfig.Teams[team].Accent
	highlight.OutlineColor = TeamConfig.Teams[team].Accent
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = character

	task.delay(GameConfig.SpawnProtectionTime, function()
		if protectionToken[player] == token then
			CharacterService:EndSpawnProtection(player)
		end
	end)
end

local function setupCharacter(player: Player, character: Model, team: string)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	if humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		warn(
			"[ColdWars] Characters must be R15: Home → Game Settings → Avatar → Avatar Type = R15. Poses and faction bodies need it."
		)
	end

	humanoid.UseJumpPower = false
	humanoid.JumpHeight = MovementConfig.JumpHeight
	humanoid.WalkSpeed = MovementConfig.WalkSpeed
	humanoid.BreakJointsOnDeath = false
	humanoid:SetAttribute("BaseHipHeight", humanoid.HipHeight)
	-- Stance changes edit HipHeight; stop Roblox's auto-scaler from recomputing it.
	humanoid.AutomaticScalingEnabled = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff

	character:SetAttribute("Team", team)
	character:SetAttribute("Stance", "Stand")
	character:SetAttribute("Lean", 0)
	character:SetAttribute("LookPitch", 0)

	CharacterPose.tagBase(character)
	local strain = player:GetAttribute(`Strain{team}`)
	CharacterVisuals.apply(character, team, if type(strain) == "string" then strain else nil)

	humanoid.Died:Once(function()
		task.wait(GameConfig.RespawnTime)
		-- Only respawn if this is still the player's current character.
		if player.Character == character then
			CharacterService:Spawn(player)
		end
	end)
end

function CharacterService:Spawn(player: Player)
	if spawning[player] then
		return
	end
	spawning[player] = true

	-- Wait until spawning is allowed (e.g. between stages).
	while not canSpawn(player) do
		task.wait(0.5)
		if player.Parent ~= Players then
			spawning[player] = nil
			return
		end
	end

	local team = player:GetAttribute("Team") :: string
	-- Blank description: default R15 body with no avatar items, so factions stay readable.
	local description = Instance.new("HumanoidDescription")
	local ok, err = pcall(function()
		player:LoadCharacterWithHumanoidDescriptionAsync(description)
	end)
	spawning[player] = nil
	if not ok then
		warn(`[CharacterService] failed to spawn {player.Name}: {err}`)
		return
	end

	local character = player.Character
	if not character then
		return
	end
	setupCharacter(player, character, team)

	local mapService = Loader.get("MapService")
	local spawnCFrame = if self:IsInMatch(player)
		then mapService:GetSpawnCFrame(team)
		else mapService:GetLobbySpawnCFrame(team)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local height = if humanoid then humanoid.HipHeight + 1.5 else 3
	CharacterService:Place(player, spawnCFrame + Vector3.new(0, height + 0.5, 0))

	startSpawnProtection(player, character, team)
	self.CharacterSpawned:Fire(player, character)
end

-- Moves a character safely: streams the destination to the client first (StreamingEnabled:
-- otherwise the client simulates its own body over ground it hasn't received yet and
-- falls out of the world), then pivots and tells the anti-cheat. SpawnSafetyController
-- on the client also holds the body until it can see ground under it.
function CharacterService:Place(player: Player, cframe: CFrame)
	local character = player.Character
	if not character then
		return
	end
	if workspace.StreamingEnabled then
		pcall(function()
			player:RequestStreamAroundAsync(cframe.Position, GameConfig.Rescue.StreamTimeout)
		end)
	end
	if player.Character ~= character or not character.Parent then
		return
	end
	character:PivotTo(cframe)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
	end
	Loader.get("MovementService"):MarkTeleport(player)
	character:SetAttribute("PlacedAt", os.clock())
end

-- Respawns everyone fighting in the match; lobby players keep their body unless they have
-- none (or the match is in its lobby phase, which brings everyone back to the lobby).
function CharacterService:RespawnAll()
	local match = ReplicatedStorage:FindFirstChild("Match")
	local inLobbyPhase = match == nil or match:GetAttribute("Phase") == "Lobby"
	for _, player in Players:GetPlayers() do
		if inLobbyPhase or player:GetAttribute("Deployed") == true or not player.Character then
			task.spawn(self.Spawn, self, player)
		end
	end
end

function CharacterService:Start()
	local TeamService = Loader.get("TeamService")
	TeamService.TeamChanged:Connect(function(player: Player)
		-- New team: (re)spawn with the right body and spawn point.
		self:Spawn(player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		spawning[player] = nil
		protectionToken[player] = nil
	end)

	-- Players who got a team before this service started listening.
	for _, player in Players:GetPlayers() do
		if not player.Character and TeamConfig.isFaction(player:GetAttribute("Team")) then
			task.spawn(self.Spawn, self, player)
		end
	end
end

return CharacterService
