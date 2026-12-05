-- NIGHTMARK — MenuController (client).
-- Main menu / lobby UI: PLAY (ready gate), mode selection, player status.
-- Visible while waiting in the lobby; hidden once a match goes live.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Nightmark.Config.GameConfig)
local Remotes = require(ReplicatedStorage.Nightmark.Modules.Remotes)
local SoundController = require(script.Parent.SoundController)
local WeaponController = require(script.Parent.WeaponController)

local MenuController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local C = {
	bg = Color3.fromRGB(10, 13, 24),
	panel = Color3.fromRGB(16, 20, 36),
	panelLight = Color3.fromRGB(24, 30, 52),
	cyan = Color3.fromRGB(34, 211, 238),
	magenta = Color3.fromRGB(255, 46, 136),
	amber = Color3.fromRGB(255, 179, 71),
	text = Color3.fromRGB(226, 232, 240),
	textDim = Color3.fromRGB(148, 163, 184),
	danger = Color3.fromRGB(239, 68, 68),
	good = Color3.fromRGB(74, 222, 128),
}

local gui = Instance.new("ScreenGui")
gui.Name = "NightmarkMenu"
gui.ResetOnSpawn = false
gui.Parent = playerGui

local function frame(props, parent)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for k, v in pairs(props) do f[k] = v end
	f.Parent = parent
	return f
end
local function label(props, parent)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = C.text
	l.TextSize = 14
	for k, v in pairs(props) do l[k] = v end
	l.Parent = parent
	return l
end
local function corner(p, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 4)
	c.Parent = p
	return c
end
local function stroke(p, color, t)
	local s = Instance.new("UIStroke")
	s.Color = color or C.cyan
	s.Thickness = t or 1
	s.Transparency = 0.4
	s.Parent = p
	return s
end
local function button(text, parent)
	local b = Instance.new("TextButton")
	b.Text = text
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextColor3 = C.text
	b.BackgroundColor3 = C.panelLight
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Parent = parent
	corner(b, 4)
	stroke(b, C.cyan, 1)
	return b
end

-- ===== Layout =====
-- Left column: logo + play + status. Right column: mode select + info.

local root = frame({
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = C.bg,
	BackgroundTransparency = 0.15,
}, gui)

-- Logo block
local logo = label({
	Text = "NIGHTMARK",
	Size = UDim2.new(0, 700, 0, 90),
	Position = UDim2.new(0, 60, 0, 60),
	TextSize = 72,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = C.cyan,
}, root)
local logoStroke = Instance.new("UIStroke")
logoStroke.Color = C.magenta
logoStroke.Thickness = 2
logoStroke.Transparency = 0.3
logoStroke.Parent = logo

label({
	Text = "BOUNTY PROTOCOL  //  SEASON 01",
	Size = UDim2.new(0, 700, 0, 20),
	Position = UDim2.new(0, 64, 0, 155),
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = C.textDim,
}, root)

-- Player stats strip
local statsPanel = frame({
	Position = UDim2.new(0, 60, 0, 200),
	Size = UDim2.fromOffset(340, 90),
	BackgroundColor3 = C.panel,
}, root)
corner(statsPanel, 6)
stroke(statsPanel)
local levelLabel = label({ Text = "LEVEL 1", Size = UDim2.new(1, -16, 0, 20), Position = UDim2.fromOffset(12, 8), TextSize = 15, TextColor3 = C.cyan, TextXAlignment = Enum.TextXAlignment.Left }, statsPanel)
local chipsLabel = label({ Text = "", Size = UDim2.new(1, -16, 0, 18), Position = UDim2.fromOffset(12, 32), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.amber }, statsPanel)
local xpLabel = label({ Text = "", Size = UDim2.new(1, -16, 0, 14), Position = UDim2.fromOffset(12, 52), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.textDim }, statsPanel)
local xpBarBg = frame({ Size = UDim2.new(1, -24, 0, 6), Position = UDim2.fromOffset(12, 68), BackgroundColor3 = C.panelLight }, statsPanel)
corner(xpBarBg, 3)
local xpBar = frame({ Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = C.cyan }, xpBarBg)
corner(xpBar, 3)

