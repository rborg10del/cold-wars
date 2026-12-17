--!strict
--!native
--[[
	TerrainKit (ModuleScript, ServerScriptService.Server.Maps.TerrainKit)
	Not auto-loaded. Sculpts smooth Terrain from signed-distance shapes (D20).

	Convention: a field returns the signed distance in studs to the tissue surface,
	POSITIVE in air and NEGATIVE inside solid tissue. Occupancy of a 4-stud voxel is
	clamp(0.5 - d / 4), which gives Roblox's smooth terrain its rounded surface.

	Usage:
		local sculpt = TerrainKit.new(function(x, y, z) return d, material end)
		sculpt:add(TerrainKit.capsule(a, b, r0, r1), Enum.Material.Ground, 6)   -- smooth union, k = 6
		sculpt:carve(TerrainKit.capsule(a, b, 8))                                  -- tunnel
		sculpt:paint(TerrainKit.sphere(c, 20), Enum.Material.Limestone)           -- recolour surface only
		local stats = sculpt:write(workspace.Terrain, lo, hi, { Shell = 16 })

	Shapes are { sdf = (x, y, z) -> number, lo: Vector3, hi: Vector3 }; lo/hi bound where the
	shape is solid, so each 64-stud chunk only evaluates the shapes that touch it.

	Performance: chunks that are entirely air, or deeper inside tissue than `Shell`, are
	skipped (deep tissue is left hollow: nobody can see or reach it). The writer yields
	every ~25 ms so a stage load never stalls the server.
]]

local TerrainKit = {}
TerrainKit.__index = TerrainKit

export type Sdf = (x: number, y: number, z: number) -> number
export type Shape = { sdf: Sdf, lo: Vector3, hi: Vector3 }
export type Base = (x: number, y: number, z: number) -> (number, Enum.Material)
type Op = { kind: string, sdf: Sdf, lo: Vector3, hi: Vector3, material: Enum.Material?, k: number }

local VOXEL = 4
local CHUNK = 16 -- voxels per chunk side (64 studs)
local SUB = 4 -- voxels per block side inside a chunk (16 studs)
local AIR = Enum.Material.Air

local sqrt, max, min, abs, clamp = math.sqrt, math.max, math.min, math.abs, math.clamp

export type Sculpt = typeof(setmetatable({} :: { base: Base, ops: { Op } }, TerrainKit))

function TerrainKit.new(base: Base): Sculpt
	return setmetatable({ base = base, ops = {} }, TerrainKit)
end

-- Smooth union of solid `shape` (blend radius k studs; 0 = hard union).
function TerrainKit.add(self: Sculpt, shape: Shape, material: Enum.Material, k: number?)
	table.insert(
		self.ops,
		{ kind = "add", sdf = shape.sdf, lo = shape.lo, hi = shape.hi, material = material, k = k or 0 }
	)
end

-- Carve air out of the tissue (tunnels, bowls, gaps).
function TerrainKit.carve(self: Sculpt, shape: Shape, k: number?)
	table.insert(self.ops, { kind = "carve", sdf = shape.sdf, lo = shape.lo, hi = shape.hi, k = k or 0 })
end

-- Recolour tissue inside `shape` without changing the surface.
function TerrainKit.paint(self: Sculpt, shape: Shape, material: Enum.Material)
	table.insert(
		self.ops,
		{ kind = "paint", sdf = shape.sdf, lo = shape.lo, hi = shape.hi, material = material, k = 0 }
	)
end

-- Signed distance and material at a point (all ops; for spawns/probes, not the bulk writer).
function TerrainKit.sample(self: Sculpt, x: number, y: number, z: number): (number, Enum.Material)
	return TerrainKit._eval(self.base, self.ops, x, y, z)
end

