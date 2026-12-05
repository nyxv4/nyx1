-- NIGHTMARK — LobbyBuilder.
-- Builds the central hub instantly on server start. Players spawn here
-- between matches. Contains real SpawnLocation instances so characters
-- always have a valid spawn point from the moment they join.

local LobbyBuilder = {}

local CYAN = Color3.fromRGB(34, 211, 238)
local MAGENTA = Color3.fromRGB(255, 46, 136)
local AMBER = Color3.fromRGB(255, 179, 71)
local DARK = Color3.fromRGB(13, 16, 30)
local FLOOR = Color3.fromRGB(20, 24, 44)

local LOBBY_POSITION = Vector3.new(0, 500, 0) -- high above the map arena, isolated

local spawnCFrames = {}

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do p[k] = v end
	return p
end

local function neon(size, cf, color, parent)
	local p = part({
		Size = size, CFrame = cf, Color = color,
		Material = Enum.Material.Neon, CanCollide = false,
	})
	p.Parent = parent
	return p
end

local function makeSpawnPad(cf, parent)
	local pad = Instance.new("SpawnLocation")
	pad.Name = "LobbySpawn"
	pad.Anchored = true
	pad.Neutral = true
	pad.Duration = 0
	pad.Size = Vector3.new(8, 1, 8)
	pad.CFrame = cf
	pad.Color = CYAN
	pad.Material = Enum.Material.Neon
	pad.Transparency = 0.35
	pad.CanCollide = false
	pad.TopSurface = Enum.SurfaceType.Smooth
	pad.Parent = parent
	table.insert(spawnCFrames, cf + Vector3.new(0, 4, 0))
	return pad
end

function LobbyBuilder.build()
	if workspace:FindFirstChild("NightmarkLobby") then
		workspace.NightmarkLobby:Destroy()
	end
	spawnCFrames = {}

	local lobby = Instance.new("Folder")
	lobby.Name = "NightmarkLobby"
	local origin = CFrame.new(LOBBY_POSITION)

	-- Main platform
	local deck = part({
		Name = "Deck",
		Size = Vector3.new(120, 2, 120),
		CFrame = origin * CFrame.new(0, -1, 0),
		Color = FLOOR,
		Material = Enum.Material.Slate,
	})
	deck.Parent = lobby

	-- Safety railing (low walls so you can't walk off, visible neon top)
	local railH = 6
	local rails = {
		{ Vector3.new(120, railH, 2), origin * CFrame.new(0, railH / 2, -59) },
		{ Vector3.new(120, railH, 2), origin * CFrame.new(0, railH / 2, 59) },
		{ Vector3.new(2, railH, 120), origin * CFrame.new(-59, railH / 2, 0) },
		{ Vector3.new(2, railH, 120), origin * CFrame.new(59, railH / 2, 0) },
	}
	for _, r in ipairs(rails) do
		local w = part({ Size = r[1], CFrame = r[2], Color = DARK, Material = Enum.Material.Concrete })
		w.Parent = lobby
	end
	-- Neon rail tops
	neon(Vector3.new(120, 0.4, 0.4), origin * CFrame.new(0, railH, -58), CYAN, lobby)
	neon(Vector3.new(120, 0.4, 0.4), origin * CFrame.new(0, railH, 58), MAGENTA, lobby)
	neon(Vector3.new(0.4, 0.4, 120), origin * CFrame.new(-58, railH, 0), CYAN, lobby)
	neon(Vector3.new(0.4, 0.4, 120), origin * CFrame.new(58, railH, 0), AMBER, lobby)

	-- Center monument: stacked neon obelisk with NIGHTMARK text
	local obelisk = part({
		Size = Vector3.new(6, 22, 6),
		CFrame = origin * CFrame.new(0, 11, 0),
		Color = DARK,
		Material = Enum.Material.Metal,
	})
	obelisk.Parent = lobby
	neon(Vector3.new(6.4, 0.6, 6.4), origin * CFrame.new(0, 22.4, 0), CYAN, lobby)
	neon(Vector3.new(0.5, 20, 0.5), origin * CFrame.new(3.2, 11, 0), MAGENTA, lobby)

	local signPart = part({
		Size = Vector3.new(30, 6, 0.5),
		CFrame = origin * CFrame.new(0, 30, 0),
		Color = DARK,
		Material = Enum.Material.Metal,
		CanCollide = false,
	})
	signPart.Parent = lobby
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.Parent = signPart
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Text = "NIGHTMARK"
	tl.Font = Enum.Font.GothamBlack
	tl.TextSize = 60
	tl.TextColor3 = CYAN
	tl.Parent = gui
	local tlStroke = Instance.new("UIStroke")
	tlStroke.Color = MAGENTA
	tlStroke.Thickness = 2
	tlStroke.Parent = tl

	-- Spawn pads: ring around the monument
	local padPositions = {
		Vector3.new(-30, 0, -30), Vector3.new(30, 0, -30),
		Vector3.new(-30, 0, 30), Vector3.new(30, 0, 30),
		Vector3.new(0, 0, -45), Vector3.new(0, 0, 45),
		Vector3.new(-45, 0, 0), Vector3.new(45, 0, 0),
	}
	for _, pos in ipairs(padPositions) do
		makeSpawnPad(origin * CFrame.new(pos), lobby)
	end

	-- Display pedestals (weapon preview flavor — cosmetic for now)
	for i, pos in ipairs({ Vector3.new(-50, 0, -50), Vector3.new(50, 0, -50), Vector3.new(-50, 0, 50), Vector3.new(50, 0, 50) }) do
		local ped = part({
			Size = Vector3.new(4, 4, 4),
			CFrame = origin * CFrame.new(pos) * CFrame.new(0, 2, 0),
			Color = DARK,
			Material = Enum.Material.Metal,
		})
		ped.Parent = lobby
		neon(Vector3.new(4.2, 0.3, 4.2), origin * CFrame.new(pos) * CFrame.new(0, 4.2, 0), i % 2 == 0 and CYAN or MAGENTA, lobby)
	end

	lobby.Parent = workspace
	return lobby
end

function LobbyBuilder.GetSpawnCFrames()
	return spawnCFrames
end

return LobbyBuilder