-- PLAY button
local playBtn = button("READY UP", root)
playBtn.Size = UDim2.fromOffset(340, 64)
playBtn.Position = UDim2.new(0, 60, 0, 320)
playBtn.TextSize = 24
playBtn.TextColor3 = C.text
stroke(playBtn, C.cyan, 2)

local queueLabel = label({
	Text = "",
	Size = UDim2.new(0, 340, 0, 18),
	Position = UDim2.new(0, 60, 0, 396),
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = C.textDim,
}, root)

-- Mode select panel (right side)
local modePanel = frame({
	Position = UDim2.new(0, 460, 0, 200),
	Size = UDim2.fromOffset(360, 300),
	BackgroundColor3 = C.panel,
}, root)
corner(modePanel, 6)
stroke(modePanel)
label({ Text = "SELECT MODE", Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 12), TextSize = 14, TextColor3 = C.cyan }, modePanel)

local modeButtons = {}
local modeOrder = { "FFA", "THREES", "FOURS" }
for i, modeId in ipairs(modeOrder) do
	local def = GameConfig.Modes[modeId]
	local b = button(def.displayName, modePanel)
	b.Size = UDim2.new(1, -24, 0, 52)
	b.Position = UDim2.new(0, 12, 0, 44 + (i - 1) * 60)
	b.TextSize = 15
	label({
		Text = def.teamSize and def.teamSize > 1 and string.format("%dv%d", def.teamSize, def.teamSize) or "EVERYONE VS EVERYONE",
		Size = UDim2.new(1, -24, 0, 14),
		Position = UDim2.new(0, 12, 1, -18),
		TextSize = 10,
		TextColor3 = C.textDim,
	}, b)
	b.MouseButton1Click:Connect(function()
		SoundController.PlayUI()
		local r = Remotes.Get("RequestMode")
		if r then r:FireServer(modeId) end
	end)
	modeButtons[modeId] = b
end

-- ===== State =====

local isReady = false
local lastMatchState = "Lobby"
local profile = nil

local function refreshProfile()
	profile = WeaponController.GetProfile() or profile
	if not profile then return end
	levelLabel.Text = string.format("LEVEL %d", profile.level or 1)
	chipsLabel.Text = string.format("%s %d", GameConfig.CurrencyName, profile.chips or 0)
	local xpInto = (profile.xp or 0) % 1000
	xpLabel.Text = string.format("XP %d / 1000", xpInto)
	xpBar.Size = UDim2.new(math.clamp(xpInto / 1000, 0, 1), 0, 1, 0)
end

playBtn.MouseButton1Click:Connect(function()
	SoundController.PlayUI()
	local r = Remotes.Get("RequestReady")
	if r then r:FireServer() end
	isReady = not isReady
	playBtn.Text = isReady and "WAITING…" or "READY UP"
	playBtn.TextColor3 = isReady and C.good or C.text
end)

-- ===== Remote wiring =====

local remotes = Remotes.GetFolder()
if remotes then
	remotes.MatchState.OnClientEvent:Connect(function(data)
		if typeof(data) ~= "table" then return end
		lastMatchState = data.state or "Lobby"
		local inLobby = lastMatchState == "Lobby"
		root.Visible = inLobby
		if inLobby then
			local pc = data.playerCount or 1
			local rc = data.readyCount or 0
			queueLabel.Text = string.format("%d/%d players ready — match starts when enough are ready", rc, pc)
		end
	end)
	remotes.ProfileUpdate.OnClientEvent:Connect(function(p)
		profile = p
		refreshProfile()
	end)
end

-- Initial state: show menu until first MatchState arrives
root.Visible = true
refreshProfile()

return MenuController