-- Height of the tissue surface under (x, z), searched downward from `top`. Used to put
-- spawns, objectives and props exactly on the generated floor.
function TerrainKit.groundY(self: Sculpt, x: number, z: number, top: number, bottom: number?): number
	local y = top
	local floor = bottom or -200
	local d = self:sample(x, y, z)
	while y > floor do
		local step = max(abs(d), 0.5)
		if d <= 0 then
			break
		end
		y -= min(step, 8)
		d = self:sample(x, y, z)
	end
	-- Refine with bisection between y (solid) and y + 8 (air).
	local lo, hi = y, y + 8
	for _ = 1, 12 do
		local mid = (lo + hi) / 2
		if self:sample(x, mid, z) > 0 then
			hi = mid
		else
			lo = mid
		end
	end
	return hi
end

function TerrainKit._eval(base: Base, ops: { Op }, x: number, y: number, z: number): (number, Enum.Material)
	local d, mat = base(x, y, z)
	for _, op in ops do
		local v = op.sdf(x, y, z)
		local kind = op.kind
		if kind == "add" then
			local k = op.k
			if k > 0 then
				local h = clamp(0.5 + 0.5 * (d - v) / k, 0, 1)
				if v < d then
					mat = op.material :: Enum.Material
				end
				d = d + (v - d) * h - k * h * (1 - h)
			elseif v < d then
				d = v
				mat = op.material :: Enum.Material
			end
		elseif kind == "carve" then
			local k = op.k
			if k > 0 then
				local h = clamp(0.5 - 0.5 * (d + v) / k, 0, 1)
				d = d + (-v - d) * h + k * h * (1 - h)
			elseif -v > d then
				d = -v
			end
		elseif v < 0 then -- paint
			mat = op.material :: Enum.Material
		end
	end
	return d, mat
end

local function overlaps(op: Op, lo: Vector3, hi: Vector3, pad: number): boolean
	return op.lo.X - pad <= hi.X
		and op.hi.X + pad >= lo.X
		and op.lo.Y - pad <= hi.Y
		and op.hi.Y + pad >= lo.Y
		and op.lo.Z - pad <= hi.Z
		and op.hi.Z + pad >= lo.Z
end

export type WriteOptions = {
	Shell: number?, -- tissue deeper than this (studs) is left hollow
	Margin: number?, -- extra distance before a chunk counts as uniform (noise allowance)
	BlockMargin: number?, -- same for the 16-stud blocks inside a chunk
	YieldBudget: number?, -- seconds of work between yields
}

