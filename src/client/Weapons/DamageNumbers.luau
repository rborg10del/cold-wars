--!strict
--[[
	DamageNumbers (ModuleScript, StarterPlayerScripts.Client.Weapons.DamageNumbers)
	Helper (not auto-loaded), used by CombatHudController on "hit" feedback.
	Floating damage numbers at the hit point, only when the player setting
	"DamageNumbers" is on (SettingsConfig, off by default). Hits landing near the
	previous number within MergeTime add into it instead of stacking new labels.
	Headshots are gold, kills red. BillboardGuis live in a folder under the camera.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Loader = require(ReplicatedStorage:WaitForChild("Shared").Util.Loader)

local DamageNumbers = {}

local LIFE = 0.8
local MERGE_TIME = 0.35
local MERGE_DISTANCE = 4
local MAX_ACTIVE = 12

type Entry = { gui: BillboardGui, label: TextLabel, anchor: Attachment, total: number, at: number, position: Vector3 }

local active: { Entry } = {}
local settings: any = nil

local function enabled(): boolean
	if not settings then
		local ok, s = pcall(Loader.get, "SettingsController")
		settings = if ok then s else false
	end
	if not settings then
		return false
	end
	local ok, value = pcall(settings.Get, settings, "DamageNumbers")
	return ok and value == true
end

local function holder(): BasePart?
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end
	local part = camera:FindFirstChild("CW_DamageNumbers") :: BasePart?
	if not part then
		local p = Instance.new("Part")
		p.Name = "CW_DamageNumbers"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Transparency = 1
		p.Size = Vector3.one * 0.1
		p.CFrame = CFrame.identity
		p.Parent = camera
		part = p
	end
	return part
end

local function remove(entry: Entry)
	local i = table.find(active, entry)
	if i then
		table.remove(active, i)
	end
	entry.gui:Destroy()
	entry.anchor:Destroy()
end

function DamageNumbers.show(position: Vector3, damage: number, headshot: boolean, killed: boolean)
	if not enabled() or damage <= 0 then
		return
	end
	local color = if killed
		then Color3.fromRGB(255, 80, 80)
		elseif headshot then Color3.fromRGB(255, 210, 80)
		else Color3.new(1, 1, 1)
	local now = os.clock()
	local last = active[#active]
	if last and now - last.at < MERGE_TIME and (last.position - position).Magnitude < MERGE_DISTANCE then
		last.total += damage
		last.at = now
		last.label.Text = tostring(math.floor(last.total + 0.5))
		last.label.TextColor3 = color
		last.label.TextTransparency = 0
		last.label.TextStrokeTransparency = 0.3
		return
	end
	local base = holder()
	if not base then
		return
	end
	if #active >= MAX_ACTIVE then
		remove(active[1])
	end
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position + Vector3.new((math.random() - 0.5) * 1.2, 1, 0)
	anchor.Parent = base
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(90, 34)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 400
	gui.Adornee = anchor
	gui.StudsOffsetWorldSpace = Vector3.zero
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = tostring(math.floor(damage + 0.5))
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.3
	label.Parent = gui
	gui.Parent = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local entry: Entry = { gui = gui, label = label, anchor = anchor, total = damage, at = now, position = position }
	table.insert(active, entry)

	-- rise, then fade once no more hits merge in
	TweenService:Create(gui, TweenInfo.new(LIFE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffsetWorldSpace = Vector3.new(0, 2.5, 0),
	}):Play()
	task.spawn(function()
		while os.clock() - entry.at < LIFE * 0.6 do
			task.wait(0.1)
		end
		if not gui.Parent then
			return
		end
		TweenService:Create(label, TweenInfo.new(LIFE * 0.4), { TextTransparency = 1, TextStrokeTransparency = 1 })
			:Play()
		task.wait(LIFE * 0.4)
		if gui.Parent then
			remove(entry)
		end
	end)
end

return DamageNumbers
