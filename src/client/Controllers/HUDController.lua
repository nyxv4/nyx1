-- NIGHTMARK — HUDController.
-- Builds the entire in-game HUD in code: crosshair, health, ammo, chips,
-- bounty/marked status, killfeed, hitmarkers, damage direction, match state,
-- notifications, end-of-match panel, and mobile touch controls.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Nightmark.Config.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Nightmark.Config.WeaponConfig)
local Remotes = require(ReplicatedStorage.Nightmark.Modules.Remotes)
local Utils = require(ReplicatedStorage.Nightmark.Modules.Utils)
local FPSController = require(script.Parent.FPSController)
local WeaponController = require(script.Parent.WeaponController)

local HUDController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ===== Palette =====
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
gui.Name = "NightmarkHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = playerGui

-- ===== Widget helpers =====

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

local function corner(parent, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 4)
	c.Parent = parent
	return c
end

local function stroke(parent, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or C.cyan
	s.Thickness = thickness or 1
	s.Transparency = 0.4
	s.Parent = parent
	return s
end

-- ===== Crosshair =====

local crosshair = frame({
	Name = "Crosshair",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(60, 60),
	BackgroundTransparency = 1,
}, gui)

local function chLine(size, pos)
	return frame({
		Size = size,
		Position = pos,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = C.cyan,
		BorderSizePixel = 0,
	}, crosshair)
end
local chGap = 8
local chLines = {
	chLine(UDim2.fromOffset(2, 8), UDim2.new(0.5, 0, 0, -(chGap + 4))),
	chLine(UDim2.fromOffset(2, 8), UDim2.new(0.5, 0, 1, chGap + 4)),
	chLine(UDim2.fromOffset(8, 2), UDim2.new(0, -(chGap + 4), 0.5, 0)),
	chLine(UDim2.fromOffset(8, 2), UDim2.new(1, chGap + 4, 0.5, 0)),
}
frame({ Size = UDim2.fromOffset(3, 3), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5,0.5), BackgroundColor3 = C.cyan, BorderSizePixel = 0 }, crosshair)

-- ===== Top bar: timer + mode =====

local topBar = frame({
	Name = "TopBar",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 14),
	Size = UDim2.fromOffset(340, 44),
	BackgroundColor3 = C.panel,
}, gui)
corner(topBar, 6)
stroke(topBar, C.cyan, 1)

local modeLabel = label({
	Text = "LOADING",
	Size = UDim2.new(1, 0, 0, 18),
	Position = UDim2.fromOffset(0, 4),
	TextSize = 11,
	TextColor3 = C.textDim,
}, topBar)
modeLabel.Font = Enum.Font.Gotham

local timerLabel = label({
	Text = "5:00",
	Size = UDim2.new(1, 0, 0, 22),
	Position = UDim2.fromOffset(0, 20),
	TextSize = 18,
}, topBar)

-- ===== Chips (top-left) =====

local chipsPanel = frame({
	AnchorPoint = Vector2.new(0, 0),
	Position = UDim2.new(0, 16, 0, 16),
	Size = UDim2.fromOffset(160, 40),
	BackgroundColor3 = C.panel,
}, gui)
corner(chipsPanel, 6)
stroke(chipsPanel, C.amber, 1)

label({ Text = "CHIPS", Size = UDim2.new(1, -12, 0, 12), Position = UDim2.fromOffset(10, 4), TextSize = 10, TextColor3 = C.textDim }, chipsPanel)
local chipsLabel = label({ Text = "0", Size = UDim2.new(1, -12, 0, 20), Position = UDim2.fromOffset(10, 16), TextSize = 18, TextColor3 = C.amber }, chipsPanel)

-- ===== Bounty (top-center, below topbar) =====

local bountyPanel = frame({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 66),
	Size = UDim2.fromOffset(200, 52),
	BackgroundColor3 = C.panel,
}, gui)
corner(bountyPanel, 6)
stroke(bountyPanel)

label({ Text = "YOUR BOUNTY", Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 5), TextSize = 9, TextColor3 = C.textDim }, bountyPanel)
local bountyLabel = label({ Text = "100", Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 18), TextSize = 22, TextColor3 = C.cyan }, bountyPanel)
local markedLabel = label({
	Text = "⚠ YOU ARE MARKED ⚠",
	Size = UDim2.new(1, 0, 0, 14),
	Position = UDim2.fromOffset(0, 40),
	TextSize = 10,
	TextColor3 = C.magenta,
	Visible = false,
}, bountyPanel)

-- ===== Killfeed (right side) =====