-- Writes the sculpture into `terrain` between lo and hi (studs). Returns stats.
function TerrainKit.write(self: Sculpt, terrain: Terrain, lo: Vector3, hi: Vector3, options: WriteOptions?)
	local opts: WriteOptions = options or {}
	local shell = opts.Shell or 16
	local margin = opts.Margin or 24
	local budget = opts.YieldBudget or 0.025
	local span = CHUNK * VOXEL
	local halfDiagonal = span * 0.5 * sqrt(3)
	local subReach = SUB * VOXEL * 0.5 * sqrt(3) + (opts.BlockMargin or 6)

	local x0 = math.floor(lo.X / VOXEL) * VOXEL
	local y0 = math.floor(lo.Y / VOXEL) * VOXEL
	local z0 = math.floor(lo.Z / VOXEL) * VOXEL
	local stats = { Chunks = 0, Written = 0, Skipped = 0, Blocks = 0, Voxels = 0, Seconds = 0 }
	local started = os.clock()
	local sliceStart = started

	local base = self.base
	for cx = x0, hi.X, span do
		for cy = y0, hi.Y, span do
			for cz = z0, hi.Z, span do
				stats.Chunks += 1
				local cmin = Vector3.new(cx, cy, cz)
				local cmax = cmin + Vector3.one * span
				local ops: { Op } = {}
				for _, op in self.ops do
					if overlaps(op, cmin, cmax, margin + 8) then
						table.insert(ops, op)
					end
				end
				local centre = (cmin + cmax) * 0.5
				local dc = TerrainKit._eval(base, ops, centre.X, centre.Y, centre.Z)
				if dc > halfDiagonal + margin or dc < -(halfDiagonal + shell + margin) then
					stats.Skipped += 1
					continue
				end

				-- Allocate the chunk arrays as air.
				local materials: { { { Enum.Material } } } = table.create(CHUNK)
				local occupancies: { { { number } } } = table.create(CHUNK)
				for i = 1, CHUNK do
					local mx, ox = table.create(CHUNK), table.create(CHUNK)
					for j = 1, CHUNK do
						mx[j] = table.create(CHUNK, AIR)
						ox[j] = table.create(CHUNK, 0)
					end
					materials[i] = mx
					occupancies[i] = ox
				end
				local any = false
				-- Second level: 4x4x4-voxel blocks. Uniform blocks are filled without per-voxel work,
				-- so only blocks the surface passes through pay for the full field.
				for bi = 0, CHUNK - SUB, SUB do
					for bj = 0, CHUNK - SUB, SUB do
						for bk = 0, CHUNK - SUB, SUB do
							local bx = cx + (bi + SUB / 2) * VOXEL
							local by = cy + (bj + SUB / 2) * VOXEL
							local bz = cz + (bk + SUB / 2) * VOXEL
							local db, matb = TerrainKit._eval(base, ops, bx, by, bz)
							if db > subReach or db < -(subReach + shell) then
								continue -- all air, or deep hollow tissue
							end
							stats.Blocks += 1
							if db < -subReach then
								-- Solid all the way through (the hollow core's inner face is never
								-- seen, so it stays blocky): one material, full occupancy.
								any = true
								for i = bi + 1, bi + SUB do
									local mx, ox = materials[i], occupancies[i]
									for j = bj + 1, bj + SUB do
										local my, oy = mx[j], ox[j]
										for k = bk + 1, bk + SUB do
											my[k] = matb
											oy[k] = 1
										end
									end
								end
								continue
							end
							stats.Voxels += SUB * SUB * SUB
							for i = bi + 1, bi + SUB do
								local px = cx + (i - 0.5) * VOXEL
								local mx, ox = materials[i], occupancies[i]
								for j = bj + 1, bj + SUB do
									local py = cy + (j - 0.5) * VOXEL
									local my, oy = mx[j], ox[j]
									for k = bk + 1, bk + SUB do
										local pz = cz + (k - 0.5) * VOXEL
										local d, mat = TerrainKit._eval(base, ops, px, py, pz)
										local occ
										if d < -shell then
											-- Hollow core: fade out so the inner face is never a hard wall.
											occ = clamp(0.5 + (d + shell) / VOXEL, 0, 1)
										else
											occ = clamp(0.5 - d / VOXEL, 0, 1)
										end
										if occ > 0.02 then
											my[k] = mat
											oy[k] = occ
											any = true
										end
									end
								end
							end
						end
					end
				end
				if any then
					terrain:WriteVoxels(Region3.new(cmin, cmax), VOXEL, materials, occupancies)
					stats.Written += 1
				else
					stats.Skipped += 1
				end
				if os.clock() - sliceStart > budget then
					task.wait()
					sliceStart = os.clock()
				end
			end
		end
	end
	stats.Seconds = os.clock() - started
	return stats
end

-- ── Shapes ──────────────────────────────────────────────────────────────────

function TerrainKit.sphere(c: Vector3, r: number): Shape
	local x0, y0, z0 = c.X, c.Y, c.Z
	return {
		sdf = function(x, y, z)
			local dx, dy, dz = x - x0, y - y0, z - z0
			return sqrt(dx * dx + dy * dy + dz * dz) - r
		end,
		lo = c - Vector3.one * r,
		hi = c + Vector3.one * r,
	}
end

-- Axis-aligned ellipsoid (approximate distance, fine for terrain).
function TerrainKit.ellipsoid(c: Vector3, radii: Vector3): Shape
	local x0, y0, z0 = c.X, c.Y, c.Z
	local rx, ry, rz = radii.X, radii.Y, radii.Z
	local m = min(rx, ry, rz)
	return {
		sdf = function(x, y, z)
			local dx, dy, dz = (x - x0) / rx, (y - y0) / ry, (z - z0) / rz
			return (sqrt(dx * dx + dy * dy + dz * dz) - 1) * m
		end,
		lo = c - radii,
		hi = c + radii,
	}
