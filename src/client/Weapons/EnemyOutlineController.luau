--!strict
--[[
	EnemyOutlineController (ModuleScript, StarterPlayerScripts.Client.Weapons.EnemyOutlineController)
	Auto-loaded. Accessibility option: when the player setting "EnemyOutline" is on
	(SettingsConfig, off by default), the nearest enemies get a high-contrast yellow
	outline. Occluded depth mode only, so it never shows through walls. Bodies that
	already carry a combat highlight (Opsonized reveal, Mutated/Boosted glow) are
	skipped so the cues don't fight. Roblox renders at most 31 Highlights, so only the
	nearest MaxOutlined enemies within Range are outlined. Updates 4 times a second.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Loader = require(Shared.Util.Loader)
local CombatConfig = require(Shared.Weapons.CombatConfig)
local CombatFx = require(script.Parent.CombatFx)

local EnemyOutlineController = { Priority = 130 }

local cfg = CombatConfig.Feedback.EnemyOutline
local localPlayer = Players.LocalPlayer
local outlines: { [Model]: Highlight } = {}

local function enabled(settings: any): boolean
	if not settings then
		return false
	end
	local ok, value = pcall(settings.Get, settings, "EnemyOutline")
	return ok and value == true
end

local function teamOf(model: Model): string?
	local player = Players:GetPlayerFromCharacter(model)
	local team = if player then player:GetAttribute("Team") else model:GetAttribute("Team")
	return if type(team) == "string" then team else nil
end

local function clearAll()
	for model, h in outlines do
		h:Destroy()
		outlines[model] = nil
	end
end

local function tick(settings: any)
	if not enabled(settings) then
		if next(outlines) then
			clearAll()
		end
		return
	end
	local myTeam = localPlayer:GetAttribute("Team")
	local camera = Workspace.CurrentCamera
	if type(myTeam) ~= "string" or not camera then
		clearAll()
		return
	end
	local eye = camera.CFrame.Position

	-- bodies already highlighted by other combat cues
	local taken: { [Instance]: boolean } = {}
	for _, child in CombatFx.folder:GetChildren() do
		if child:IsA("Highlight") and child.Adornee and child.Name ~= "EnemyOutline" then
			taken[child.Adornee] = true
		end
	end

	local candidates: { { model: Model, distance: number } } = {}
	local function consider(model: Model)
		if model == localPlayer.Character or taken[model] then
			return
		end
		local team = teamOf(model)
		if not team or team == myTeam or team == "Dummy" then
			return
		end
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not humanoid or humanoid.Health <= 0 or not root then
			return
		end
		local distance = (root.Position - eye).Magnitude
		if distance <= cfg.Range then
			table.insert(candidates, { model = model, distance = distance })
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			consider(player.Character)
		end
	end
	local npcs = Workspace:FindFirstChild("CombatNPCs")
	if npcs then
		for _, npc in npcs:GetChildren() do
			if npc:IsA("Model") then
				consider(npc)
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a.distance < b.distance
	end)

	local keep: { [Model]: boolean } = {}
	for i = 1, math.min(#candidates, cfg.MaxOutlined) do
		local model = candidates[i].model
		keep[model] = true
		if not outlines[model] then
			local h = Instance.new("Highlight")
			h.Name = "EnemyOutline"
			h.FillTransparency = 1
			h.OutlineColor = cfg.Color
			h.OutlineTransparency = 0
			h.DepthMode = Enum.HighlightDepthMode.Occluded
			h.Adornee = model
			h.Parent = CombatFx.folder
			outlines[model] = h
		end
	end
	for model, h in outlines do
		if not keep[model] then
			h:Destroy()
			outlines[model] = nil
		end
	end
end

function EnemyOutlineController:Start()
	local ok, settings = pcall(Loader.get, "SettingsController")
	local s = if ok then settings else nil
	task.spawn(function()
		while true do
			tick(s)
			task.wait(0.25)
		end
	end)
end

return EnemyOutlineController
