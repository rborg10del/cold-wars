--!strict
--[[
	ProvingGrounds (ModuleScript, ServerScriptService.Server.Maps.ProvingGrounds)
	Not auto-loaded. Movement test course built from code. `buildCourse` is reused by the
	VesselHub lobby (the course inside a blood vessel).

	Contents (walk from the Immune spawn toward the Pathogen spawn):
	- Mantle wall row: ledges 2–8 studs high, labelled with their height.
	- Vault rail row: thin 2.5 / 3.5 / 4 stud obstacles.
	- Slide ramp: a long downhill slope to test slope-boosted slides.
	- Crawl tunnels: 3.2 studs high (prone only), 5.2 studs high (crouch).
	- Cover walls at varied heights for lean testing.
]]

local MapKit = require(script.Parent.MapKit)

local ProvingGrounds = {}

ProvingGrounds.Name = "Proving Grounds"

local FLOOR = Color3.fromRGB(46, 52, 64)
local TRIM = Color3.fromRGB(90, 110, 140)
local IMMUNE = Color3.fromRGB(70, 180, 255)
local PATHOGEN = Color3.fromRGB(120, 220, 60)

local function label(part: BasePart, text: string)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back -- +Z face, toward the Immune spawn
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.BackgroundTransparency = 1
	textLabel.TextScaled = true
	textLabel.Font = Enum.Font.GothamBold
	textLabel.TextColor3 = Color3.new(1, 1, 1)
	textLabel.Text = text
	textLabel.Parent = gui
	gui.Parent = part
end

-- Two-sided floating tutorial sign (no collision, bullets pass through).
local function sign(parent: Instance, position: Vector3, width: number, text: string)
	local panel = MapKit.block(
		parent,
		"Sign",
		Vector3.new(width, 3.2, 0.3),
		CFrame.new(position),
		Color3.fromRGB(14, 18, 26),
		Enum.Material.SmoothPlastic
	)
	panel.CanCollide = false
	panel.CanQuery = false
	panel.CastShadow = false
	panel.Transparency = 0.15
	for _, face in { Enum.NormalId.Back, Enum.NormalId.Front } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 30
		gui.LightInfluence = 0
		local textLabel = Instance.new("TextLabel")
		textLabel.Size = UDim2.fromScale(1, 1)
		textLabel.BackgroundTransparency = 1
		textLabel.TextScaled = true
		textLabel.Font = Enum.Font.GothamBold
		textLabel.TextColor3 = Color3.fromRGB(235, 242, 250)
		textLabel.Text = text
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0.04, 0)
		padding.PaddingRight = UDim.new(0.04, 0)
		padding.PaddingTop = UDim.new(0.12, 0)
		padding.PaddingBottom = UDim.new(0.12, 0)
		padding.Parent = textLabel
		textLabel.Parent = gui
		gui.Parent = panel
	end
end

