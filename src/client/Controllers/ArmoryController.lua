-- NIGHTMARK — ArmoryController (client).
-- Weapon armory/shop UI: browse weapons, view stats, buy with Chips, equip.
-- Toggle with B or the ARMORY button. Data comes from WeaponConfig (shared)
-- and the player profile pushed by the server (ProfileUpdate).

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Nightmark.Config.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Nightmark.Config.WeaponConfig)
local Remotes = require(ReplicatedStorage.Nightmark.Modules.Remotes)
local SoundController = require(script.Parent.SoundController)
local WeaponController = require(script.Parent.WeaponController)

local ArmoryController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ===== Palette (matches HUDController) =====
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

-- ===== GUI =====

local gui = Instance.new("ScreenGui")
gui.Name = "NightmarkArmory"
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

-- ARMORY toggle button (top-right, under notifications area)
local openBtn = button("ARMORY", gui)
openBtn.Size = UDim2.fromOffset(90, 30)
openBtn.Position = UDim2.new(1, -16, 0, 16)
openBtn.TextSize = 11
openBtn.TextColor3 = C.cyan

-- Main panel (hidden)
local panel = frame({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(720, 460),
	BackgroundColor3 = C.bg,
	Visible = false,
}, gui)
corner(panel, 8)
stroke(panel, C.cyan, 2)

label({ Text = "ARMORY", Size = UDim2.new(0, 200, 0, 30), Position = UDim2.fromOffset(20, 12), TextSize = 22, TextColor3 = C.cyan }, panel)
local chipsLabel = label({ Text = "", Size = UDim2.new(0, 200, 0, 20), Position = UDim2.new(1, -220, 0, 18), TextSize = 14, TextColor3 = C.amber, TextXAlignment = Enum.TextXAlignment.Right }, panel)

local closeBtn = button("✕", panel)
closeBtn.Size = UDim2.fromOffset(32, 32)
closeBtn.Position = UDim2.new(1, -44, 0, 12)
closeBtn.TextColor3 = C.danger

-- Tabs
local tabPrimary = button("PRIMARY", panel)
tabPrimary.Size = UDim2.fromOffset(140, 30)
tabPrimary.Position = UDim2.fromOffset(20, 52)
local tabSecondary = button("SECONDARY", panel)
tabSecondary.Size = UDim2.fromOffset(140, 30)
tabSecondary.Position = UDim2.fromOffset(170, 52)

-- Weapon list (left)
local listFrame = frame({
	Position = UDim2.fromOffset(20, 92),
	Size = UDim2.fromOffset(240, 340),
	BackgroundColor3 = C.panel,
}, panel)
corner(listFrame, 6)
stroke(listFrame)
local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 4)
listLayout.Parent = listFrame
local listPad = Instance.new("UIPadding")
listPad.PaddingTop = UDim.new(0, 6)
listPad.PaddingLeft = UDim.new(0, 6)
listPad.PaddingRight = UDim.new(0, 6)
listPad.Parent = listFrame

-- Detail panel (right)
local detail = frame({
	Position = UDim2.fromOffset(280, 92),
	Size = UDim2.fromOffset(420, 340),
	BackgroundColor3 = C.panel,
}, panel)
corner(detail, 6)
stroke(detail)

local detName = label({ Text = "—", Size = UDim2.new(1, -24, 0, 26), Position = UDim2.fromOffset(12, 10), TextSize = 20, TextColor3 = C.cyan }, detail)
local detCat = label({ Text = "", Size = UDim2.new(1, -24, 0, 14), Position = UDim2.fromOffset(12, 38), TextSize = 11, TextColor3 = C.textDim }, detail)

