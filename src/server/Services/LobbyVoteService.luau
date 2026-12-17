--!strict
--[[
	LobbyVoteService (ModuleScript, ServerScriptService.Server.Services.LobbyVoteService)

	The physical map vote in the lobby (Risto's first playtest: "the lobby needs an actual
	vote location"). While Match.Phase = "Lobby" and the lobby map is loaded, it builds a
	ring of round vote pads at the lobby map's `VoteArea` (CFrame from the map data, facing
	the players), one per Match.VoteOptions entry. Standing on a pad casts that vote
	(MatchService:CastVote, same validation as the HUD buttons). Each pad shows the map
	name and live vote count; the leading pad glows. Invasion rounds have no vote: a sign
	shows the campaign route instead.

	Depends on MatchService (CastVote), MapService (GetCurrent, GetMapFolder).
	Tunables: GameConfig.LobbyVote.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Loader = require(Shared.Util.Loader)

local LobbyVoteService = { Priority = 60 }

local C = GameConfig.LobbyVote
local PAD_COLOR = Color3.fromRGB(120, 40, 58)
local GLOW = Color3.fromRGB(255, 130, 150)
local LEAD = Color3.fromRGB(255, 220, 120)

type Pad = { id: string, center: Vector3, ring: BasePart, beam: BasePart, label: TextLabel }

local match: Folder
local folder: Folder? = nil
local pads: { Pad } = {}
local lastPad: { [Player]: string } = {}

local function stageTitle(id: string): string
	for _, list in { GameConfig.Stages, GameConfig.ArenaStages } do
		for _, stage in list do
			if stage.Id == id then
				return (string.gsub(stage.Title, "^STAGE %d+ — ", ""))
			end
		end
	end
	return id
end

local function part(parent: Instance, props: { [string]: any }): BasePart
	local p = Instance.new(props.ClassName or "Part") :: BasePart
	p.Anchored = true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		if k ~= "ClassName" then
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end

local function billboard(adornee: BasePart, size: UDim2, offset: Vector3, text: string, textSize: number): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Size = size
	gui.StudsOffsetWorldSpace = offset
	gui.AlwaysOnTop = false
	gui.MaxDistance = C.LabelDistance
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
	limit.MaxTextSize = textSize
	limit.Parent = label
	label.Parent = gui
	gui.Parent = adornee
	return label
end

local function clear()
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(pads)
	table.clear(lastPad)
end

local function refresh()
	local best = 0
	for _, pad in pads do
		best = math.max(best, (match:GetAttribute(`Votes_{pad.id}`) or 0) :: number)
	end
	for _, pad in pads do
		local count = (match:GetAttribute(`Votes_{pad.id}`) or 0) :: number
		local leading = count > 0 and count == best
		pad.label.Text = `{stageTitle(pad.id)}\n{count} vote{if count == 1 then "" else "s"}`
		pad.ring.Color = if leading then LEAD else GLOW
		pad.beam.Color = if leading then LEAD else GLOW
		pad.beam.Transparency = if leading then 0.72 else 0.88
	end
end

local function build()
	clear()
	if match:GetAttribute("Phase") ~= "Lobby" then
		return
	end
	local mapService = Loader.get("MapService")
	local name, data = mapService:GetCurrent()
	if name ~= GameConfig.LobbyMap or not data or typeof(data.VoteArea) ~= "CFrame" then
		return
	end
	local area: CFrame = data.VoteArea
	local newFolder = Instance.new("Folder")
	newFolder.Name = "VoteArea"
	newFolder.Parent = mapService:GetMapFolder()
	folder = newFolder

	-- Header: what is being voted on.
	local header = part(newFolder, {
		Name = "VoteSign",
		Size = Vector3.new(1, 1, 1),
		CFrame = area * CFrame.new(0, C.SignHeight, 10),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
	local nextMode = (match:GetAttribute("NextMode") or "") :: string
	local options = string.split((match:GetAttribute("VoteOptions") or "") :: string, ",")
	if options[1] == "" then
		table.clear(options)
	end
	local route = {}
	for _, stage in GameConfig.Stages do
		table.insert(route, (string.gsub(stage.Title, "^STAGE %d+ — ", "")))
	end
	billboard(
		header,
		UDim2.fromScale(C.SignWidth, C.SignWidth * 0.22),
		Vector3.zero,
		if #options > 0
			then `NEXT: {string.upper(nextMode)}\nSTAND ON A PAD TO VOTE FOR THE MAP`
			else `NEXT: {string.upper(nextMode)}\n{table.concat(route, "  ▸  ")}`,
		48
	)

	-- Pads on an arc that curves toward the players (local −Z).
	local n = #options
	for i, id in options do
		local t = if n == 1 then 0 else (i - 1) / (n - 1) - 0.5
		local angle = t * math.rad(C.ArcDegrees)
		local offset = Vector3.new(math.sin(angle) * C.Radius, 0, math.cos(angle) * C.Radius - C.Radius)
		local center = area:PointToWorldSpace(offset)
		local disc = part(newFolder, {
			Name = "VotePad",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1, C.PadDiameter, C.PadDiameter),
			CFrame = CFrame.new(center + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = PAD_COLOR,
			Material = Enum.Material.SmoothPlastic,
		})
		local ring = part(newFolder, {
			Name = "VoteRing",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.6, C.PadDiameter + 2, C.PadDiameter + 2),
			CFrame = CFrame.new(center + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = GLOW,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
		})
		local beam = part(newFolder, {
			Name = "VoteBeam",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(C.BeamHeight, C.PadDiameter - 1, C.PadDiameter - 1),
			CFrame = CFrame.new(center + Vector3.new(0, C.BeamHeight / 2 + 1, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = GLOW,
			Material = Enum.Material.Neon,
			Transparency = 0.88,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		local label = billboard(disc, UDim2.fromScale(14, 5), Vector3.new(0, 11, 0), stageTitle(id), 40)
		table.insert(pads, { id = id, center = center, ring = ring, beam = beam, label = label })
	end
	refresh()
end

local function poll()
	if #pads == 0 then
		return
	end
	local matchService = Loader.get("MatchService")
	local r = C.PadDiameter / 2
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local p = root.Position
			for _, pad in pads do
				local d = p - pad.center
				if Vector3.new(d.X, 0, d.Z).Magnitude <= r and d.Y > -2 and d.Y < 10 then
					if lastPad[player] ~= pad.id then
						lastPad[player] = pad.id
						matchService:CastVote(player, pad.id)
					end
					break
				end
			end
		end
	end
end

function LobbyVoteService:Init() end

function LobbyVoteService:Start()
	match = ReplicatedStorage:WaitForChild("Match") :: Folder
	local mapService = Loader.get("MapService")
	Players.PlayerRemoving:Connect(function(player)
		lastPad[player] = nil
	end)
	-- One loop: rebuild when the phase / options / map change, refresh counts, check pads.
	task.spawn(function()
		local builtKey = ""
		while true do
			local mapName = mapService:GetCurrent()
			local key = `{match:GetAttribute("Phase")}|{match:GetAttribute("VoteOptions")}|{match:GetAttribute(
				"NextMode"
			)}|{mapName}|{folder ~= nil and folder.Parent ~= nil}`
			if key ~= builtKey then
				build()
				builtKey = `{match:GetAttribute("Phase")}|{match:GetAttribute("VoteOptions")}|{match:GetAttribute(
					"NextMode"
				)}|{mapName}|{folder ~= nil and folder.Parent ~= nil}`
			elseif #pads > 0 then
				refresh()
				poll()
			end
			task.wait(C.PollInterval)
		end
	end)
end

return LobbyVoteService