local killfeed = frame({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -16, 0, 70),
	Size = UDim2.fromOffset(320, 400),
	BackgroundTransparency = 1,
}, gui)
local killfeedLayout = Instance.new("UIListLayout")
killfeedLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
killfeedLayout.Padding = UDim.new(0, 4)
killfeedLayout.Parent = killfeed

local function addKillfeedEntry(killer, victim, weapon, headshot, marked)
	local row = frame({
		Size = UDim2.new(1, 0, 0, 22),
		BackgroundColor3 = C.panel,
		BackgroundTransparency = 0.25,
	}, killfeed)
	corner(row, 4)
	local txt = string.format("%s  ▸  %s   [%s]%s%s",
		killer, victim, weapon,
		headshot and "  HEADSHOT" or "",
		marked and "  ◈MARKED◈" or "")
	label({
		Text = txt,
		Size = UDim2.new(1, -10, 1, 0),
		Position = UDim2.fromOffset(8, 0),
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = marked and C.magenta or (headshot and C.amber or C.text),
	}, row)
	-- fade out
	task.delay(5, function()
		TweenService:Create(row, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		for _, d in ipairs(row:GetDescendants()) do
			if d:IsA("TextLabel") then
				TweenService:Create(d, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
			end
		end
		task.wait(0.5)
		row:Destroy()
	end)
	-- cap entries
	while #killfeed:GetChildren() > 12 do
		local oldest = killfeed:GetChildren()[1]
		if oldest:IsA("Frame") then oldest:Destroy() else break end
	end
end

-- ===== Health + ammo (bottom) =====

local bottomLeft = frame({
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 16, 1, -16),
	Size = UDim2.fromOffset(220, 60),
	BackgroundColor3 = C.panel,
}, gui)
corner(bottomLeft, 6)
stroke(bottomLeft)

local healthBarBg = frame({ Size = UDim2.new(1, -20, 0, 8), Position = UDim2.fromOffset(10, 10), BackgroundColor3 = C.panelLight }, bottomLeft)
corner(healthBarBg, 4)
local healthBar = frame({ Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = C.good }, healthBarBg)
corner(healthBar, 4)
local healthLabel = label({ Text = "100", Size = UDim2.new(0, 40, 0, 16), Position = UDim2.fromOffset(10, 22), TextSize = 14 }, bottomLeft)

local bottomRight = frame({
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -16, 1, -16),
	Size = UDim2.fromOffset(240, 60),
	BackgroundColor3 = C.panel,
	BackgroundTransparency = 0.15,
}, gui)
corner(bottomRight, 6)
stroke(bottomRight)

local ammoLabel = label({
	Text = "30 / 120",
	Size = UDim2.new(1, -16, 0, 30),
	Position = UDim2.fromOffset(12, 8),
	TextSize = 26,
	TextXAlignment = Enum.TextXAlignment.Right,
}, bottomRight)
local weaponLabel = label({
	Text = "K-7 CARBINE",
	Size = UDim2.new(1, -16, 0, 14),
	Position = UDim2.fromOffset(12, 40),
	TextSize = 10,
	TextColor3 = C.textDim,
	TextXAlignment = Enum.TextXAlignment.Right,
}, bottomRight)

-- ===== Hitmarker =====

local hitmarker = frame({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(36, 36),
	BackgroundTransparency = 1,
	Visible = false,
}, gui)
for _, rot in ipairs({45, -45}) do
	local arm = frame({
		Size = UDim2.fromOffset(2, 10),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = C.text,
		Rotation = rot,
		BorderSizePixel = 0,
	}, hitmarker)
	arm.Position = UDim2.new(0.5, math.sin(math.rad(rot)) * 12, 0.5, -math.cos(math.rad(rot)) * 12)
end

local function showHitmarker(killed, headshot)
	hitmarker.Visible = true
	for _, d in ipairs(hitmarker:GetDescendants()) do
		if d:IsA("Frame") then
			d.BackgroundColor3 = killed and C.danger or (headshot and C.amber or C.text)
		end
	end
	task.delay(0.15, function() hitmarker.Visible = false end)
end

-- ===== Damage direction indicator =====

local dmgIndicator = frame({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, -120),
	Size = UDim2.fromOffset(120, 30),
	BackgroundTransparency = 1,
}, gui)
local dmgArc = frame({
	Size = UDim2.fromOffset(120, 8),
	Position = UDim2.fromScale(0.5, 0),
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundColor3 = C.danger,
	BackgroundTransparency = 0.4,
	BorderSizePixel = 0,
}, dmgIndicator)
corner(dmgArc, 4)