-- Stat bars
local statsHolder = frame({ Position = UDim2.fromOffset(12, 60), Size = UDim2.new(1, -24, 0, 180), BackgroundTransparency = 1 }, detail)
local statDefs = {
	{ key = "damage", label = "DAMAGE", max = 120 },
	{ key = "fireRate", label = "FIRE RATE", max = 900 },
	{ key = "range", label = "RANGE", max = 1200 },
	{ key = "mobility", label = "MOBILITY", max = 1.15 },
	{ key = "reloadTime", label = "RELOAD (lower=better)", max = 4, invert = true },
	{ key = "spreadAds", label = "ACCURACY (lower=better)", max = 5, invert = true },
}
local statBars = {}
for i, sd in ipairs(statDefs) do
	local y = (i - 1) * 30
	label({ Text = sd.label, Size = UDim2.new(0, 150, 0, 12), Position = UDim2.fromOffset(0, y), TextSize = 9, TextColor3 = C.textDim }, statsHolder)
	local bg = frame({ Size = UDim2.new(1, -160, 0, 8), Position = UDim2.new(0, 155, 0, y + 2), BackgroundColor3 = C.panelLight }, statsHolder)
	corner(bg, 4)
	local fill = frame({ Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = C.cyan }, bg)
	corner(fill, 4)
	statBars[sd.key] = { fill = fill, def = sd }
end

local detCost = label({ Text = "", Size = UDim2.new(1, -24, 0, 20), Position = UDim2.fromOffset(12, 250), TextSize = 14, TextColor3 = C.amber }, detail)
local actionBtn = button("", detail)
actionBtn.Size = UDim2.fromOffset(200, 36)
actionBtn.Position = UDim2.new(1, -212, 1, -52)

-- ===== State =====

local profile = nil
local selectedTab = "primary"
local selectedWeapon = nil
local listButtons = {}

local function weaponIdsForTab()
	local ids = {}
	if selectedTab == "primary" then
		for _, id in ipairs(WeaponConfig.PrimarySlots) do table.insert(ids, id) end
	else
		for _, id in ipairs(WeaponConfig.SecondarySlots) do table.insert(ids, id) end
	end
	return ids
end

local function refreshChips()
	local chips = profile and profile.chips or 0
	chipsLabel.Text = string.format("%s %d", GameConfig.CurrencyName, chips)
end