-- The training course (spawn pads, stations, signs, resupply) on a 400 × 400 floor at y = 0.
-- Shared by this map and the VesselHub lobby, which wraps it in a blood vessel.
function ProvingGrounds.buildCourse(parent: Instance): { [string]: { CFrame } }
	local spawns: { [string]: { CFrame } } = { Immune = {}, Pathogen = {} }

	-- Spawn pads: Immune at +Z facing -Z, Pathogen at -Z facing +Z.
	MapKit.block(parent, "ImmunePad", Vector3.new(60, 0.4, 20), CFrame.new(0, 0.2, 170), IMMUNE, Enum.Material.Neon)
	MapKit.block(
		parent,
		"PathogenPad",
		Vector3.new(60, 0.4, 20),
		CFrame.new(0, 0.2, -170),
		PATHOGEN,
		Enum.Material.Neon
	)
	for i = -2, 2 do
		table.insert(spawns.Immune, CFrame.lookAt(Vector3.new(i * 10, 1, 170), Vector3.new(i * 10, 1, 0)))
		table.insert(spawns.Pathogen, CFrame.lookAt(Vector3.new(i * 10, 1, -170), Vector3.new(i * 10, 1, 0)))
	end

	-- Mantle walls: heights 2..8, west side.
	for i, height in { 2, 3, 4, 5, 6, 7, 8 } do
		local x = -150 + (i - 1) * 12
		local _, wall = MapKit.rounded(
			parent,
			`Mantle{height}`,
			Vector3.new(8, height, 10),
			CFrame.new(x, height / 2, 100),
			TRIM:Lerp(IMMUNE, i / 10),
			nil,
			0.6
		)
		label(wall, `{height}`)
	end

	-- Vault rails: thin obstacles.
	for i, height in { 2.5, 3.5, 4 } do
		MapKit.rounded(
			parent,
			`Vault{height}`,
			Vector3.new(10, height, 1.5),
			CFrame.new(-150 + (i - 1) * 16, height / 2, 60),
			TRIM,
			nil,
			0.6
		)
	end

	-- Slide ramp: elevated deck with a long downhill slope toward -Z.
	MapKit.rounded(parent, "RampDeck", Vector3.new(24, 16, 24), CFrame.new(100, 8, 110), TRIM, nil, 1)
	MapKit.ramp(parent, "SlideRamp", Vector3.new(100, 0, 18), Vector3.new(100, 16, 98), 24, TRIM:Lerp(FLOOR, 0.5))
	-- Stairs up to the deck.
	for step = 1, 8 do
		MapKit.rounded(
			parent,
			"Stair",
			Vector3.new(6, step * 2, 3),
			CFrame.new(115, step, 123 - step * 3 + 3),
			TRIM,
			nil,
			0.5
		)
	end

	-- Crawl tunnels.
	-- Heights match MovementConfig.HipOffset: prone body ≈ 2.5 tall, crouched ≈ 4.8, standing ≈ 5.6.
	MapKit.rounded(parent, "ProneTunnelRoof", Vector3.new(14, 2, 30), CFrame.new(60, 3.2 + 1, 0), TRIM, nil, 0.8)
	for _, x in { 52.5, 67.5 } do
		MapKit.rounded(parent, "ProneTunnelWall", Vector3.new(1, 5.2, 30), CFrame.new(x, 2.6, 0), TRIM, nil, 0.45)
	end
	MapKit.rounded(parent, "CrouchTunnelRoof", Vector3.new(14, 2, 30), CFrame.new(95, 5.2 + 1, 0), TRIM, nil, 0.8)
	for _, x in { 87.5, 102.5 } do
		MapKit.rounded(parent, "CrouchTunnelWall", Vector3.new(1, 7.2, 30), CFrame.new(x, 3.6, 0), TRIM, nil, 0.45)
	end

	-- Lean / cover walls in the middle lane.
	for i = -3, 3 do
		local height = if i % 2 == 0 then 4.5 else 10
		MapKit.rounded(
			parent,
			"Cover",
			Vector3.new(8, height, 2),
			CFrame.new(i * 22, height / 2, -40 + (i % 3) * 18),
			TRIM,
			nil,
			0.8
		)
	end

	-- Climb tower: a vine on its +Z face, ledge on top to mantle onto.
	MapKit.rounded(parent, "ClimbTower", Vector3.new(16, 24, 16), CFrame.new(-120, 12, -80), TRIM, nil, 1.2)
	MapKit.climbVine(parent, Vector3.new(-120, 0, -72), 24, Vector3.zAxis, 4, Color3.fromRGB(120, 170, 90))

	-- Tutorial signs at each station.
	sign(parent, Vector3.new(0, 9, 150), 34, "COLD WARS · M team & map vote · P settings · Tab scores")
	sign(parent, Vector3.new(0, 9, -150), 34, "COLD WARS · M team & map vote · P settings · Tab scores")
	sign(parent, Vector3.new(-114, 12.5, 100), 26, "SPACE at a ledge to MANTLE (walls 2–7)")
	sign(parent, Vector3.new(-126, 9, 60), 26, "SPRINT (Shift) + SPACE to VAULT rails")
	sign(parent, Vector3.new(100, 20.5, 110), 22, "SPRINT + C to SLIDE · downhill speeds you up")
	sign(parent, Vector3.new(60, 8.5, 0), 14, "Z · PRONE")
	sign(parent, Vector3.new(95, 10, 0), 14, "C · CROUCH")
	sign(parent, Vector3.new(0, 12, -10), 24, "Q / E to LEAN around cover")
	sign(parent, Vector3.new(-120, 28, -62), 26, "Walk into a VINE to CLIMB · SPACE jumps off · C lets go")
	sign(parent, Vector3.new(-50, 8, -110), 24, "SPRINT + Z to DIVE")

	MapKit.resupply(parent, Vector3.new(40, 0, 160), "Immune")
	MapKit.resupply(parent, Vector3.new(40, 0, -160), "Pathogen")
	return spawns
end

function ProvingGrounds.build(parent: Instance)
	MapKit.block(parent, "Floor", Vector3.new(400, 4, 400), CFrame.new(0, -2, 0), FLOOR, Enum.Material.Concrete)

	-- Perimeter walls
	for _, cf in { CFrame.new(0, 20, 200), CFrame.new(0, 20, -200) } do
		MapKit.block(parent, "Wall", Vector3.new(400, 40, 2), cf, TRIM)
	end
	for _, cf in { CFrame.new(200, 20, 0), CFrame.new(-200, 20, 0) } do
		MapKit.block(parent, "Wall", Vector3.new(2, 40, 400), cf, TRIM)
	end

	return {
		Spawns = ProvingGrounds.buildCourse(parent),
		Objectives = {},
	}
end

return ProvingGrounds