local function showDamageDirection(fromPos)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head then return end
	local toAttacker = (fromPos - head.Position)
	local camLook = workspace.CurrentCamera.CFrame.LookVector
	local flatTo = Vector3.new(toAttacker.X, 0, toAttacker.Z)
	local flatLook = Vector3.new(camLook.X, 0, camLook.Z)
	if flatTo.Magnitude < 0.1 or flatLook.Magnitude < 0.1 then return end
	local angle = math.deg(math.atan2(flatTo.X, -flatTo.Z) - math.atan2(flatLook.X, -flatLook.Z))
	dmgIndicator.Rotation = angle
	dmgArc.BackgroundTransparency = 0.2
	task.delay(0.6, function() dmgArc.BackgroundTransparency = 0.7 end)
end

-- ===== Notifications =====

local notifHolder = frame({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -16, 0, 130),
	Size = UDim2.fromOffset(280, 300),
	BackgroundTransparency = 1,
}, gui)
local notifLayout = Instance.new("UIListLayout")
notifLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
notifLayout.Padding = UDim.new(0, 4)
notifLayout.Parent = notifHolder

local function notify(text, kind)
	local colors = {
		info = C.cyan, success = C.good, error = C.danger,
		currency = C.amber, match = C.magenta, marked = C.magenta,
	}
	local col = colors[kind] or C.cyan
	local n = frame({
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundColor3 = C.panel,
	}, notifHolder)
	corner(n, 4)
	stroke(n, col, 1)
	label({
		Text = text,
		Size = UDim2.new(1, -12, 1, 0),
		Position = UDim2.fromOffset(8, 0),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = col,
	}, n)
	task.delay(4, function()
		TweenService:Create(n, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
		task.wait(0.4)
		n:Destroy()
	end)
end

-- ===== Match end panel =====

local endPanel = frame({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(360, 300),
	BackgroundColor3 = C.bg,
	Visible = false,
}, gui)
corner(endPanel, 8)
stroke(endPanel, C.magenta, 2)

local endTitle = label({
	Text = "MATCH OVER",
	Size = UDim2.new(1, 0, 0, 36),
	Position = UDim2.fromOffset(0, 20),
	TextSize = 26,
	TextColor3 = C.magenta,
}, endPanel)
local endWinner = label({
	Text = "",
	Size = UDim2.new(1, 0, 0, 20),
	Position = UDim2.fromOffset(0, 60),
	TextSize = 14,
	TextColor3 = C.textDim,
}, endPanel)
local endStats = label({
	Text = "",
	Size = UDim2.new(1, -40, 0, 80),
	Position = UDim2.fromOffset(20, 90),
	TextSize = 14,
	TextColor3 = C.text,
	TextYAlignment = Enum.TextYAlignment.Top,
}, endPanel)
local endHint = label({
	Text = "Next match starting soon…",
	Size = UDim2.new(1, 0, 0, 16),
	Position = UDim2.new(0, 0, 1, -30),
	TextSize = 11,
	TextColor3 = C.textDim,
}, endPanel)

-- ===== Mobile controls =====

local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local fireBtn, adsBtn, reloadBtn
if isTouch then
	local function touchBtn(text, pos, size, color)
		local b = Instance.new("TextButton")
		b.Text = text
		b.Font = Enum.Font.GothamBold
		b.TextSize = 14
		b.TextColor3 = C.text
		b.BackgroundColor3 = C.panel
		b.BackgroundTransparency = 0.3
		b.Position = pos
		b.Size = size
		b.Parent = gui
		corner(b, 8)
		stroke(b, color, 1)
		return b
	end
	fireBtn = touchBtn("FIRE", UDim2.new(1, -140, 1, -140), UDim2.fromOffset(110, 110), C.cyan)
	adsBtn = touchBtn("ADS", UDim2.new(1, -140, 1, -270), UDim2.fromOffset(90, 60), C.magenta)
	reloadBtn = touchBtn("RLD", UDim2.new(1, -250, 1, -140), UDim2.fromOffset(90, 60), C.amber)

	fireBtn.InputBegan:Connect(function() WeaponController.TryFire() end)
	-- hold-to-fire for autos on touch
	fireBtn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			task.spawn(function()
				while fireBtn.Parent and input.UserInputState == Enum.UserInputState.Begin do
					WeaponController.TryFire()
					task.wait(0.1)
				end
			end)
		end
	end)
	adsBtn.InputBegan:Connect(function() FPSController.SetAiming(true) end)
	adsBtn.InputEnded:Connect(function() FPSController.SetAiming(false) end)
	reloadBtn.InputBegan:Connect(function() WeaponController.StartReload() end)