end

-- Capsule from a to b, radius tapering from ra to rb.
function TerrainKit.capsule(a: Vector3, b: Vector3, ra: number, rb: number?): Shape
	local r1 = rb or ra
	local ax, ay, az = a.X, a.Y, a.Z
	local bx, by, bz = b.X - ax, b.Y - ay, b.Z - az
	local len2 = max(bx * bx + by * by + bz * bz, 1e-6)
	local r = max(ra, r1)
	return {
		sdf = function(x, y, z)
			local px, py, pz = x - ax, y - ay, z - az
			local h = clamp((px * bx + py * by + pz * bz) / len2, 0, 1)
			local dx, dy, dz = px - bx * h, py - by * h, pz - bz * h
			return sqrt(dx * dx + dy * dy + dz * dz) - (ra + (r1 - ra) * h)
		end,
		lo = a:Min(b) - Vector3.one * r,
		hi = a:Max(b) + Vector3.one * r,
	}
end

-- Rounded box, optionally turned `yaw` radians about Y.
function TerrainKit.box(c: Vector3, half: Vector3, round: number?, yaw: number?): Shape
	local x0, y0, z0 = c.X, c.Y, c.Z
	local rr = round or 0
	local hx, hy, hz = half.X - rr, half.Y - rr, half.Z - rr
	local cs, sn = math.cos(yaw or 0), math.sin(yaw or 0)
	local reach = half.Magnitude
	return {
		sdf = function(x, y, z)
			local lx, ly, lz = x - x0, y - y0, z - z0
			lx, lz = lx * cs - lz * sn, lx * sn + lz * cs
			local qx, qy, qz = abs(lx) - hx, abs(ly) - hy, abs(lz) - hz
			local ox, oy, oz = max(qx, 0), max(qy, 0), max(qz, 0)
			return sqrt(ox * ox + oy * oy + oz * oz) + min(max(qx, qy, qz), 0) - rr
		end,
		lo = c - Vector3.one * reach,
		hi = c + Vector3.one * reach,
	}
end

-- Rectangular slab (x0..x1, z0..z1) whose top follows `top(x, z)` and bottom is `bottom`.
-- Good for ledges, plateaus and ramps (keep slopes under ~40° so the distance stays honest).
-- `round` softens the vertical edges.
function TerrainKit.slab(
	x0: number,
	x1: number,
	z0: number,
	z1: number,
	top: (number, number) -> number,
	bottom: number,
	maxTop: number,
	round: number?
): Shape
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local rr = round or 0
	local hx, hz = (x1 - x0) / 2 - rr, (z1 - z0) / 2 - rr
	return {
		sdf = function(x, y, z)
			local qx, qz = abs(x - cx) - hx, abs(z - cz) - hz
			local ox, oz = max(qx, 0), max(qz, 0)
			local side = sqrt(ox * ox + oz * oz) + min(max(qx, qz), 0) - rr
			return max(side, y - top(x, z), bottom - y)
		end,
		lo = Vector3.new(x0, bottom, z0),
		hi = Vector3.new(x1, maxTop, z1),
	}
end

-- Adds organic noise to a shape's surface (amp studs, freq cycles/stud).
function TerrainKit.noisy(shape: Shape, amp: number, freq: number, seed: number?): Shape
	local s = seed or 0
	local inner = shape.sdf
	local noise = math.noise
	return {
		sdf = function(x, y, z)
			return inner(x, y, z) + noise(x * freq + s, y * freq, z * freq) * amp
		end,
		lo = shape.lo - Vector3.one * amp,
		hi = shape.hi + Vector3.one * amp,
	}
end

-- Smoothstep from 0 (at a) to 1 (at b); works for a > b too.
function TerrainKit.smoothstep(a: number, b: number, x: number): number
	local t = clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

return TerrainKit