local function refreshList()
	for _, b in ipairs(listButtons) do b:Destroy() end
	table.clear(listButtons)
	for _, id in ipairs(weaponIdsForTab()) do
		local def = WeaponConfig.Get(id)
		if def then
			local owned = profile and profile.ownedWeapons[id]
			local equippedId = selectedTab == "primary" and profile and profile.equippedPrimary or profile and profile.equippedSecondary
			local b = button("", listFrame)
			b.Size = UDim2.new(1, -12, 0, 44)
			local nameL = label({ Text = def.displayName, Size = UDim2.new(1, -70, 0, 18), Position = UDim2.fromOffset(10, 5), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, b)
			nameL.TextColor3 = owned and C.text or C.textDim
			local status = owned and (equippedId == id and "EQUIPPED" or "OWNED") or ("◆" .. def.unlockCost)
			label({
				Text = status,
				Size = UDim2.new(0, 70, 0, 14),
				Position = UDim2.new(1, -78, 0, 15),
				TextSize = 10,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = equippedId == id and C.good or (owned and C.cyan or C.amber),
			}, b)
			label({ Text = def.category, Size = UDim2.new(1, -12, 0, 12), Position = UDim2.fromOffset(10, 24), TextSize = 9, TextColor3 = C.textDim, TextXAlignment = Enum.TextXAlignment.Left }, b)
			b.MouseButton1Click:Connect(function()
				SoundController.PlayUI()
				selectedWeapon = id
				refreshDetail()
			end)
			table.insert(listButtons, b)
		end
	end
	-- Select first weapon if none selected
	if not selectedWeapon or not WeaponConfig.Get(selectedWeapon) then
		selectedWeapon = weaponIdsForTab()[1]
	end
	refreshDetail()
end

local function refreshDetail()
	local def = selectedWeapon and WeaponConfig.Get(selectedWeapon)
	if not def then return end
	local owned = profile and profile.ownedWeapons[selectedWeapon]
	local equippedId = selectedTab == "primary" and profile and profile.equippedPrimary or profile and profile.equippedSecondary
	local isEquipped = equippedId == selectedWeapon

	detName.Text = def.displayName
	detCat.Text = string.format("%s  •  %s", def.category, owned and "OWNED" or "LOCKED")

	-- Stat bars (normalize)
	for key, bar in pairs(statBars) do
		local v = def[key] or 0
		local frac
		if bar.def.invert then
			frac = math.clamp(1 - (v / bar.def.max), 0, 1)
		else
			frac = math.clamp(v / bar.def.max, 0, 1)
		end
		TweenService:Create(bar.fill, TweenInfo.new(0.25), { Size = UDim2.new(frac, 0, 1, 0) }):Play()
	end

	if owned then
		detCost.Text = isEquipped and "EQUIPPED" or "Press EQUIP to use"
		detCost.TextColor3 = isEquipped and C.good or C.cyan
	elseif profile and profile.chips >= def.unlockCost then
		detCost.Text = string.format("Cost: %d %s", def.unlockCost, GameConfig.CurrencyName)
		detCost.TextColor3 = C.amber
	else
		detCost.Text = string.format("Cost: %d %s — need %d more", def.unlockCost, GameConfig.CurrencyName, def.unlockCost - (profile and profile.chips or 0))
		detCost.TextColor3 = C.danger
	end

	if isEquipped then
		actionBtn.Text = "EQUIPPED"
		actionBtn.BackgroundColor3 = C.panelLight
	elseif owned then
		actionBtn.Text = "EQUIP"
		actionBtn.BackgroundColor3 = C.panelLight
	elseif profile and profile.chips >= def.unlockCost then
		actionBtn.Text = string.format("BUY — %d", def.unlockCost)
		actionBtn.BackgroundColor3 = Color3.fromRGB(20, 60, 50)
	else
		actionBtn.Text = "INSUFFICIENT CHIPS"
		actionBtn.BackgroundColor3 = C.panelLight
	end
end

local function onAction()
	local def = selectedWeapon and WeaponConfig.Get(selectedWeapon)
	if not def or not profile then return end
	local equippedId = selectedTab == "primary" and profile.equippedPrimary or profile.equippedSecondary
	if equippedId == selectedWeapon then return end
	local remotes = Remotes.GetFolder()
	if not remotes then return end
	if profile.ownedWeapons[selectedWeapon] then
		remotes.EquipWeapon:FireServer(selectedWeapon)
	else
		remotes.RequestPurchase:FireServer(selectedWeapon)
	end
	SoundController.PlayUI()
end

actionBtn.MouseButton1Click:Connect(onAction)

local function setTab(tab)
	selectedTab = tab
	selectedWeapon = nil
	tabPrimary.BackgroundColor3 = tab == "primary" and C.panelLight or C.bg
	tabSecondary.BackgroundColor3 = tab == "secondary" and C.panelLight or C.bg
	tabPrimary.TextColor3 = tab == "primary" and C.cyan or C.textDim
	tabSecondary.TextColor3 = tab == "secondary" and C.cyan or C.textDim
	refreshList()
end

tabPrimary.MouseButton1Click:Connect(function() SoundController.PlayUI(); setTab("primary") end)
tabSecondary.MouseButton1Click:Connect(function() SoundController.PlayUI(); setTab("secondary") end)

-- ===== Open/close =====

local function setOpen(open)
	panel.Visible = open
	TweenService:Create(panel, TweenInfo.new(0.15), { BackgroundTransparency = open and 0 or 1 }):Play()
	if open then
		profile = WeaponController.GetProfile() or profile
		refreshChips()
		refreshList()
		SoundController.PlayUI()
	end
end

openBtn.MouseButton1Click:Connect(function() setOpen(not panel.Visible) end)
closeBtn.MouseButton1Click:Connect(function() setOpen(false) end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.B then
		setOpen(not panel.Visible)
	end
end)

-- Close on match start? Keep open state; player choice.

-- ===== Profile sync =====

local remotes = Remotes.GetFolder()
if remotes then
	remotes.ProfileUpdate.OnClientEvent:Connect(function(p)
		profile = p
		if panel.Visible then
			refreshChips()
			refreshList()
		end
	end)
end

-- Initial profile + default tab
profile = WeaponController.GetProfile()
if profile then
	refreshChips()
end
setTab("primary")

return ArmoryController