end

-- ===== Remote wiring =====

local remotes = Remotes.GetFolder()

local function onMatchState(data)
	if typeof(data) ~= "table" then return end
	modeLabel.Text = (data.modeName or "?") .. "  •  " .. (data.state or "")
	timerLabel.Text = Utils.FormatTime(data.timeLeft or 0)
	-- Hide combat HUD outside of live matches (lobby shows the main menu)
	local inMatch = data.state == "Live" or data.state == "Countdown" or data.state == "Ended"
	crosshair.Visible = inMatch
	bottomRight.Visible = inMatch
	bountyPanel.Visible = inMatch
	topBar.Visible = inMatch
end

local function onKillFeed(data)
	addKillfeedEntry(data.killer, data.victim, data.weapon, data.headshot, data.marked)
end

local function onHitMarker(data)
	showHitmarker(data.killed, data.headshot)
end

local function onDamageDirection(fromPos)
	showDamageDirection(fromPos)
end

local function onNotify(text, kind)
	notify(text, kind)
end

local function onBountyUpdate(data)
	if typeof(data) ~= "table" then return end
	bountyLabel.Text = tostring(data.bounty or 0)
	markedLabel.Visible = data.isMarked == true
	bountyPanel.Stroke.Color = data.isMarked and C.magenta or C.cyan
end

local function onMarkedChanged(name, bounty)
	notify(string.format("%s is now MARKED (%d)", name, bounty), "marked")
end

local function onMatchEnd(data)
	endPanel.Visible = true
	endTitle.Text = data.isWinner and "VICTORY" or "MATCH OVER"
	endTitle.TextColor3 = data.isWinner and C.good or C.magenta
	endWinner.Text = "Winner: " .. (data.winner or "?")
	endStats.Text = string.format(
		"Eliminations: %d\nChips earned: +%d\nXP earned: +%d",
		data.eliminations or 0, data.chips or 0, data.xp or 0
	)
	-- hide after intermission via MatchState Live
end

local function onProfileUpdate(p)
	if typeof(p) == "table" and p.chips then
		chipsLabel.Text = tostring(p.chips)
	end
end

if remotes then
	remotes.MatchState.OnClientEvent:Connect(onMatchState)
	remotes.KillFeed.OnClientEvent:Connect(onKillFeed)
	remotes.HitMarker.OnClientEvent:Connect(onHitMarker)
	remotes.DamageDirection.OnClientEvent:Connect(onDamageDirection)
	remotes.Notify.OnClientEvent:Connect(onNotify)
	remotes.BountyUpdate.OnClientEvent:Connect(onBountyUpdate)
	remotes.MarkedChanged.OnClientEvent:Connect(onMarkedChanged)
	remotes.MatchEnd.OnClientEvent:Connect(onMatchEnd)
	remotes.ProfileUpdate.OnClientEvent:Connect(onProfileUpdate)
end

-- ===== Per-frame HUD updates =====

RunService.RenderStepped:Connect(function()
	-- Health
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		local h = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
		healthBar.Size = UDim2.new(h, 0, 1, 0)
		healthBar.BackgroundColor3 = h > 0.5 and C.good or (h > 0.25 and C.amber or C.danger)
		healthLabel.Text = tostring(math.ceil(hum.Health))
	end

	-- Ammo
	local a = WeaponController.GetAmmo()
	ammoLabel.Text = string.format("%d / %d", a.mag, a.reserve)
	weaponLabel.Text = a.reloading and "RELOADING…" or a.weaponName
	ammoLabel.TextColor3 = a.reloading and C.amber or C.text

	-- Crosshair spread visual: tighten when ADS
	local adsA = FPSController.State.adsAmount
	local gap = 8 - adsA * 4
	chLines[1].Position = UDim2.new(0.5, 0, 0, -(gap + 4))
	chLines[2].Position = UDim2.new(0.5, 0, 1, gap + 4)
	chLines[3].Position = UDim2.new(0, -(gap + 4), 0.5, 0)
	chLines[4].Position = UDim2.new(1, gap + 4, 0.5, 0)
end)

-- Hidden until first MatchState arrives (defaults to lobby/menu view)
crosshair.Visible = false
bottomRight.Visible = false
bountyPanel.Visible = false
topBar.Visible = false

-- Hide end panel when a new match goes live
local function watchMatchState()
	local r = remotes and remotes.MatchState
	if r then
		r.OnClientEvent:Connect(function(data)
			if typeof(data) == "table" and data.state == "Live" then
				endPanel.Visible = false
			end
		end)
	end
end
watchMatchState()

return HUDController
