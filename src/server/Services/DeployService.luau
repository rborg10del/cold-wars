--!strict
--[[
	DeployService (ModuleScript, ServerScriptService.Server.Services.DeployService)

	"Join the fight whenever you want" (Risto, first playtest). Players live in the
	persistent lobby (MapService, workspace.Lobby) until they step on a JOIN pad at the lobby
	map's `DeployArea`:
	  JOIN IMMUNE / JOIN THE FIGHT (keep your side) / JOIN PATHOGEN.
	Stepping on one sets the Player attribute "Deployed" = true (and the side, through
	TeamService:RequestTeam when present, else the old switch rules). During a match that
	drops them straight onto the stage; in the lobby phase it marks them ready for the next
	match. ReturnToLobby (C->S remote, key L on the client) sets Deployed = false and respawns
	them in the lobby. MatchService clears Deployed whenever the lobby phase starts.
	Tunables: GameConfig.Deploy.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local TeamConfig = require(Shared.Config.TeamConfig)
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)

local DeployService = { Priority = 61 }

local C = GameConfig.Deploy

type Pad = { side: string?, center: Vector3, label: TextLabel }

local pads: { Pad } = {}
local folder: Folder? = nil
local onPad: { [Player]: number } = {} -- index of the pad the player is standing on
local lastAction: { [Player]: number } = {}
local match: Folder

local PADS = {
	{ side = "Immune", text = "JOIN IMMUNE", color = Color3.fromRGB(70, 180, 255) },
	{ side = nil, text = "JOIN THE FIGHT", color = Color3.fromRGB(255, 236, 200) },
	{ side = "Pathogen", text = "JOIN PATHOGEN", color = Color3.fromRGB(120, 220, 60) },
}

local function part(parent: Instance, props: { [string]: any }): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function billboard(adornee: BasePart, text: string): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(16, 5)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 10, 0)
	gui.MaxDistance = 260
	gui.LightInfluence = 0
	gui.Adornee = adornee
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.TextScaled = true
	label.Text = text
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 40
	limit.Parent = label
	label.Parent = gui
	gui.Parent = adornee
	return label
end

local function build()
	if folder then
		return
	end
	local mapService = Loader.get("MapService")
	local lobby = mapService:GetLobby()
	if not lobby or typeof(lobby.DeployArea) ~= "CFrame" then
		return
	end
	local area: CFrame = lobby.DeployArea
	local newFolder = Instance.new("Folder")
	newFolder.Name = "DeployArea"
	newFolder.Parent = workspace:FindFirstChild("Lobby") or workspace
	folder = newFolder
	for i, spec in PADS do
		local center = area:PointToWorldSpace(Vector3.new((i - 2) * C.Spacing, 0, 0))
		local disc = part(newFolder, {
			Name = "DeployPad",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1, C.PadDiameter, C.PadDiameter),
			CFrame = CFrame.new(center + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = spec.color:Lerp(Color3.new(0, 0, 0), 0.55),
			Material = Enum.Material.SmoothPlastic,
		})
		part(newFolder, {
			Name = "DeployRing",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.6, C.PadDiameter + 2, C.PadDiameter + 2),
			CFrame = CFrame.new(center + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = spec.color,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
		})
		part(newFolder, {
			Name = "DeployBeam",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(60, C.PadDiameter - 2, C.PadDiameter - 2),
			CFrame = CFrame.new(center + Vector3.new(0, 31, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = spec.color,
			Material = Enum.Material.Neon,
			Transparency = 0.85,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		table.insert(pads, { side = spec.side, center = center, label = billboard(disc, spec.text) })
	end
end

local function refreshLabels()
	local inLobbyPhase = match:GetAttribute("Phase") == "Lobby"
	for i, pad in pads do
		local count = 0
		for _, player in Players:GetPlayers() do
			if
				player:GetAttribute("Deployed") == true and (pad.side == nil or player:GetAttribute("Team") == pad.side)
			then
				count += 1
			end
		end
		local verb = if inLobbyPhase then "ready" else "fighting"
		pad.label.Text = `{PADS[i].text}\n{count} {verb}`
	end
end

local function chooseSide(player: Player, side: string?)
	if not side then
		return
	end
	local teamService = Loader.get("TeamService") :: any
	if teamService.ForcedTeam then
		return -- Survival etc.: the mode decides
	end
	if player:GetAttribute("Team") == side then
		return
	end
	if type(teamService.RequestTeam) == "function" then
		teamService:RequestTeam(player, side)
	elseif teamService.AllowTeamSwitch or player:GetAttribute("Deployed") ~= true then
		teamService:SetTeam(player, side)
	end
end

local function deploy(player: Player, side: string?)
	local now = os.clock()
	if now - (lastAction[player] or 0) < C.Cooldown then
		return
	end
	lastAction[player] = now
	local characterService = Loader.get("CharacterService")
	local wasIn = characterService:IsInMatch(player)
	player:SetAttribute("Deployed", true)
	local before = player:GetAttribute("Team")
	chooseSide(player, side)
	if not TeamConfig.isFaction(player:GetAttribute("Team")) then
		return
	end
	-- A side change respawns through TeamService.TeamChanged; otherwise spawn now if a
	-- match is running and the player wasn't in it yet.
	if player:GetAttribute("Team") == before and not wasIn and characterService:IsInMatch(player) then
		task.spawn(characterService.Spawn, characterService, player)
	end
	refreshLabels()
end

local function returnToLobby(player: Player)
	local now = os.clock()
	if now - (lastAction[player] or 0) < C.Cooldown or player:GetAttribute("Deployed") ~= true then
		return
	end
	lastAction[player] = now
	local characterService = Loader.get("CharacterService")
	local wasIn = characterService:IsInMatch(player)
	player:SetAttribute("Deployed", false)
	if wasIn then
		task.spawn(characterService.Spawn, characterService, player)
	end
	refreshLabels()
end

local function poll()
	if #pads == 0 then
		build()
		if #pads == 0 then
			return
		end
	end
	local r = C.PadDiameter / 2
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Deployed") == nil then
			player:SetAttribute("Deployed", false)
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local standing = 0
		if root then
			local p = root.Position
			for i, pad in pads do
				local d = p - pad.center
				if Vector3.new(d.X, 0, d.Z).Magnitude <= r and d.Y > -2 and d.Y < 10 then
					standing = i
					break
				end
			end
		end
		if standing ~= 0 and onPad[player] ~= standing then
			deploy(player, pads[standing].side)
		end
		onPad[player] = standing
	end
	refreshLabels()
end

function DeployService:Init() end

function DeployService:Start()
	match = ReplicatedStorage:WaitForChild("Match") :: Folder
	Remotes.event(Remotes.Names.ReturnToLobby).OnServerEvent:Connect(returnToLobby)
	Players.PlayerAdded:Connect(function(player)
		player:SetAttribute("Deployed", false)
	end)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Deployed") == nil then
			player:SetAttribute("Deployed", false)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		onPad[player] = nil
		lastAction[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(C.PollInterval)
			local ok, err = pcall(poll)
			if not ok then
				warn(`[DeployService] {err}`)
			end
		end
	end)
end

return DeployService
