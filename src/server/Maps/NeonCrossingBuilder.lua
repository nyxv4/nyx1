-- NIGHTMARK — Neon Crossing map builder.
-- Procedurally constructs the launch arena: a rain-slick neon city block.
-- Exposes spawn pads under Workspace.NightmarkMap.{TeamA,TeamB,FFA}.

local NeonCrossingBuilder = {}

local CYAN = Color3.fromRGB(34, 211, 238)
local MAGENTA = Color3.fromRGB(255, 46, 136)
local AMBER = Color3.fromRGB(255, 179, 71)
local DARK = Color3.fromRGB(13, 16, 30)
local FLOOR = Color3.fromRGB(22, 26, 46)

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	return p
end

local function neonStrip(size, cf, color, parent)
	local p = part({
		Size = size,
		CFrame = cf,
		Color = color,
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	p.Parent = parent
	return p
end

local function spawnPad(cf, parent)
	local pad = part({
		Name = "SpawnPad",
		Size = Vector3.new(6, 0.5, 6),
		CFrame = cf,
		Color = CYAN,
		Material = Enum.Material.Neon,
		Transparency = 0.4,
		CanCollide = false,
	})
	pad.Parent = parent
	-- invisible spawn location logic: pad position is what MatchService reads
	return pad
end

function NeonCrossingBuilder.build()
	if workspace:FindFirstChild("NightmarkMap") then
		workspace.NightmarkMap:Destroy()
	end

	local map = Instance.new("Folder")
	map.Name = "NightmarkMap"

	local ground = part({
		Name = "Ground",
		Size = Vector3.new(180, 1, 140),
		CFrame = CFrame.new(0, -0.5, 0),
		Color = FLOOR,
		Material = Enum.Material.Slate,
	})
	ground.Parent = map

	-- Perimeter walls
	local wallH = 18
	local walls = {
		{ Vector3.new(180, wallH, 2), CFrame.new(0, wallH / 2, -70) },
		{ Vector3.new(180, wallH, 2), CFrame.new(0, wallH / 2, 70) },
		{ Vector3.new(2, wallH, 140), CFrame.new(-90, wallH / 2, 0) },
		{ Vector3.new(2, wallH, 140), CFrame.new(90, wallH / 2, 0) },
	}
	for _, w in ipairs(walls) do
		local p = part({
			Size = w[1], CFrame = w[2], Color = DARK, Material = Enum.Material.Concrete,
		})
		p.Parent = map
	end

	-- Neon trim along wall tops (cyan north/south, magenta east/west)
	neonStrip(Vector3.new(180, 0.4, 0.4), CFrame.new(0, wallH, -69), CYAN, map)
	neonStrip(Vector3.new(180, 0.4, 0.4), CFrame.new(0, wallH, 69), MAGENTA, map)
	neonStrip(Vector3.new(0.4, 0.4, 140), CFrame.new(-89, wallH, 0), CYAN, map)
	neonStrip(Vector3.new(0.4, 0.4, 140), CFrame.new(89, wallH, 0), AMBER, map)

	-- Central intersection cover: 4 crates in a diamond + center pillar
	local function crate(x, z, sx, sy, sz, color)
		local p = part({
			Size = Vector3.new(sx, sy, sz),
			CFrame = CFrame.new(x, sy / 2, z),
			Color = color or DARK,
			Material = Enum.Material.Metal,
		})
		p.Parent = map
		return p
	end

	crate(0, 0, 8, 8, 8, Color3.fromRGB(30, 34, 56)) -- center block
	crate(-18, -14, 5, 5, 5)
	crate(18, -14, 5, 5, 5)
	crate(-18, 14, 5, 5, 5)
	crate(18, 14, 5, 5, 5)
	crate(-34, 0, 10, 3, 4)
	crate(34, 0, 10, 3, 4)
	crate(0, -30, 12, 3, 4)
	crate(0, 30, 12, 3, 4)

	-- Long lane cover walls
	crate(-50, -35, 3, 7, 16)
	crate(50, 35, 3, 7, 16)
	crate(-50, 35, 3, 7, 16)
	crate(50, -35, 3, 7, 16)

	-- Neon signage pillars (visual landmarks, non-lethal cover)
	local function pillar(x, z, color)
		local p = part({
			Size = Vector3.new(2, 14, 2),
			CFrame = CFrame.new(x, 7, z),
			Color = DARK,
			Material = Enum.Material.Metal,
		})
		p.Parent = map
		neonStrip(Vector3.new(2.2, 0.5, 2.2), CFrame.new(x, 14.2, z), color, map)
		neonStrip(Vector3.new(0.3, 12, 0.3), CFrame.new(x + 1.05, 7, z), color, map)
	end
	pillar(-40, -50, CYAN)
	pillar(40, -50, MAGENTA)
	pillar(-40, 50, MAGENTA)
	pillar(40, 50, CYAN)

	-- Floor neon lane markings (non-collide)
	neonStrip(Vector3.new(160, 0.1, 0.6), CFrame.new(0, 0.06, 0), CYAN, map)
	neonStrip(Vector3.new(0.6, 0.1, 120), CFrame.new(0, 0.06, 0), MAGENTA, map)

	-- ===== Spawn folders =====
	local function makeSpawns(name, positions)
		local f = Instance.new("Folder")
		f.Name = name
		for i, pos in ipairs(positions) do
			spawnPad(CFrame.new(pos), f)
		end
		f.Parent = map
		return f
	end

	-- Team A: south-west corner; Team B: north-east corner
	makeSpawns("TeamA", {
		Vector3.new(-70, 0, 50), Vector3.new(-64, 0, 50), Vector3.new(-58, 0, 50),
		Vector3.new(-70, 0, 56), Vector3.new(-64, 0, 56), Vector3.new(-58, 0, 56),
		Vector3.new(-70, 0, 62), Vector3.new(-64, 0, 62), Vector3.new(-58, 0, 62),
	})
	makeSpawns("TeamB", {
		Vector3.new(70, 0, -50), Vector3.new(64, 0, -50), Vector3.new(58, 0, -50),
		Vector3.new(70, 0, -56), Vector3.new(64, 0, -56), Vector3.new(58, 0, -56),
		Vector3.new(70, 0, -62), Vector3.new(64, 0, -62), Vector3.new(58, 0, -62),
	})

	-- FFA: pads ringing the mid-lane edges
	makeSpawns("FFA", {
		Vector3.new(-80, 0, 0), Vector3.new(80, 0, 0),
		Vector3.new(0, 0, -55), Vector3.new(0, 0, 55),
		Vector3.new(-45, 0, -55), Vector3.new(45, 0, -55),
		Vector3.new(-45, 0, 55), Vector3.new(45, 0, 55),
	})

	map.Parent = workspace
	return map
end

return NeonCrossingBuilder
