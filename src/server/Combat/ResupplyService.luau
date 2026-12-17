--!strict
--[[
	ResupplyService (ModuleScript, ServerScriptService.Server.Combat.ResupplyService)
	Auto-loaded. Ammo stations. Any BasePart tagged "AmmoResupply" (CollectionService)
	or carrying attribute AmmoResupply = true becomes a station: a living player within
	CombatConfig.Resupply.Radius gets reserve ammo + grenades refilled, at most once per
	CombatConfig.Resupply.Cooldown seconds. Optional attribute Team = "Immune"/"Pathogen"
	restricts a station to one faction. Maps (foundation thread) only need to tag parts.

	Stations get a small glowing "+" marker so players can find them.

	Ammo drops: every real death (players and bots, not dummies/decoys) leaves a small
	glowing glob. Walking over it adds CombatConfig.Resupply.Drops.ReserveFraction of
	each weapon's max reserve (only taken if something is missing).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)
local CombatConfig = require(Shared.Weapons.CombatConfig)
local CombatUtil = require(script.Parent.CombatUtil)

local ResupplyService = { Priority = 120 }

local TAG = "AmmoResupply"
local stations: { [BasePart]: boolean } = {}
local lastUse: { [Player]: number } = {}
type Drop = { part: BasePart, expires: number }
local drops: { Drop } = {}

local function dropColor(team: any): Color3
	return if team == "Pathogen" then Color3.fromRGB(170, 255, 80) else Color3.fromRGB(140, 210, 255)
end

local function spawnDrop(victim: Model)
	local cfg = CombatConfig.Resupply.Drops
	if not cfg.Enabled or victim:GetAttribute("IsDecoy") or victim:GetAttribute("Team") == "Dummy" then
		return
	end
	local root = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local ground = Workspace:Raycast(root.Position, Vector3.new(0, -12, 0), CombatUtil.worldParams())
	local pos = if ground then ground.Position + Vector3.new(0, 0.6, 0) else root.Position
	local part = Instance.new("Part")
	part.Name = "AmmoDrop"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(1.1, 1.1, 1.1)
	part.Material = Enum.Material.Neon
	part.Color = dropColor(victim:GetAttribute("Team"))
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = CFrame.new(pos)
	local light = Instance.new("PointLight")
	light.Color = part.Color
	light.Range = 6
	light.Brightness = 1.5
	light.Parent = part
	part.Parent = CombatUtil.folder("CombatFx")
	table.insert(drops, { part = part :: BasePart, expires = os.clock() + cfg.Lifetime } :: Drop)
	while #drops > cfg.Max do
		local oldest = table.remove(drops, 1)
		if oldest then
			oldest.part:Destroy()
		end
	end
end

-- Returns true if `player` (alive, at `rootPos`) picked a drop up.
local function tryPickup(player: Player, rootPos: Vector3, now: number, feedback: RemoteEvent)
	local cfg = CombatConfig.Resupply.Drops
	for i = #drops, 1, -1 do
		local drop = drops[i]
		if now >= drop.expires or not drop.part.Parent then
			drop.part:Destroy()
			table.remove(drops, i)
		elseif (drop.part.Position - rootPos).Magnitude <= cfg.PickupRadius then
			if Loader.get("WeaponService"):RefillAmmo(player, cfg.ReserveFraction) then
				drop.part:Destroy()
				table.remove(drops, i)
				feedback:FireClient(player, "ammo_pickup", {})
				return
			end
		end
	end
end

local function decorate(part: BasePart)
	if part:FindFirstChild("ResupplyMarker") then
		return
	end
	local marker = Instance.new("BillboardGui")
	marker.Name = "ResupplyMarker"
	marker.Size = UDim2.fromOffset(40, 40)
	marker.StudsOffset = Vector3.new(0, part.Size.Y / 2 + 2, 0)
	marker.AlwaysOnTop = false
	marker.MaxDistance = 150
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "+"
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = Color3.fromRGB(120, 255, 170)
	label.TextStrokeTransparency = 0.4
	label.Parent = marker
	marker.Parent = part
end

local function add(inst: Instance)
	if inst:IsA("BasePart") then
		stations[inst] = true
		decorate(inst)
	end
end

local function remove(inst: Instance)
	if inst:IsA("BasePart") then
		stations[inst] = nil
	end
end

function ResupplyService:Start()
	for _, inst in CollectionService:GetTagged(TAG) do
		add(inst)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)
	-- attribute-based stations (maps built in code can just set the attribute)
	local function scan(inst: Instance)
		if inst:GetAttribute(TAG) == true and inst:IsA("BasePart") then
			add(inst)
		end
	end
	for _, d in Workspace:GetDescendants() do
		scan(d)
	end
	Workspace.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") then -- maps add thousands of parts; skip everything else cheaply
			task.defer(scan, d)
		end
	end)
	Workspace.DescendantRemoving:Connect(remove)
	Players.PlayerRemoving:Connect(function(p)
		lastUse[p] = nil
	end)

	local damage = Loader.get("DamageService")
	damage.Killed:Connect(function(_victimPlayer, _killer, _weaponId, _assisters, victimModel)
		if victimModel then
			spawnDrop(victimModel)
		end
	end)
	damage.NpcKilled:Connect(function(victim)
		spawnDrop(victim)
	end)

	local feedback = Remotes.event(Remotes.Names.CombatFeedback)
	local cfg = CombatConfig.Resupply
	while true do
		task.wait(0.25)
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if not character or not CombatUtil.isAlive(character) then
				continue
			end
			local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not root then
				continue
			end
			if #drops > 0 then
				tryPickup(player, root.Position, now, feedback)
			end
			if now - (lastUse[player] or -math.huge) < cfg.Cooldown then
				continue
			end
			for station in stations do
				if not station.Parent then
					stations[station] = nil
					continue
				end
				local team = station:GetAttribute("Team")
				if team ~= nil and team ~= player:GetAttribute("Team") then
					continue
				end
				if (station.Position - root.Position).Magnitude <= cfg.Radius + station.Size.Magnitude * 0.5 then
					lastUse[player] = now
					Loader.get("WeaponService"):RefillAmmo(player)
					feedback:FireClient(player, "resupply", { cooldown = cfg.Cooldown })
					break
				end
			end
		end
	end
end

return ResupplyService
